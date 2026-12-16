function Compare-UTCMConfiguration {
    <#
    .SYNOPSIS
        Compares two UTCM snapshots or a baseline snapshot against the current tenant state.

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Downloads configuration items from both snapshots, normalizes them via
        ConvertTo-NormalizedJson, and runs Compare-Object to produce a diff.

        Two parameter sets:
          ByTwoSnapshots   — compare BaselineSnapshotId vs CompareSnapshotId.
          AgainstCurrent   — use the baseline's original requested resources, including empty types, create a temp current-state
                             snapshot, and compare.
        Incomplete snapshots are rejected by default. A known-partial baseline is rejected
        before a current-state job is created. The explicit partial override is for investigation,
        not reliable unattended drift conclusions.
        Archived bundles created with Export-UTCMSnapshot -IncludeMetadata can be used
        as either input. Archived comparisons require complete snapshots with matching
        source tenants and original requested resource types.
        For breaking changes and mitigations, see:
        https://github.com/therealtadda/M365UTCMPowershell#breaking-changes-and-migration

    .PARAMETER BaselineSnapshotId
        GUID of the baseline snapshot (mandatory in both parameter sets).

    .PARAMETER BaselinePath
        Path to an exported snapshot bundle used as the baseline.

    .PARAMETER CompareSnapshotId
        GUID of the second snapshot to compare against (ByTwoSnapshots set only).

    .PARAMETER ComparePath
        Path to an exported snapshot bundle used for comparison.

    .PARAMETER PollingIntervalSeconds
        Seconds between polls when creating a current-state snapshot. Default: 10.

    .PARAMETER TimeoutSeconds
        Optional maximum wait for a newly created current-state snapshot.

    .PARAMETER ApiVersion
        Graph API version for service snapshots. Defaults to v1.0; beta is opt-in.

    .PARAMETER AllowPartialComparison
        Explicitly allow partiallySuccessful snapshots, with prominent warnings.
        Missing data and an empty diff cannot establish reliable drift or absence of drift.

    .OUTPUTS
        Array of diff objects with id, displayName, type, normalizedData, and SideIndicator.
        '=>' = added/changed in current. '<=' = missing/changed from baseline.

    .EXAMPLE
        Compare-UTCMConfiguration -BaselineSnapshotId $baseId -CompareSnapshotId $compId

    .EXAMPLE
        # Compare baseline to live tenant
        Compare-UTCMConfiguration -BaselineSnapshotId $baseId
    #>
    [CmdletBinding(DefaultParameterSetName='AgainstCurrent')]
    param(
        # Baseline is mandatory for both parameter sets
        [Parameter(Mandatory, ParameterSetName='ByTwoSnapshots')]
        [Parameter(Mandatory, ParameterSetName='AgainstCurrent')]
        [Parameter(Mandatory, ParameterSetName='SnapshotAndArchive')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "BaselineSnapshotId '$_' is not a valid GUID." }
            $true
        })]
        [string]$BaselineSnapshotId,

        [Parameter(Mandatory, ParameterSetName='ArchiveAgainstCurrent')]
        [Parameter(Mandatory, ParameterSetName='ArchiveAndSnapshot')]
        [Parameter(Mandatory, ParameterSetName='TwoArchives')]
        [ValidateNotNullOrEmpty()]
        [string]$BaselinePath,

        # Only required when comparing two static snapshots
        [Parameter(Mandatory, ParameterSetName='ByTwoSnapshots')]
        [Parameter(Mandatory, ParameterSetName='ArchiveAndSnapshot')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "CompareSnapshotId '$_' is not a valid GUID." }
            $true
        })]
        [string]$CompareSnapshotId,

        [Parameter(Mandatory, ParameterSetName='SnapshotAndArchive')]
        [Parameter(Mandatory, ParameterSetName='TwoArchives')]
        [ValidateNotNullOrEmpty()]
        [string]$ComparePath,

        # Only used for AgainstCurrent
        [Parameter(ParameterSetName='AgainstCurrent')]
        [Parameter(ParameterSetName='ArchiveAgainstCurrent')]
        [ValidateRange(5,300)]
        [int]$PollingIntervalSeconds = 10,

        [Parameter(ParameterSetName='AgainstCurrent')]
        [Parameter(ParameterSetName='ArchiveAgainstCurrent')]
        [ValidateRange(1,2147483647)]
        [int]$TimeoutSeconds,

        [switch]$AllowPartialComparison,

        [ValidateSet('v1.0','beta')]
        [string]$ApiVersion = 'v1.0'
    )

    $againstCurrent = $PSCmdlet.ParameterSetName -in @('AgainstCurrent', 'ArchiveAgainstCurrent')
    $baselineIsArchive = $PSCmdlet.ParameterSetName -in @('ArchiveAgainstCurrent', 'ArchiveAndSnapshot', 'TwoArchives')
    $comparisonIsArchive = $PSCmdlet.ParameterSetName -in @('SnapshotAndArchive', 'TwoArchives')
    $usesArchive = $baselineIsArchive -or $comparisonIsArchive

    if ($againstCurrent) {
        Ensure-GraphConnection
    } elseif (-not ($baselineIsArchive -and $comparisonIsArchive)) {
        Ensure-GraphConnection -ReadOnly
    }

    $allowPartial = $AllowPartialComparison -and -not $usesArchive
    if ($baselineIsArchive) {
        $baseline = Read-UTCMSnapshotBundle -Path $BaselinePath
    } else {
        $baseline = Get-UTCMSnapshot -SnapshotId $BaselineSnapshotId -IncludeDetails -ApiVersion $ApiVersion
    }
    Assert-UTCMComparableSnapshot -Snapshot $baseline -Role 'Baseline' -AllowPartialComparison:$allowPartial

    if ($againstCurrent) {
        $baselineResources = @(Get-UTCMComparisonResource -Snapshot $baseline)
        if ($baselineIsArchive) {
            $context = Get-MgContext
            $currentTenant = [string](Get-UTCMObjectField $context @('TenantId'))
            $baselineTenant = [string](Get-UTCMObjectField $baseline @('tenantId'))
            if ([string]::IsNullOrWhiteSpace($currentTenant) -or
                -not [string]::Equals($currentTenant, $baselineTenant, [StringComparison]::OrdinalIgnoreCase)) {
                throw 'Archived comparisons require the connected Graph tenant to match the source tenant.'
            }
        }
    } else {
        if ($comparisonIsArchive) {
            $compare = Read-UTCMSnapshotBundle -Path $ComparePath
        } else {
            $compare = Get-UTCMSnapshot -SnapshotId $CompareSnapshotId -IncludeDetails -ApiVersion $ApiVersion
        }
        Assert-UTCMComparableSnapshot -Snapshot $compare -Role 'Comparison' -AllowPartialComparison:$allowPartial
        if ($usesArchive) { Assert-UTCMSnapshotPair -Baseline $baseline -Comparison $compare }
    }

    if ($baselineIsArchive) {
        $baselineDetail = $baseline
    } else {
        $baselineDetail = Get-UTCMSnapshot -SnapshotId $BaselineSnapshotId -IncludeItems -ApiVersion $ApiVersion
    }
    Assert-UTCMComparableSnapshot -Snapshot $baselineDetail -Role 'Baseline' -AllowPartialComparison:$allowPartial

    # Fetch comparison snapshot (either current-state temp or another fixed snapshot)
    if ($againstCurrent) {
        $currentParams = @{
            Resources = $baselineResources
            PollingIntervalSeconds = $PollingIntervalSeconds
            AllowPartialComparison = $allowPartial
            ApiVersion = $ApiVersion
        }
        if ($PSBoundParameters.ContainsKey('TimeoutSeconds')) { $currentParams.TimeoutSeconds = $TimeoutSeconds }
        $compare = Get-UTCMCurrentStateSnapshot @currentParams
        Assert-UTCMComparableSnapshot -Snapshot $compare -Role 'Comparison' -AllowPartialComparison:$allowPartial
        $compareDetail = $compare
    } elseif ($comparisonIsArchive) {
        $compareDetail = $compare
    } else {
        $compareDetail = Get-UTCMSnapshot -SnapshotId $CompareSnapshotId -IncludeItems -ApiVersion $ApiVersion
        Assert-UTCMComparableSnapshot -Snapshot $compareDetail -Role 'Comparison' -AllowPartialComparison:$allowPartial
    }
    if ($usesArchive) { Assert-UTCMSnapshotPair -Baseline $baselineDetail -Comparison $compareDetail }

    foreach ($snapshot in @($baselineDetail, $compareDetail)) {
        $diagnostic = Get-UTCMSnapshotDiagnostic -Snapshot $snapshot
        if ($diagnostic.status -eq 'partiallySuccessful') {
            Write-Warning (("INCOMPLETE COMPARISON: -AllowPartialComparison includes snapshot '{0}' with status " +
                "'partiallySuccessful'. Missing/added rows may reflect extraction failures; an empty diff does not " +
                "prove absence of drift. Do not use these results as unattended drift conclusions. {1}") -f
                $diagnostic.id, $diagnostic.errorSummary)
        }
    }

    # Normalize to stable comparison set (avoid slow JSON roundtrips on entire object)
    $baselineItems = @($baselineDetail.configurationItems | Where-Object { $null -ne $_ } | ForEach-Object {
        [pscustomobject]@{
            id             = $_.id
            displayName    = $_.displayName
            type           = $_.type
            normalizedData = ConvertTo-NormalizedJson -InputObject $_.data
        }
    })

    $compareItems = @($compareDetail.configurationItems | Where-Object { $null -ne $_ } | ForEach-Object {
        [pscustomobject]@{
            id             = $_.id
            displayName    = $_.displayName
            type           = $_.type
            normalizedData = ConvertTo-NormalizedJson -InputObject $_.data
        }
    })

    # Compare by stable keys + normalized payload
    $diff = Compare-Object -ReferenceObject $baselineItems -DifferenceObject $compareItems `
                           -Property id, displayName, type, normalizedData -PassThru -CaseSensitive

    return $diff
}