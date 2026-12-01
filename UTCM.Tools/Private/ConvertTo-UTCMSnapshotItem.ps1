function ConvertTo-UTCMSnapshotItem {
    [CmdletBinding()]
    param([Parameter(Mandatory)] $Item)

    $id = Get-UTCMObjectField $Item @('id')
    if (-not $id) { $id = Get-UTCMObjectField $Item @('resourceInstanceIdentifier') }
    if ($id) { $id = [string]$id } else { $id = $null }
    $type = Get-UTCMObjectField $Item @('resourceType', 'type')
    if ($type) { $type = [string]$type } else { $type = $null }
    $displayName = Get-UTCMObjectField $Item @('displayName')
    if ($null -ne $displayName) { $displayName = [string]$displayName }

    $data = $null
    if ($Item -is [System.Collections.IDictionary]) {
        if ($Item.Contains('properties')) { $data = $Item['properties'] }
        elseif ($Item.Contains('data')) { $data = $Item['data'] }
    } else {
        $property = $Item.PSObject.Properties['properties']
        if (-not $property) { $property = $Item.PSObject.Properties['data'] }
        if ($property) { $data = $property.Value }
    }

    if (-not $id -and $null -ne $data) {
        $id = Get-UTCMObjectField $data @('Id', 'Identity', 'Guid', 'ObjectId')
        if ($id) { $id = [string]$id } else { $id = $null }
    }

    $normalized = [ordered]@{ id = $id; displayName = $displayName; type = $type; data = $data }
    $resourceVersion = Get-UTCMObjectField $Item @('resourceVersion')
    if ($null -ne $resourceVersion) { $normalized.resourceVersion = $resourceVersion }
    return [pscustomobject]$normalized
}
