function Get-UTCMAuthenticationPreference {
<#
.SYNOPSIS
Gets the current module instance's sign-in preferences.

.DESCRIPTION
Returns the optional Graph tenant GUID and separate Graph and Exchange sign-in
methods. Preferences reset when UTCM.Tools is reloaded and do not disconnect or
modify existing SDK connections. Exchange tenant alignment is not verified.

.EXAMPLE
Get-UTCMAuthenticationPreference
#>
    [CmdletBinding()]
    param()

    [pscustomobject]@{
        TenantId = $script:UTCMAuthenticationPreference.TenantId
        GraphAuthentication = $script:UTCMAuthenticationPreference.GraphAuthentication
        ExchangeAuthentication = $script:UTCMAuthenticationPreference.ExchangeAuthentication
    }
}
