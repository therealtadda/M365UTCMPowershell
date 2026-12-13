function Get-UTCMDrift {
    <#
    .SYNOPSIS
        Retrieves configuration drifts from the UTCM API.

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Queries GET /{apiVersion}/admin/configurationManagement/configurationDrifts for
        server-side property-level drift data. Returns granular information about
        which properties drifted, their current vs. desired values, and the drift status.

        Active drifts remain available while unresolved. Fixed drifts are retained
        for 30 days after remediation.

        This is far more detailed than client-side snapshot comparison — the API provides
        per-property currentValue/desiredValue pairs and active/fixed status tracking.

    .PARAMETER DriftId
        Retrieve a single drift by its GUID.

    .PARAMETER MonitorId
        Filter drifts to a specific monitor by its GUID.

    .PARAMETER Status
        Filter by drift status: active, fixed.

    .PARAMETER ResourceType
        Filter by resource type (e.g., microsoft.exchange.accepteddomain).

    .PARAMETER Top
        Limit to the N most recent drifts using server-side ordering and paging.

    .PARAMETER IncludeTenant
        Include tenantId in the default output projection.

    .PARAMETER IncludeDetails
        Include driftedProperties and resourceInstanceIdentifier (returned only on $select).

    .PARAMETER AsJson
        Return results as a JSON string instead of objects.

    .PARAMETER ApiVersion
        Graph API version. Defaults to v1.0; beta is an explicit preview opt-in.

    .OUTPUTS
        PSObject collection representing configurationDrift objects.

    .EXAMPLE
        Get-UTCMDrift

    .EXAMPLE
        Get-UTCMDrift -Status active -IncludeDetails

    .EXAMPLE
        Get-UTCMDrift -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -AsJson

    .EXAMPLE
        Get-UTCMDrift -ResourceType 'microsoft.exchange.accepteddomain' -IncludeDetails
    #>
    [CmdletBinding(DefaultParameterSetName = 'List')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'ById')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "DriftId '$_' is not a valid GUID." }
            $true
        })]
        [string] $DriftId,

        [Parameter(ParameterSetName = 'List')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "MonitorId '$_' is not a valid GUID." }
            $true
        })]
        [string] $MonitorId,

        [Parameter(ParameterSetName = 'List')]
        [ValidateSet('active','fixed')]
        [string] $Status,

        [Parameter(ParameterSetName = 'List')]
        [string] $ResourceType,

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
    $selectList = @('id','monitorId','tenantId','resourceType','baselineResourceDisplayName','firstReportedDateTime','status')
    if ($IncludeDetails) {
        $selectList += @('driftedProperties','resourceInstanceIdentifier')
    }

    $driftsUri = Get-UTCMApiUri -Uri $script:ConfigurationDriftsUri -ApiVersion $ApiVersion
    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        $uri = "${driftsUri}/${DriftId}?`$select=" +
            [System.Uri]::EscapeDataString(($selectList -join ','))
        $result = Invoke-GraphRequestWithRetry -Method 'GET' -Uri $uri
        if ($AsJson) { return (ConvertTo-Json -InputObject $result -Depth 20) }
        if ($IncludeDetails) { return $result }
        $fields = @('id','monitorId','resourceType','baselineResourceDisplayName','firstReportedDateTime','status')
        if ($IncludeTenant) { $fields += 'tenantId' }
        return ($result | Select-Object $fields)
    }

    # Build $filter
    $filters = @()
    if ($MonitorId) {
        $filters += "monitorId eq '$MonitorId'"
    }
    if ($Status) {
        $filters += "status eq '$Status'"
    }
    if ($ResourceType) {
        $escapedResourceType = $ResourceType.Replace("'", "''")
        $filters += "resourceType eq '$escapedResourceType'"
    }

    # Assemble querystring
    $qs = @()
    $qs += "`$select=" + [System.Uri]::EscapeDataString(($selectList -join ','))
    if ($filters.Count -gt 0) {
        $qs += "`$filter=" + [System.Uri]::EscapeDataString(($filters -join ' and '))
    }
    if ($Top -gt 0) {
        $qs += "`$orderby=" + [System.Uri]::EscapeDataString('firstReportedDateTime desc')
        $qs += "`$top=$([math]::Min($Top, 999))"
    }

    $uri = $driftsUri + '?' + ($qs -join '&')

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

    # Sort by firstReportedDateTime descending
    $sorted = $all | Sort-Object firstReportedDateTime -Descending

    if ($Top -gt 0) {
        $sorted = $sorted | Select-Object -First $Top
    }

    if ($AsJson) {
        return ($sorted | ConvertTo-Json -Depth 20)
    }

    if ($IncludeDetails) {
        return $sorted
    }

    $fields = @('id','monitorId','resourceType','baselineResourceDisplayName','firstReportedDateTime','status')
    if ($IncludeTenant) { $fields += 'tenantId' }
    return ($sorted | Select-Object $fields)
}
