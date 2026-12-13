function Get-UTCMTemplate {
    <#
    .SYNOPSIS
        Lists or retrieves preview configuration templates.
    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Reads beta templates, optionally expanding versions and their baselines.
        Beta APIs are subject to change and require an explicit -ApiVersion beta.
    .PARAMETER TemplateId
        Template identifier. Omit to list templates.
    .PARAMETER IncludeVersions
        Expand the versions of each template.
    .PARAMETER IncludeBaseline
        Expand each version and its baseline.
    .PARAMETER ApiVersion
        Explicitly opt in to beta.
    .EXAMPLE
        Get-UTCMTemplate -TemplateId $id -IncludeBaseline -ApiVersion beta
    #>
    [CmdletBinding()]
    param(
        [ValidateNotNullOrEmpty()][string] $TemplateId,
        [switch] $IncludeVersions,
        [switch] $IncludeBaseline,
        [Parameter(Mandatory)][ValidateSet('beta')][string] $ApiVersion
    )

    Ensure-GraphConnection -ReadOnly
    $uri = Get-UTCMApiUri -Uri $script:ConfigurationTemplatesUri -ApiVersion $ApiVersion
    if ($TemplateId) { $uri += '/' + [uri]::EscapeDataString($TemplateId) }
    if ($IncludeBaseline) { $uri += '?$expand=versions($expand=baseline)' }
    elseif ($IncludeVersions) { $uri += '?$expand=versions' }

    if ($TemplateId) {
        return Invoke-GraphRequestWithRetry -Method 'GET' -Uri $uri
    }
    Get-UTCMGraphCollection -Uri $uri
}
