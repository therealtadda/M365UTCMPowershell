function Get-UTCMCapacityEstimate {
    <#
    .SYNOPSIS
        Estimates TCM capacity from caller-supplied counts.
    .DESCRIPTION
        Calculates daily monitor evaluations and snapshot job or extraction estimates
        against Microsoft's documented basic allowances. It does not query usage.
        Additional Entra ID Governance licensing can increase capacity; the basic
        allowances are not a determination of your tenant's licensed limits.
        Snapshot jobs are not deleted. Review Get-UTCMAvailableSnapshot and explicitly
        use Remove-UTCMSnapshot when cleanup is appropriate.
    .PARAMETER MonitorResourceCount
        Number of monitored resource instances in each monitor, not resource type names.
    .PARAMETER EvaluationsPerDay
        Evaluation cycles per day, defaulting to four for the documented six-hour schedule.
    .PARAMETER ExistingMonitorCount
        Current monitor count supplied by the caller.
    .PARAMETER ExistingSnapshotJobCount
        Current number of visible snapshot jobs supplied by the caller.
    .PARAMETER ExtractedThisMonth
        Number of resource instances already extracted this month, supplied by the caller.
    .PARAMETER PlannedExtractionCount
        Estimated resource instances to extract in planned snapshots.
    .EXAMPLE
        Get-UTCMCapacityEstimate -MonitorResourceCount 20,30 -ExistingSnapshotJobCount 11
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateRange(0,2147483647)]
        [int[]] $MonitorResourceCount,
        [ValidateRange(1,24)]
        [int] $EvaluationsPerDay = 4,
        [ValidateRange(0,2147483647)]
        [int] $ExistingMonitorCount,
        [ValidateRange(0,2147483647)]
        [int] $ExistingSnapshotJobCount,
        [ValidateRange(0,2147483647)]
        [int] $ExtractedThisMonth,
        [ValidateRange(0,2147483647)]
        [int] $PlannedExtractionCount
    )

    $instances = $null
    $dailyEvaluations = $null
    if ($PSBoundParameters.ContainsKey('MonitorResourceCount')) {
        $instances = [long]0
        foreach ($count in $MonitorResourceCount) { $instances += [long]$count }
        $dailyEvaluations = $instances * [long]$EvaluationsPerDay
    }

    $remainingJobs = $null
    if ($PSBoundParameters.ContainsKey('ExistingSnapshotJobCount')) {
        $remainingJobs = [math]::Max(0, 12 - $ExistingSnapshotJobCount)
    }
    $projectedExtractions = $null
    if ($PSBoundParameters.ContainsKey('ExtractedThisMonth') -and $PSBoundParameters.ContainsKey('PlannedExtractionCount')) {
        $projectedExtractions = [long]$ExtractedThisMonth + [long]$PlannedExtractionCount
    }

    [pscustomobject]@{
        Basis = 'Documented basic allowances; licensing can add capacity. Usage counts are caller-supplied, not queried.'
        BasicAllowances = [pscustomobject]@{
            Monitors = 30
            ResourceEvaluationsPerDay = 800
            ExtractedResourcesPerMonth = 20000
            VisibleSnapshotJobs = 12
            SnapshotRetentionDays = 7
        }
        Estimate = [pscustomobject]@{
            MonitorResourceInstances = $instances
            EvaluationsPerDay = $dailyEvaluations
            ExistingMonitorCount = if ($PSBoundParameters.ContainsKey('ExistingMonitorCount')) { $ExistingMonitorCount } else { $null }
            ExistingSnapshotJobCount = if ($PSBoundParameters.ContainsKey('ExistingSnapshotJobCount')) { $ExistingSnapshotJobCount } else { $null }
            BasicSnapshotJobSlotsRemaining = $remainingJobs
            ExtractedThisMonth = if ($PSBoundParameters.ContainsKey('ExtractedThisMonth')) { $ExtractedThisMonth } else { $null }
            PlannedExtractionCount = if ($PSBoundParameters.ContainsKey('PlannedExtractionCount')) { $PlannedExtractionCount } else { $null }
            ProjectedMonthlyExtractions = $projectedExtractions
        }
        CleanupGuidance = 'Review Get-UTCMAvailableSnapshot; explicitly remove unneeded jobs with Remove-UTCMSnapshot.'
    }
}
