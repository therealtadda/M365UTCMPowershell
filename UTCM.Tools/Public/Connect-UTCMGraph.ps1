function Connect-UTCMGraph {
<#
.SYNOPSIS
Connects to Microsoft Graph for subsequent UTCM commands.

.DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

Requests the specified delegated scopes using interactive authentication by default,
or device-code authentication when explicitly selected. New connections are scoped
to the current PowerShell process. Existing connections are retained and checked
for the requested tenant and delegated scopes; they are never replaced.
App-only and caller-provided token permissions are enforced by Microsoft Graph.
Explicit options override module-instance preferences without changing them.
Disconnect-MgGraph must be used explicitly before replacing a connection.

.PARAMETER Scopes
The delegated Graph permissions needed for the commands you intend to run.

.PARAMETER TenantId
Optional expected directory tenant GUID. Overrides the preference for this call.
A context for another tenant is rejected.

.PARAMETER UseDeviceCode
Use device-code authentication when establishing a new connection.
Overrides the preference, including with -UseDeviceCode:$false. Tenant policy and
Conditional Access may block this authentication method.

.EXAMPLE
Connect-UTCMGraph -Scopes 'ConfigurationMonitoring.Read.All' -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -UseDeviceCode
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Scopes,
        [ValidateScript({
            if ($_ -eq [guid]::Empty) { throw 'TenantId must not be an empty GUID.' }
            $true
        })]
        [guid]$TenantId,
        [switch]$UseDeviceCode
    )

    $connectionParameters = @{ Scopes = $Scopes; ProcessScope = $true }
    if ($PSBoundParameters.ContainsKey('TenantId')) { $connectionParameters.TenantId = $TenantId }
    if ($PSBoundParameters.ContainsKey('UseDeviceCode')) { $connectionParameters.UseDeviceCode = $UseDeviceCode }
    Ensure-GraphConnection @connectionParameters
}
