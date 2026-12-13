function Set-UTCMAuthenticationPreference {
<#
.SYNOPSIS
Sets sign-in preferences for the current UTCM.Tools module instance.

.DESCRIPTION
Sets a Graph tenant GUID and separate Graph and Exchange authentication methods.
Default uses interactive Graph sign-in and Exchange interactive sign-in with
device-code fallback. DeviceCode selects device-code sign-in for new connections.
Preferences do not sign in, modify existing connections, or verify Exchange tenant
alignment. They reset when the module is reloaded. Existing Graph contexts for a
different preferred tenant are rejected; disconnect or reconnect explicitly.
Graph-backed commands request their own scopes; missing permissions are not added
to existing sessions automatically. Explicit command options override preferences,
including an explicitly false device-code switch. Device-code authentication may
be blocked by tenant policy. Exchange can make Graph changes before Exchange fails.

.PARAMETER TenantId
Graph directory tenant GUID for new connections and existing context validation.

.PARAMETER ClearTenantId
Remove the preferred Graph tenant without changing authentication methods.

.PARAMETER GraphAuthentication
Default or DeviceCode for new Graph connections.

.PARAMETER ExchangeAuthentication
Default or DeviceCode for new Exchange connections used during workload setup.

.PARAMETER Reset
Restore all preference defaults without disconnecting any SDK session.

.OUTPUTS
None. Use Get-UTCMAuthenticationPreference to inspect current settings.

.EXAMPLE
Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -GraphAuthentication DeviceCode -ExchangeAuthentication DeviceCode

.EXAMPLE
Set-UTCMAuthenticationPreference -Reset
#>
    [CmdletBinding(DefaultParameterSetName='Update', SupportsShouldProcess)]
    param(
        [Parameter(ParameterSetName='Update')]
        [ValidateScript({
            if ($_ -eq [guid]::Empty) { throw 'TenantId must not be an empty GUID.' }
            $true
        })]
        [guid]$TenantId,
        [Parameter(ParameterSetName='Update')]
        [switch]$ClearTenantId,
        [Parameter(ParameterSetName='Update')]
        [ValidateSet('Default','DeviceCode')]
        [string]$GraphAuthentication,
        [Parameter(ParameterSetName='Update')]
        [ValidateSet('Default','DeviceCode')]
        [string]$ExchangeAuthentication,
        [Parameter(Mandatory, ParameterSetName='Reset')]
        [switch]$Reset
    )

    if ($PSCmdlet.ParameterSetName -eq 'Reset') {
        if (-not $Reset) { throw 'Specify -Reset to restore authentication preferences.' }
        if ($PSCmdlet.ShouldProcess('Current UTCM.Tools module instance', 'Reset authentication preferences')) {
            $script:UTCMAuthenticationPreference = @{
                TenantId = $null
                GraphAuthentication = 'Default'
                ExchangeAuthentication = 'Default'
            }
        }
        return
    }
    if ($ClearTenantId -and $PSBoundParameters.ContainsKey('TenantId')) {
        throw 'TenantId and ClearTenantId cannot be used together.'
    }
    if (-not $PSBoundParameters.ContainsKey('TenantId') -and -not $ClearTenantId -and
        -not $PSBoundParameters.ContainsKey('GraphAuthentication') -and
        -not $PSBoundParameters.ContainsKey('ExchangeAuthentication')) {
        throw 'Specify a preference to update, or use -Reset.'
    }

    $updated = $script:UTCMAuthenticationPreference.Clone()
    if ($PSBoundParameters.ContainsKey('TenantId')) { $updated.TenantId = $TenantId }
    if ($ClearTenantId) { $updated.TenantId = $null }
    if ($PSBoundParameters.ContainsKey('GraphAuthentication')) { $updated.GraphAuthentication = $GraphAuthentication }
    if ($PSBoundParameters.ContainsKey('ExchangeAuthentication')) { $updated.ExchangeAuthentication = $ExchangeAuthentication }
    if ($PSCmdlet.ShouldProcess('Current UTCM.Tools module instance', 'Update authentication preferences')) {
        $script:UTCMAuthenticationPreference = $updated
    }
}
