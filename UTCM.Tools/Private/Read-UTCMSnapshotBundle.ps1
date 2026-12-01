function Read-UTCMSnapshotBundle {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string] $Path)

    $content = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
    try {
        $bundle = ConvertFrom-Json -InputObject $content -NoEnumerate -ErrorAction Stop
    } catch {
        throw [System.IO.InvalidDataException]::new("Snapshot bundle '$Path' is not valid JSON.", $_.Exception)
    }

    $version = Get-UTCMObjectField $bundle @('schemaVersion')
    $snapshot = Get-UTCMObjectField $bundle @('snapshot')
    if ([string]$version -ne '1' -or $null -eq $snapshot) {
        throw "Snapshot bundle '$Path' has an unsupported schema or is missing snapshot metadata."
    }
    if (-not (Validate-Guid ([string](Get-UTCMObjectField $snapshot @('id'))))) {
        throw "Snapshot bundle '$Path' does not contain a valid snapshot ID."
    }
    if ([string]::IsNullOrWhiteSpace([string](Get-UTCMObjectField $snapshot @('tenantId')))) {
        throw "Snapshot bundle '$Path' does not contain its source tenant ID."
    }
    Assert-UTCMComparableSnapshot -Snapshot $snapshot -Role 'Archived'
    $null = @(Get-UTCMComparisonResource -Snapshot $snapshot)
    $itemsProperty = $snapshot.PSObject.Properties['configurationItems']
    if (-not $itemsProperty -or $itemsProperty.Value -isnot [array]) {
        throw "Snapshot bundle '$Path' does not contain a configurationItems array."
    }
    foreach ($item in $itemsProperty.Value) {
        if ($null -eq $item -or [string]::IsNullOrWhiteSpace([string](Get-UTCMObjectField $item @('type')))) {
            throw "Snapshot bundle '$Path' contains an invalid configuration item."
        }
    }
    return $snapshot
}

function Assert-UTCMSnapshotPair {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] $Baseline,
        [Parameter(Mandatory)] $Comparison
    )

    $baselineTenant = [string](Get-UTCMObjectField $Baseline @('tenantId'))
    $comparisonTenant = [string](Get-UTCMObjectField $Comparison @('tenantId'))
    if ([string]::IsNullOrWhiteSpace($baselineTenant) -or [string]::IsNullOrWhiteSpace($comparisonTenant) -or
        -not [string]::Equals($baselineTenant, $comparisonTenant, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Archived comparisons require matching, known source tenant IDs.'
    }

    $baselineScope = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $comparisonScope = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($type in @(Get-UTCMComparisonResource -Snapshot $Baseline)) { [void]$baselineScope.Add($type) }
    foreach ($type in @(Get-UTCMComparisonResource -Snapshot $Comparison)) { [void]$comparisonScope.Add($type) }
    if (-not $baselineScope.SetEquals($comparisonScope)) {
        throw 'Archived comparisons require matching original requested resource types.'
    }
}
