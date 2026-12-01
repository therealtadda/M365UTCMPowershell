function Get-UTCMGraphCollection {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string] $Uri)

    $visited = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    while ($Uri) {
        if (-not $visited.Add($Uri)) { throw "Graph returned a repeated pagination link." }
        $page = Invoke-GraphRequestWithRetry -Method 'GET' -Uri $Uri
        $hasValue = if ($page -is [System.Collections.IDictionary]) {
            $page.Contains('value')
        } else {
            $null -ne $page -and $null -ne $page.PSObject.Properties['value']
        }
        if (-not $hasValue) { throw 'Graph returned a collection response without a value array.' }
        foreach ($item in @((Get-UTCMObjectField $page @('value')))) {
            if ($null -ne $item) { $item }
        }
        $Uri = Get-UTCMObjectField $page @('@odata.nextLink')
    }
}
