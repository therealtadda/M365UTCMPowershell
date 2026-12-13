function New-UTCMTemplateVersion {
    <#
    .SYNOPSIS
        Creates a new immutable version of a preview configuration template.
    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Adds a baseline version without deleting old versions or moving monitors.
        The service allows up to three versions. Snapshot sources must have succeeded.
    .PARAMETER TemplateId
        Template identifier.
    .PARAMETER BaselineDisplayName
        Name for the version's baseline.
    .PARAMETER BaselineDescription
        Optional baseline description.
    .PARAMETER BaselineResources
        Baseline resource hashtables, as accepted by New-UTCMMonitor.
    .PARAMETER SnapshotId
        Successful snapshot to convert to a baseline.
    .PARAMETER ApiVersion
        Explicitly opt in to beta.
    .EXAMPLE
        New-UTCMTemplateVersion -TemplateId $id -BaselineDisplayName 'Revised' -BaselineResources $resources -ApiVersion beta
    #>
    [CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'FromResources')]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $TemplateId,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $BaselineDisplayName,
        [string] $BaselineDescription,
        [Parameter(Mandatory, ParameterSetName = 'FromResources')][ValidateNotNullOrEmpty()][hashtable[]] $BaselineResources,
        [Parameter(Mandatory, ParameterSetName = 'FromSnapshot')]
        [ValidateScript({ if (-not (Validate-Guid $_)) { throw "SnapshotId '$_' is not a valid GUID." }; $true })]
        [string] $SnapshotId,
        [Parameter(Mandatory)][ValidateSet('beta')][string] $ApiVersion
    )

    if (-not $PSCmdlet.ShouldProcess($TemplateId, 'Create preview configuration template version')) { return }
    Ensure-GraphConnection
    $resources = @(Resolve-UTCMBaselineResources -BaselineResources $BaselineResources -SnapshotId $SnapshotId -ApiVersion $ApiVersion)
    $baseline = @{ displayName = $BaselineDisplayName; resources = $resources }
    if ($BaselineDescription) { $baseline.description = $BaselineDescription }
    $uri = (Get-UTCMApiUri -Uri $script:ConfigurationTemplatesUri -ApiVersion $ApiVersion) +
        '/' + [uri]::EscapeDataString($TemplateId) + '/versions'
    Invoke-GraphRequestWithRetry -Method 'POST' -Uri $uri -Body @{ baseline = $baseline }
}
