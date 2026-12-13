function Remove-UTCMTemplateVersion {
    <#
    .SYNOPSIS
        Deletes one explicitly selected preview template version.
    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Requires a numbered version, not latest. The service rejects deletion while
        any monitor references it. No monitors or other versions are changed.
    .PARAMETER TemplateId
        Template identifier.
    .PARAMETER Version
        Explicit numbered version to remove.
    .PARAMETER ApiVersion
        Explicitly opt in to beta.
    .EXAMPLE
        Remove-UTCMTemplateVersion -TemplateId $id -Version 1 -ApiVersion beta -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $TemplateId,
        [Parameter(Mandatory)][ValidatePattern('^[1-9][0-9]*$')][string] $Version,
        [Parameter(Mandatory)][ValidateSet('beta')][string] $ApiVersion
    )

    if (-not $PSCmdlet.ShouldProcess("$TemplateId version $Version", 'Delete preview configuration template version')) { return }
    Ensure-GraphConnection
    $uri = (Get-UTCMApiUri -Uri $script:ConfigurationTemplatesUri -ApiVersion $ApiVersion) +
        '/' + [uri]::EscapeDataString($TemplateId) + '/versions/' + [uri]::EscapeDataString($Version)
    Invoke-GraphRequestWithRetry -Method 'DELETE' -Uri $uri | Out-Null
}
