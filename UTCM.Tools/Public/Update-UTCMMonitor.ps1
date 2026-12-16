function Update-UTCMMonitor {
    <#
    .SYNOPSIS
        Updates an existing UTCM configuration monitor.

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Sends PATCH /{apiVersion}/admin/configurationManagement/configurationMonitors/{id}
        with the properties supplied by the caller. Updating the baseline replaces
        the full baseline object.

        Updating a baseline deletes previously generated monitoring results and
        detected drifts for the monitor.

    .PARAMETER MonitorId
        GUID of the monitor to update.

    .PARAMETER DisplayName
        New display name.

    .PARAMETER Description
        New description.

    .PARAMETER Baseline
        Full replacement baseline object.

    .PARAMETER Parameters
        Key-value parameter values used by the baseline.

    .PARAMETER Status
        Monitor status: active or inactive.

    .PARAMETER ApiVersion
        Graph API version. Defaults to v1.0; beta is an explicit preview opt-in.
        Updating applyOnce or unrecognized beta monitor modes is not supported.

    .EXAMPLE
        Update-UTCMMonitor -MonitorId $id -DisplayName 'Exchange Monitor'

    .EXAMPLE
        Update-UTCMMonitor -MonitorId $id -Status inactive
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('id')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "MonitorId '$_' is not a valid GUID." }
            $true
        })]
        [string] $MonitorId,

        [ValidateNotNullOrEmpty()]
        [string] $DisplayName,

        [AllowEmptyString()]
        [string] $Description,

        [hashtable] $Baseline,

        [hashtable] $Parameters,

        [ValidateSet('active','inactive')]
        [string] $Status,

        [ValidateSet('v1.0','beta')]
        [string] $ApiVersion = 'v1.0'
    )

    process {
        $body = @{}
        if ($PSBoundParameters.ContainsKey('DisplayName')) { $body['displayName'] = $DisplayName }
        if ($PSBoundParameters.ContainsKey('Description')) { $body['description'] = $Description }
        if ($PSBoundParameters.ContainsKey('Baseline')) {
            $baselineCopy = @{} + $Baseline
            $resources = Get-UTCMObjectField $Baseline @('resources')
            if ($null -ne $resources) {
                $baselineCopy.resources = @(
                    foreach ($resource in @($resources)) {
                        $resourceCopy = @{}
                        if ($resource -is [System.Collections.IDictionary]) {
                            foreach ($key in $resource.Keys) { $resourceCopy[$key] = $resource[$key] }
                        } else {
                            foreach ($property in $resource.PSObject.Properties) { $resourceCopy[$property.Name] = $property.Value }
                        }
                        $validated = ConvertTo-UTCMBaselineResource -Resources @($resourceCopy) -ApiVersion $ApiVersion
                        if ($validated.ContainsKey('resourceVersion')) { $resourceCopy.resourceVersion = $validated.resourceVersion }
                        $resourceCopy
                    }
                )
            }
            $body['baseline'] = $baselineCopy
            Write-Warning "Updating the monitor baseline deletes previously generated monitoring results and detected drifts for this monitor."
        }
        if ($PSBoundParameters.ContainsKey('Parameters')) { $body['parameters'] = $Parameters }
        if ($PSBoundParameters.ContainsKey('Status')) { $body['status'] = $Status }

        if ($body.Count -eq 0) {
            throw "Specify at least one property to update."
        }

        if (-not $PSCmdlet.ShouldProcess($MonitorId, "Update UTCM configuration monitor")) {
            return
        }

        Ensure-GraphConnection
        if ($ApiVersion -eq 'beta') {
            $current = Get-UTCMMonitor -MonitorId $MonitorId -ApiVersion $ApiVersion
            $mode = Get-UTCMObjectField $current @('mode')
            if ($mode -ne 'monitorOnly') {
                throw "Updating beta monitors in mode '$mode' is not supported; applyOnce and unknown modes are outside this module's preview scope."
            }
        }

        $monitorsUri = Get-UTCMApiUri -Uri $script:ConfigurationMonitorsUri -ApiVersion $ApiVersion
        $uri = "$monitorsUri/$MonitorId"
        Invoke-GraphRequestWithRetry -Method 'PATCH' -Uri $uri -Body $body | Out-Null
        return Get-UTCMMonitor -MonitorId $MonitorId -ApiVersion $ApiVersion
    }
}
