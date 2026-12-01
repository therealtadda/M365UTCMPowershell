function Resolve-UTCMBaselineResources {
    [CmdletBinding()]
    param(
        [hashtable[]] $BaselineResources,
        [string] $SnapshotId,
        [ValidateSet('v1.0','beta')][string] $ApiVersion = 'v1.0'
    )

    if ($SnapshotId) {
        $BaselineResources = @(ConvertTo-UTCMMonitorResource -SnapshotId $SnapshotId -ApiVersion $ApiVersion)
        if ($BaselineResources.Count -eq 0) {
            throw "Snapshot '$SnapshotId' produced no baseline resources."
        }
    }
    ConvertTo-UTCMBaselineResource -Resources $BaselineResources -ApiVersion $ApiVersion
}
