function Remove-UTCMTemplate {
    <#
    .SYNOPSIS
        Deletes an explicitly selected preview configuration template.
    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Requests deletion of the template and its versions. The service rejects the
        request when a monitor references any version. No monitors are changed.
    .PARAMETER TemplateId
        Template identifier.
    .PARAMETER ApiVersion
        Explicitly opt in to beta.
    .EXAMPLE
        Remove-UTCMTemplate -TemplateId $id -ApiVersion beta -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string] $TemplateId,
        [Parameter(Mandatory)][ValidateSet('beta')][string] $ApiVersion
    )

    if (-not $PSCmdlet.ShouldProcess($TemplateId, 'Delete preview template and its versions')) { return }
    Ensure-GraphConnection
    $uri = (Get-UTCMApiUri -Uri $script:ConfigurationTemplatesUri -ApiVersion $ApiVersion) + '/' + [uri]::EscapeDataString($TemplateId)
    Invoke-GraphRequestWithRetry -Method 'DELETE' -Uri $uri | Out-Null
}
