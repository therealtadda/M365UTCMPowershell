function Remove-UTCMMonitor {
    <#
    .SYNOPSIS
        Deletes a UTCM configuration monitor.

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Sends DELETE /{apiVersion}/admin/configurationManagement/configurationMonitors/{id}.

    .PARAMETER MonitorId
        GUID of the monitor to delete.

    .PARAMETER ApiVersion
        Graph API version. Defaults to v1.0; beta is an explicit preview opt-in.

    .EXAMPLE
        Remove-UTCMMonitor -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'

    .EXAMPLE
        Get-UTCMMonitor | Where-Object status -eq inactive |
            Remove-UTCMMonitor -Confirm:$false
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('id')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "MonitorId '$_' is not a valid GUID." }
            $true
        })]
        [string] $MonitorId,

        [ValidateSet('v1.0','beta')]
        [string] $ApiVersion = 'v1.0'
    )

    process {
        Ensure-GraphConnection
        if (-not $PSCmdlet.ShouldProcess($MonitorId, "Delete UTCM configuration monitor")) {
            return
        }

        $monitorsUri = Get-UTCMApiUri -Uri $script:ConfigurationMonitorsUri -ApiVersion $ApiVersion
        $uri = "$monitorsUri/$MonitorId"
        Invoke-GraphRequestWithRetry -Method 'DELETE' -Uri $uri | Out-Null
    }
}
