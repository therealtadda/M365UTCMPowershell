function Ensure-GraphConnection {
    [CmdletBinding()]
    param(
        [ValidateNotNullOrEmpty()][string[]]$Scopes = @('ConfigurationMonitoring.ReadWrite.All'),
        [switch]$ReadOnly,
        [ValidateScript({
            if ($_ -eq [guid]::Empty) { throw 'TenantId must not be an empty GUID.' }
            $true
        })]
        [guid]$TenantId,
        [switch]$UseDeviceCode,
        [switch]$ProcessScope
    )

    if ($ReadOnly -and -not $PSBoundParameters.ContainsKey('Scopes')) {
        $Scopes = @('ConfigurationMonitoring.Read.All')
    }

    $hasTenant = $PSBoundParameters.ContainsKey('TenantId') -or $null -ne $script:UTCMAuthenticationPreference.TenantId
    $effectiveTenant = if ($PSBoundParameters.ContainsKey('TenantId')) { $TenantId } else { $script:UTCMAuthenticationPreference.TenantId }
    $deviceCode = if ($PSBoundParameters.ContainsKey('UseDeviceCode')) {
        $UseDeviceCode.IsPresent
    } else {
        $script:UTCMAuthenticationPreference.GraphAuthentication -eq 'DeviceCode'
    }

    try {
        if (-not (Get-Module -ListAvailable -Name Microsoft.Graph.Authentication)) {
            throw 'Microsoft.Graph.Authentication module is not installed. Install-Module Microsoft.Graph -Scope CurrentUser'
        }
        $context = Get-MgContext -ErrorAction Stop
        if (-not $context) {
            $connectParameters = @{ Scopes = $Scopes; NoWelcome = $true; ErrorAction = 'Stop' }
            if ($hasTenant) {
                $connectParameters.TenantId = $effectiveTenant.ToString()
            }
            if ($deviceCode) { $connectParameters.UseDeviceCode = $true }
            if ($hasTenant -or $deviceCode -or $ProcessScope) {
                $connectParameters.ContextScope = 'Process'
            }
            if ($deviceCode) {
                Connect-MgGraph @connectParameters | Out-Default
            } else {
                Connect-MgGraph @connectParameters | Out-Null
            }
            $context = Get-MgContext -ErrorAction Stop
            if (-not $context) { throw 'Connect-MgGraph did not establish a Graph context.' }
        }

        if ($hasTenant) {
            $connectedTenantId = [guid]::Empty
            $tenantProperty = $context.PSObject.Properties['TenantId']
            if (-not $tenantProperty -or
                -not [guid]::TryParse([string]$tenantProperty.Value, [ref]$connectedTenantId) -or
                $connectedTenantId -ne $effectiveTenant) {
                throw ("The Graph context does not match the requested tenant '$effectiveTenant'. " +
                       "No UTCM operations were attempted. Disconnect explicitly with Disconnect-MgGraph, " +
                       "then reconnect to the intended tenant and environment. UTCM.Tools has not replaced the connection.")
            }
        }

        if ($context.AuthType -in @('AppOnly','UserProvidedAccessToken')) {
            Write-Verbose "Retaining the existing $($context.AuthType) Graph context; Microsoft Graph enforces its token permissions."
            return
        }
        if ($context.AuthType -ne 'Delegated') {
            throw "Unsupported Graph authentication context '$($context.AuthType)'. Reconnect explicitly with Connect-MgGraph."
        }

        $impliedScopes = @{
            'ConfigurationMonitoring.Read.All' = @('ConfigurationMonitoring.ReadWrite.All')
            'Application.Read.All' = @('Application.ReadWrite.All','Directory.Read.All','Directory.ReadWrite.All')
            'Application.ReadWrite.All' = @('Directory.ReadWrite.All')
            'Directory.Read.All' = @('Directory.ReadWrite.All')
        }
        $missing = @($Scopes | Where-Object {
            $required = $_
            $alternatives = @($required)
            if ($impliedScopes.ContainsKey($required)) { $alternatives += $impliedScopes[$required] }
            -not @($context.Scopes | Where-Object { $_ -in $alternatives }).Count
        })
        if ($missing.Count -gt 0) {
            throw (("The existing delegated Graph session is missing required scope(s): {0}. " +
                   "Reconnect explicitly with Connect-MgGraph -Scopes '{1}', preserving your intended tenant and environment. " +
                   "UTCM.Tools has not replaced the existing connection. This scope check began in UTCM.Tools 1.4.1. " +
                   "Details: https://github.com/therealtadda/M365UTCMPowershell/commit/be7557e1efe2c585aedb432ab294e7c7966a920d") -f ($missing -join ', '), ($Scopes -join "','"))
        }
    } catch {
        throw "Failed to ensure Graph connection. $($_.Exception.Message)"
    }
}