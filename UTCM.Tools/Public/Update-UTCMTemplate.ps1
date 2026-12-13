function Update-UTCMTemplate {
    <#
    .SYNOPSIS
        Renames a preview configuration template.
    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Updates the template display name. Baselines are immutable; create a new
        version to change one. Existing monitor references are not changed.
    .PARAMETER TemplateId
        Template identifier.
    .PARAMETER DisplayName
        New template display name.
    .PARAMETER ApiVersion
        Explicitly opt in to beta.
    .EXAMPLE
        Update-UTCMTemplate -TemplateId $id -DisplayName 'New name' -ApiVersion beta
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $TemplateId,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $DisplayName,
        [Parameter(Mandatory)][ValidateSet('beta')][string] $ApiVersion
    )

    if (-not $PSCmdlet.ShouldProcess($TemplateId, 'Rename preview configuration template')) { return }
    Ensure-GraphConnection
    $uri = (Get-UTCMApiUri -Uri $script:ConfigurationTemplatesUri -ApiVersion $ApiVersion) + '/' + [uri]::EscapeDataString($TemplateId)
    Invoke-GraphRequestWithRetry -Method 'PATCH' -Uri $uri -Body @{ displayName = $DisplayName } | Out-Null
}
