function New-UTCMSnapshot {
    <#
    .SYNOPSIS
        Creates a new UTCM configuration snapshot.

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Submits a createSnapshot request to the UTCM API and polls until the job reaches
        a terminal status (succeeded, failed, or partiallySuccessful).
        Resources can be specified explicitly or by combining JSON-backed presets.
        Terminal metadata explicitly includes resources, resourceLocation and errorDetails.
        Partial completion emits a warning but remains available for retrieval and export.

        DisplayName is auto-sanitized to meet the API constraint (letters, numbers, and spaces only).

        Basic allowances include 12 visible snapshot jobs, 20,000 extracted resources
        per month, and seven-day retention. Additional licensing can add capacity.

    .PARAMETER PollingIntervalSeconds
        Seconds between status polls while the job runs. Default: 10.

    .PARAMETER TimeoutSeconds
        Optional maximum time spent waiting for the job. A timeout includes the job ID
        and last observed status; it does not cancel the job or interrupt an in-flight request.

    .PARAMETER NoWait
        Return the submitted job immediately without polling.

    .PARAMETER ApiVersion
        Graph API version. Defaults to v1.0; beta is an explicit preview opt-in.

    .PARAMETER Resources
        Explicit UTCM resource identifiers, supplied instead of -Preset.

    .PARAMETER Preset
        One or more named presets. Default: TenantCore. Overlapping resource types are sent
        once in a single request. Full selects the reviewed v1.0 catalogue; FullWithBeta
        adds active preview types and requires -ApiVersion beta. Inspect with Get-UTCMPreset.
        Presets do not grant workload permissions or guarantee complete extraction.

    .PARAMETER DisplayName
        Friendly snapshot name (alphanumeric + spaces only; special characters stripped).

    .PARAMETER Description
        Snapshot description. Default: "Baseline snapshot".

    .OUTPUTS
        The completed job object, or the submitted job when -NoWait is used.

    .EXAMPLE
        New-UTCMSnapshot

    .EXAMPLE
        New-UTCMSnapshot -Preset ExchangeCore -DisplayName "Exchange Baseline"

    .EXAMPLE
        New-UTCMSnapshot -Preset ExchangeFull,AgentPreview -ApiVersion beta

    .EXAMPLE
        New-UTCMSnapshot -Preset FullWithBeta -ApiVersion beta

    .EXAMPLE
        New-UTCMSnapshot -Resources 'microsoft.exchange.sharedmailbox','microsoft.exchange.transportrule'
    #>
    [CmdletBinding(DefaultParameterSetName = 'Preset', SupportsShouldProcess = $true)]
    param(
        # How often to poll the job status
        [ValidateRange(5,300)]
        [int] $PollingIntervalSeconds = 10,

        [ValidateRange(1,2147483647)]
        [int] $TimeoutSeconds,

        [switch] $NoWait,

        [ValidateSet('v1.0','beta')]
        [string] $ApiVersion = 'v1.0',

        # Supply explicit UTCM resource identifiers (instead of -Preset)
        [Parameter(ParameterSetName = 'Explicit')]
        [string[]] $Resources,

        # Or pick JSON-backed presets (see Presets\resource-presets.json)
        [Parameter(ParameterSetName = 'Preset')]
        [ValidateNotNullOrEmpty()][string[]] $Preset = @('TenantCore'),

        # Friendly metadata
        [string] $DisplayName = $("UTCM Snapshot " + (Get-Date -Format 'yyyyMMdd HHmm')),
        [string] $Description = "Baseline snapshot"
    )

    # Resolve resources via JSON presets or explicit list, then warn (non-blocking) on unknown types
    $resourceList = [System.Collections.Generic.List[string]]::new()
    foreach ($resource in @(Resolve-UTCMResources -Resources $Resources -Preset $Preset)) {
        $resourceList.Add([string]$resource)
    }
    $effectiveResources = $resourceList.ToArray()
    Assert-UTCMSnapshotApiVersion -ApiVersion $ApiVersion -Preset $Preset -Resources $effectiveResources
    Test-UTCMResourceTypes -Resources $effectiveResources -ApiVersion $ApiVersion | Out-Null

    # UTCM API allows only letters, digits, and spaces in displayName
    $DisplayName = ($DisplayName -replace '[^a-zA-Z0-9 ]', ' ') -replace '\s+', ' '
    $DisplayName = $DisplayName.Trim()

    if (-not $PSCmdlet.ShouldProcess($DisplayName, "Create UTCM snapshot")) {
        return
    }

    if (Get-Command -Name Ensure-GraphConnection -ErrorAction SilentlyContinue) {
        Ensure-GraphConnection
    }

    $body = @{
        displayName = $DisplayName
        description = $Description
        resources   = $effectiveResources
    }

    if (Get-Command -Name Write-Log -ErrorAction SilentlyContinue) {
        Write-Log -Message ("Starting UTCM snapshot: {0} (resources={1})" -f $DisplayName, ($effectiveResources -join ', ')) -Color Cyan
    }

    # --- Start the snapshot job (UTCM action endpoint) ---
    $uri = Get-UTCMApiUri -Uri $script:CreateSnapshotActionUri -ApiVersion $ApiVersion
    $job = Invoke-GraphRequestWithRetry -Method 'POST' -Uri $uri -Body $body
    $jobId = [string](Get-UTCMObjectField $job @('id'))
    if (-not (Validate-Guid $jobId)) {
        throw "The snapshot service did not return a valid job ID; inspect existing jobs before retrying."
    }
    if ($NoWait) { return $job }

    $waitParams = @{ Snapshot = $job; PollInitially = $true; PollingIntervalSeconds = $PollingIntervalSeconds; ApiVersion = $ApiVersion }
    if ($PSBoundParameters.ContainsKey('TimeoutSeconds')) { $waitParams.TimeoutSeconds = $TimeoutSeconds }
    $status = Wait-UTCMSnapshotJob @waitParams

    # --- Terminal evaluation ---
    $diagnostic = Get-UTCMSnapshotDiagnostic -Snapshot $status
    if ($diagnostic.status -notin @('succeeded','partiallySuccessful')) {
        throw ("Snapshot job '{0}' failed with status '{1}'. {2}" -f
            $diagnostic.id, $diagnostic.status, $diagnostic.errorSummary)
    }
    if ($diagnostic.status -eq 'partiallySuccessful') {
        Write-Warning (("Snapshot job '{0}' completed partiallySuccessful; extraction is incomplete. {1} " +
            "Keep the job metadata or export the snapshot to retain diagnostics. Do not treat missing data as drift.") -f
            $diagnostic.id, $diagnostic.errorSummary)
    }

    if (Get-Command -Name Write-Log -ErrorAction SilentlyContinue) {
        $color = if ($diagnostic.status -eq 'succeeded') { 'Green' } else { 'Yellow' }
        Write-Log -Message ("Snapshot job '{0}' completed with status '{1}'." -f $status.id, $status.status) -Color $color
    }

    return $status
}