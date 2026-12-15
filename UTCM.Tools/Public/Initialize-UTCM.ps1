function Initialize-UTCM {
<#
.SYNOPSIS
One-shot convenience to set up UTCM SP and grant workload access (uses Ensure-GraphConnection internally).

.DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

Runs Enable-UTCM then Grant-UTCMWorkloadAccess with your chosen workload set.
Prompts before privileged setup. -WhatIf previews the selected workloads without connecting or making grants.

.PARAMETER Workloads
Workloads to configure. EntraAuthenticationMethods grants authentication method policy read access,
and AgentAndCopilot grants preview read access, only when explicitly selected. The default remains
Entra, Exchange, Intune, SecurityAndCompliance, and Teams.

.PARAMETER ExchangeUseDeviceCode
Use device-code authentication for a new Exchange Online connection. Existing
usable connections are reused; this does not verify their tenant. Overrides the
Exchange method preference, including when explicitly false.

.EXAMPLE
Initialize-UTCM -Workloads Entra,Exchange,Intune,SecurityAndCompliance,Teams

.EXAMPLE
Initialize-UTCM -Workloads AgentAndCopilot

.EXAMPLE
Initialize-UTCM -Workloads EntraAuthenticationMethods
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact='High')]
    param(
        [ValidateSet('Entra','Exchange','Intune','SecurityAndCompliance','Teams','EntraAuthenticationMethods','AgentAndCopilot')]
        [string[]]$Workloads = @('Entra','Exchange','Intune','SecurityAndCompliance','Teams'),
        [switch]$ExchangeUseDeviceCode
    )

    if (-not $PSCmdlet.ShouldProcess("UTCM setup for workloads: $($Workloads -join ', ')", 'Create the official service principal and grant workload permissions')) {
        return
    }

    try {
        $scopes = @('Application.ReadWrite.All','AppRoleAssignment.ReadWrite.All')
        if ('Teams' -in $Workloads) { $scopes += 'RoleManagement.ReadWrite.Directory' }
        Ensure-GraphConnection -Scopes $scopes
        Write-Log -Color Cyan -Message "Initializing UTCM setup..."
        $null = Enable-UTCM -Confirm:$false
        $grantParameters = @{ Workloads = $Workloads; Confirm = $false }
        if ($PSBoundParameters.ContainsKey('ExchangeUseDeviceCode')) {
            $grantParameters.ExchangeUseDeviceCode = $ExchangeUseDeviceCode
        }
        Grant-UTCMWorkloadAccess @grantParameters
        Write-Log -Color Green -Message "UTCM initialization complete."
    } catch {
        Write-Log -Color Red -Message "Initialize-UTCM failed: $($_.Exception.Message)"
        throw
    }
}