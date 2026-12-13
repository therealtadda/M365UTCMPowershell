function Get-UTCMMonitoringResult {
    <#
    .SYNOPSIS
        Lists configuration monitoring results (monitor run history).

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Queries GET /{apiVersion}/admin/configurationManagement/configurationMonitoringResults
        to retrieve the history of monitor runs, including drift counts, run status,
        and error details for each execution.

    .PARAMETER ResultId
        Retrieve a single monitoring result by its GUID.

    .PARAMETER MonitorId
        Filter results to a specific monitor by its GUID.

    .PARAMETER RunStatus
        Filter by run status: successful, partiallySuccessful, failed.

    .PARAMETER Since
        Only return results initiated on or after this datetime (UTC).

    .PARAMETER Top
        Limit to the N most recent results using server-side ordering and paging.

    .PARAMETER IncludeTenant
        Include tenantId in the default output projection.

    .PARAMETER IncludeDetails
        Include errorDetails in the response (returned only on $select).

    .PARAMETER AsJson
        Return results as a JSON string.

    .PARAMETER ApiVersion
        Graph API version. Defaults to v1.0; beta is an explicit preview opt-in.

    .OUTPUTS
        PSObject collection representing configurationMonitoringResult objects.

    .EXAMPLE
        Get-UTCMMonitoringResult

    .EXAMPLE
        Get-UTCMMonitoringResult -MonitorId $id -IncludeDetails

    .EXAMPLE
        Get-UTCMMonitoringResult -RunStatus failed -Since (Get-Date).AddDays(-7) -AsJson
    #>
    [CmdletBinding(DefaultParameterSetName = 'List')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'ById')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "ResultId '$_' is not a valid GUID." }
            $true
        })]
        [string] $ResultId,

        [Parameter(ParameterSetName = 'List')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "MonitorId '$_' is not a valid GUID." }
            $true
        })]
        [string] $MonitorId,

        [Parameter(ParameterSetName = 'List')]
        [ValidateSet('successful','partiallySuccessful','failed')]
        [string] $RunStatus,

        [Parameter(ParameterSetName = 'List')]
        [datetime] $Since,

        [Parameter(ParameterSetName = 'List')]
        [ValidateRange(0,2147483647)]
        [int] $Top = 0,

        [switch] $IncludeDetails,

        [switch] $IncludeTenant,

        [switch] $AsJson,

        [ValidateSet('v1.0','beta')]
        [string] $ApiVersion = 'v1.0'
    )

    if (Get-Command -Name Ensure-GraphConnection -ErrorAction SilentlyContinue) {
        Ensure-GraphConnection -ReadOnly
    }

    # Build $select
    $selectList = @('id','monitorId','tenantId','driftsCount','runStatus','runInitiationDateTime','runCompletionDateTime')
    if ($IncludeDetails) {
        $selectList += 'errorDetails'
    }

    $resultsUri = Get-UTCMApiUri -Uri $script:MonitoringResultsUri -ApiVersion $ApiVersion
    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        $uri = "${resultsUri}/${ResultId}?`$select=" +
            [System.Uri]::EscapeDataString(($selectList -join ','))
        $result = Invoke-GraphRequestWithRetry -Method 'GET' -Uri $uri
        if ($AsJson) { return (ConvertTo-Json -InputObject $result -Depth 20) }
        if ($IncludeDetails) { return $result }
        $fields = @('id','monitorId','driftsCount','runStatus','runInitiationDateTime','runCompletionDateTime')
        if ($IncludeTenant) { $fields += 'tenantId' }
        return ($result | Select-Object $fields)
    }

    # Build $filter
    $filters = @()
    if ($MonitorId) {
        $filters += "monitorId eq '$MonitorId'"
    }
    if ($RunStatus) {
        $filters += "runStatus eq '$RunStatus'"
    }
    if ($Since) {
        $filters += "runInitiationDateTime ge " + $Since.ToString("o")
    }

    # Assemble querystring
    $qs = @()
    $qs += "`$select=" + [System.Uri]::EscapeDataString(($selectList -join ','))
    if ($filters.Count -gt 0) {
        $qs += "`$filter=" + [System.Uri]::EscapeDataString(($filters -join ' and '))
    }
    if ($Top -gt 0) {
        $qs += "`$orderby=" + [System.Uri]::EscapeDataString('runInitiationDateTime desc')
        $qs += "`$top=$([math]::Min($Top, 999))"
    }

    $uri = $resultsUri + '?' + ($qs -join '&')

    # Page through results
    $all = @()
    do {
        $page = Invoke-GraphRequestWithRetry -Method 'GET' -Uri $uri
        if ($page.value) { $all += $page.value }
        $uri = $null
        if ($page -is [System.Collections.IDictionary]) {
            if ($page.ContainsKey('@odata.nextLink')) { $uri = $page['@odata.nextLink'] }
        } elseif ($page.PSObject.Properties.Match('@odata.nextLink').Count) {
            $uri = $page.'@odata.nextLink'
        }
    } while ($uri -and ($Top -eq 0 -or $all.Count -lt $Top))

    # Sort by runInitiationDateTime descending
    $sorted = $all | Sort-Object runInitiationDateTime -Descending

    if ($Top -gt 0) {
        $sorted = $sorted | Select-Object -First $Top
    }

    if ($AsJson) {
        return ($sorted | ConvertTo-Json -Depth 20)
    }

    if ($IncludeDetails) {
        return $sorted
    }

    $fields = @('id','monitorId','driftsCount','runStatus','runInitiationDateTime','runCompletionDateTime')
    if ($IncludeTenant) { $fields += 'tenantId' }
    return ($sorted | Select-Object $fields)
}
