function Get-UTCMCurrentStateSnapshot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$Resources,

        [ValidateRange(5,300)]
        [int]$PollingIntervalSeconds = 10,

        [ValidateRange(1,2147483647)]
        [int]$TimeoutSeconds,

        [ValidateSet('v1.0','beta')]
        [string]$ApiVersion = 'v1.0',

        [switch]$AllowPartialComparison
    )

    $snapshotParams = @{
        Resources = $Resources
        PollingIntervalSeconds = $PollingIntervalSeconds
        DisplayName = 'UTCM Temp Current State'
        Description = 'Temporary snapshot for comparison'
        ApiVersion = $ApiVersion
    }
    if ($PSBoundParameters.ContainsKey('TimeoutSeconds')) { $snapshotParams.TimeoutSeconds = $TimeoutSeconds }
    $job = New-UTCMSnapshot @snapshotParams
    Assert-UTCMComparableSnapshot -Snapshot $job -Role 'Current-state' -AllowPartialComparison:$AllowPartialComparison

    $snapshot = Get-UTCMSnapshot -SnapshotId $job.id -IncludeItems -ApiVersion $ApiVersion
    Assert-UTCMComparableSnapshot -Snapshot $snapshot -Role 'Current-state' -AllowPartialComparison:$AllowPartialComparison
    return $snapshot
}