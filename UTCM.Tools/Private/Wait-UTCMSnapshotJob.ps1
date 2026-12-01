function Wait-UTCMSnapshotJob {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] $Snapshot,
        [ValidateRange(5,300)][int] $PollingIntervalSeconds = 10,
        [ValidateRange(1,2147483647)][int] $TimeoutSeconds,
        [ValidateSet('v1.0','beta')][string] $ApiVersion = 'v1.0',
        [switch] $PollInitially
    )

    $job = $Snapshot
    $jobId = [string](Get-UTCMObjectField $job @('id'))
    if (-not (Validate-Guid $jobId)) {
        throw "The snapshot service did not return a valid job ID; inspect existing jobs before retrying."
    }
    $status = [string](Get-UTCMObjectField $job @('status'))
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $poll = $PollInitially -or $status -in @('notStarted', 'running')

    while ($poll) {
        if ($PSBoundParameters.ContainsKey('TimeoutSeconds')) {
            $remaining = $TimeoutSeconds - $timer.Elapsed.TotalSeconds
            if ($remaining -le 0) {
                $lastStatus = if ($status) { $status } else { 'not yet reported' }
                throw [System.TimeoutException]::new(
                    "Timed out waiting for snapshot job '$jobId'; last status: '$lastStatus'. The job was not deleted."
                )
            }
            $delay = [math]::Min($PollingIntervalSeconds, $remaining)
            Start-Sleep -Milliseconds ([int][math]::Ceiling($delay * 1000))
            if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
                $lastStatus = if ($status) { $status } else { 'not yet reported' }
                throw [System.TimeoutException]::new(
                    "Timed out waiting for snapshot job '$jobId'; last status: '$lastStatus'. The job was not deleted."
                )
            }
        } else {
            Start-Sleep -Seconds $PollingIntervalSeconds
        }

        $job = Get-UTCMSnapshot -SnapshotId $jobId -IncludeDetails -ApiVersion $ApiVersion
        $status = [string](Get-UTCMObjectField $job @('status'))
        if (Get-Command -Name Write-Log -ErrorAction SilentlyContinue) {
            Write-Log -Message "Snapshot status: $status" -Color Gray
        }
        $poll = $status -in @('notStarted', 'running')
    }

    return $job
}
