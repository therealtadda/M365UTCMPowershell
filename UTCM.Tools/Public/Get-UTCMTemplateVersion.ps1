function Get-UTCMTemplateVersion {
    <#
    .SYNOPSIS
        Lists or retrieves versions of a preview configuration template.
    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Versions are immutable. Specify latest to inspect the highest-numbered version.
        Optionally expand the baseline and internal or external monitor references.
    .PARAMETER TemplateId
        Template identifier.
    .PARAMETER Version
        Version number or latest. Omit to list versions.
    .PARAMETER IncludeBaseline
        Expand each version's baseline.
    .PARAMETER IncludeMonitorReferences
        Expand internal monitors and external monitor IDs.
    .PARAMETER ApiVersion
        Explicitly opt in to beta.
    .EXAMPLE
        Get-UTCMTemplateVersion -TemplateId $id -Version 1 -IncludeBaseline -ApiVersion beta
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $TemplateId,
        [ValidatePattern('^(?:[1-9][0-9]*|latest)$')][string] $Version,
        [switch] $IncludeBaseline,
        [switch] $IncludeMonitorReferences,
        [Parameter(Mandatory)][ValidateSet('beta')][string] $ApiVersion
    )

    Ensure-GraphConnection -ReadOnly
    $uri = (Get-UTCMApiUri -Uri $script:ConfigurationTemplatesUri -ApiVersion $ApiVersion) +
        '/' + [uri]::EscapeDataString($TemplateId) + '/versions'
    if ($Version) { $uri += '/' + [uri]::EscapeDataString($Version) }

    $expand = @()
    if ($IncludeBaseline) { $expand += 'baseline' }
    if ($IncludeMonitorReferences) {
        $expand += 'referencedInternalMonitors'
        $expand += 'referencedExternalMonitors($expand=monitors($select=id))'
    }
    if ($expand.Count -gt 0) { $uri += '?$expand=' + [uri]::EscapeDataString(($expand -join ',')) }
    if ($Version) {
        return Invoke-GraphRequestWithRetry -Method 'GET' -Uri $uri
    }
    Get-UTCMGraphCollection -Uri $uri
}
