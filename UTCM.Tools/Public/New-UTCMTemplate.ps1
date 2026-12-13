function New-UTCMTemplate {
    <#
    .SYNOPSIS
        Creates a preview configuration template with one initial baseline version.
    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Creates a template with exactly one version. A snapshot source must have
        succeeded. Versions are immutable; the service allows up to three.
    .PARAMETER DisplayName
        Template display name.
    .PARAMETER Description
        Optional template description.
    .PARAMETER BaselineDisplayName
        Initial baseline name; defaults to the template name followed by Baseline.
    .PARAMETER BaselineDescription
        Optional initial baseline description.
    .PARAMETER BaselineResources
        Baseline resource hashtables, as accepted by New-UTCMMonitor.
    .PARAMETER SnapshotId
        Successful snapshot to convert to an initial baseline.
    .PARAMETER ApiVersion
        Explicitly opt in to beta.
    .EXAMPLE
        New-UTCMTemplate -DisplayName 'Tenant baseline' -SnapshotId $id -ApiVersion beta
    #>
    [CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'FromResources')]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $DisplayName,
        [string] $Description,
        [string] $BaselineDisplayName,
        [string] $BaselineDescription,
        [Parameter(Mandatory, ParameterSetName = 'FromResources')][ValidateNotNullOrEmpty()][hashtable[]] $BaselineResources,
        [Parameter(Mandatory, ParameterSetName = 'FromSnapshot')]
        [ValidateScript({ if (-not (Validate-Guid $_)) { throw "SnapshotId '$_' is not a valid GUID." }; $true })]
        [string] $SnapshotId,
        [Parameter(Mandatory)][ValidateSet('beta')][string] $ApiVersion
    )

    if (-not $PSCmdlet.ShouldProcess($DisplayName, 'Create preview configuration template')) { return }
    Ensure-GraphConnection
    if (-not $BaselineDisplayName) { $BaselineDisplayName = "$DisplayName Baseline" }
    $resources = @(Resolve-UTCMBaselineResources -BaselineResources $BaselineResources -SnapshotId $SnapshotId -ApiVersion $ApiVersion)
    $baseline = @{ displayName = $BaselineDisplayName; resources = $resources }
    if ($BaselineDescription) { $baseline.description = $BaselineDescription }
    $body = @{ displayName = $DisplayName; versions = @(@{ baseline = $baseline }) }
    if ($Description) { $body.description = $Description }
    $uri = Get-UTCMApiUri -Uri $script:ConfigurationTemplatesUri -ApiVersion $ApiVersion
    Invoke-GraphRequestWithRetry -Method 'POST' -Uri $uri -Body $body
}
