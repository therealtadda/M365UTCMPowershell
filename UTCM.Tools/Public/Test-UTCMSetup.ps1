function Test-UTCMSetup {
<#
.SYNOPSIS
Inspects the UTCM and M365 Admin Services service principals and their prerequisites.

.DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

- Ensures Graph connection using your module's Ensure-GraphConnection.
- Locates the official UTCM SP (AppId 03b07b79-c5bc-4b5e-9bfa-13acf4a99998).
- Checks whether the documented M365 Admin Services SP exists; it is not provisioned.
- Optionally checks the Graph application permission used for Agent and Copilot snapshots.
- Emits a summary object (assignments + directory roles) and logs key steps with Write-Log.

.PARAMETER IncludePreview
Also inspect the UTCM service principal's CopilotPolicySettings.Read application
permission on Microsoft Graph. A null result means the permission could not be verified.

.PARAMETER TenantId
Optional expected directory tenant GUID. Targets new sign-ins and rejects existing or
new Graph contexts for another tenant. Existing connections are never replaced.
New connections with TenantId or UseDeviceCode are scoped to this PowerShell process.
When supplied, overrides the module's Graph tenant preference for this call.

.PARAMETER UseDeviceCode
Use device-code authentication when no Graph connection exists. Otherwise reuse the
existing connection. Default sign-in remains interactive (WAM where supported).
Overrides the Graph method preference, including with -UseDeviceCode:$false.
Device-code authentication is subject to tenant policy.

.EXAMPLE
Test-UTCMSetup -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'

.EXAMPLE
Test-UTCMSetup -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -UseDeviceCode

.OUTPUTS
PSCustomObject with properties:
- UtcmsSpDisplayName
- ObjectId
- AppRoleAssignments: array of "ResourceDisplayName :: RoleValue"
- DirectoryRoles: comma-separated list
- M365AdminServicesProvisioned and M365AdminServicesObjectId
- CopilotPolicySettingsReadGranted: true/false when checked, otherwise null
#>
    [CmdletBinding()]
    param(
        [switch]$IncludePreview,
        [ValidateScript({
            if ($_ -eq [guid]::Empty) { throw 'TenantId must not be an empty GUID.' }
            $true
        })]
        [guid]$TenantId,
        [switch]$UseDeviceCode
    )

    try {
        $connectionParameters = @{ Scopes = @('Directory.Read.All','Application.Read.All') }
        if ($PSBoundParameters.ContainsKey('TenantId')) { $connectionParameters.TenantId = $TenantId }
        if ($PSBoundParameters.ContainsKey('UseDeviceCode')) { $connectionParameters.UseDeviceCode = $UseDeviceCode }
        Ensure-GraphConnection @connectionParameters
        $utcmAppId = '03b07b79-c5bc-4b5e-9bfa-13acf4a99998'
        $adminServicesAppId = '6b91db1b-f05b-405a-a0b2-e3f60b28d645'

        $adminServices = @(Get-MgServicePrincipal -Filter "appId eq '$adminServicesAppId'" -All -ErrorAction Stop)
        if ($adminServices.Count -gt 1) {
            throw 'More than one M365 Admin Services service principal was returned; cannot determine the prerequisite.'
        }
        if ($adminServices.Count -eq 0) {
            Write-Warning 'M365 Admin Services is not provisioned. Consult the TCM authentication setup documentation; this command does not create it.'
        }

        $utcmPrincipals = @(Get-MgServicePrincipal -Filter "appId eq '$utcmAppId'" -All -ErrorAction Stop)
        if ($utcmPrincipals.Count -eq 0) {
            Write-Log -Color Red -Message "UTCM service principal not found. Run Enable-UTCM first."
            return
        }
        if ($utcmPrincipals.Count -gt 1) {
            throw 'More than one UTCM service principal was returned; cannot determine the correct principal.'
        }
        $sp = $utcmPrincipals[0]

        Write-Log -Color Cyan -Message "Inspecting UTCM service principal '$($sp.DisplayName)' ($($sp.Id)) ..."

        $assignments = Get-MgServicePrincipalAppRoleAssignment -ServicePrincipalId $sp.Id -All -ErrorAction Stop
        $appRoles = @()
        foreach ($a in $assignments) {
            $res = Get-MgServicePrincipal -ServicePrincipalId $a.ResourceId -ErrorAction Stop
            $resName = if ($res) { $res.DisplayName } else { $a.ResourceId }
            $roleValue = $a.AppRoleId
            if ($res -and $res.AppRoles) {
                $match = $res.AppRoles | Where-Object { $_.Id -eq $a.AppRoleId }
                if ($match) { $roleValue = $match.Value }
            }
            $appRoles += "$resName :: $roleValue"
        }

        $previewPermission = $null
        if ($IncludePreview) {
            $graphAppId = '00000003-0000-0000-c000-000000000000'
            $graphPrincipals = @(Get-MgServicePrincipal -Filter "appId eq '$graphAppId'" -All -ErrorAction Stop)
            if ($graphPrincipals.Count -ne 1) {
                throw 'Expected exactly one Microsoft Graph service principal when inspecting preview permissions.'
            }
            $graph = $graphPrincipals[0]
            $previewRoles = @($graph.AppRoles | Where-Object {
                $_.Value -eq 'CopilotPolicySettings.Read' -and $_.AllowedMemberTypes -contains 'Application'
            })
            if ($previewRoles.Count -ne 1) {
                Write-Warning 'Could not identify the CopilotPolicySettings.Read application role on Microsoft Graph; its assignment was not verified.'
            } else {
                $previewPermission = @($assignments | Where-Object {
                    $_.ResourceId -eq $graph.Id -and $_.AppRoleId -eq $previewRoles[0].Id
                }).Count -gt 0
                if (-not $previewPermission) {
                    Write-Warning 'The UTCM service principal does not have the CopilotPolicySettings.Read application permission needed for Agent and Copilot snapshots and monitors.'
                }
            }
        }

        $memberOf = Get-MgServicePrincipalMemberOf -ServicePrincipalId $sp.Id -All -ErrorAction Stop
        $dirRoleNames = foreach ($m in $memberOf) {
            $odataType = $null
            if ($m.PSObject.Properties.Match('@odata.type').Count -gt 0) {
                $odataType = $m.'@odata.type'
            } elseif ($m.PSObject.Properties.Match('OdataType').Count -gt 0) {
                $odataType = $m.OdataType
            } elseif ((Get-UTCMObjectField $m @('AdditionalProperties')) -and $m.AdditionalProperties.ContainsKey('@odata.type')) {
                $odataType = $m.AdditionalProperties['@odata.type']
            }

            if ($odataType -eq '#microsoft.graph.directoryRole') {
                if ($m.PSObject.Properties.Match('DisplayName').Count -gt 0 -and $m.DisplayName) {
                    $m.DisplayName
                } elseif ((Get-UTCMObjectField $m @('AdditionalProperties')) -and $m.AdditionalProperties.ContainsKey('displayName')) {
                    [string]$m.AdditionalProperties['displayName']
                }
            }
        }
        $dirRoles = ($dirRoleNames | Sort-Object -Unique) -join ', '

        $summary = [PSCustomObject]@{
            UtcmsSpDisplayName = $sp.DisplayName
            ObjectId           = $sp.Id
            AppRoleAssignments = $appRoles
            DirectoryRoles     = $dirRoles
            M365AdminServicesProvisioned = $adminServices.Count -eq 1
            M365AdminServicesObjectId = if ($adminServices.Count -eq 1) { $adminServices[0].Id } else { $null }
            CopilotPolicySettingsReadGranted = $previewPermission
        }

        Write-Log -Color Green -Message "UTCM setup inspection complete."
        return $summary
    }
    catch {
        Write-Log -Color Red -Message "Test-UTCMSetup failed: $($_.Exception.Message)"
        throw
    }
}