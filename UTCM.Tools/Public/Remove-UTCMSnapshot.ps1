function Remove-UTCMSnapshot {
    <#
    .SYNOPSIS
        Deletes a UTCM snapshot job by ID.

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Sends DELETE /{apiVersion}/admin/configurationManagement/configurationSnapshotJobs/{id}
        to permanently remove a snapshot job and its associated artifact.

    .PARAMETER SnapshotId
        The GUID of the snapshot job to delete.

    .PARAMETER ApiVersion
        Graph API version. Defaults to v1.0; beta is an explicit preview opt-in.

    .EXAMPLE
        Remove-UTCMSnapshot -SnapshotId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'

    .EXAMPLE
        # Delete all failed snapshots
        Get-UTCMAvailableSnapshot -Status failed | ForEach-Object { Remove-UTCMSnapshot -SnapshotId $_.id }
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('id')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "SnapshotId '$_' is not a valid GUID." }
            $true
        })]
        [string] $SnapshotId,

        [ValidateSet('v1.0','beta')]
        [string] $ApiVersion = 'v1.0'
    )

    process {
        if (Get-Command -Name Ensure-GraphConnection -ErrorAction SilentlyContinue) {
            Ensure-GraphConnection
        }

        if (-not $PSCmdlet.ShouldProcess($SnapshotId, "Delete UTCM snapshot job")) {
            return
        }

        $jobsUri = Get-UTCMApiUri -Uri $script:SnapshotJobsUri -ApiVersion $ApiVersion
        $uri = "${jobsUri}/${SnapshotId}"
        Invoke-GraphRequestWithRetry -Method 'DELETE' -Uri $uri | Out-Null

        if (Get-Command -Name Write-Log -ErrorAction SilentlyContinue) {
            Write-Log -Message "Deleted snapshot job: $SnapshotId" -Color Green
        }
    }
}
