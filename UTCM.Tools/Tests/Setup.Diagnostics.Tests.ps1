Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Read-only setup diagnostics' {
    BeforeAll {
        InModuleScope UTCM.Tools {
            $script:diagnosticStubs = @()
            foreach ($name in @('Get-MgServicePrincipal','Get-MgServicePrincipalAppRoleAssignment','Get-MgServicePrincipalMemberOf','New-MgServicePrincipal')) {
                if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
                    Set-Item -Path "Function:\script:$name" -Value {
                        [CmdletBinding()]
                        param($Filter, [switch]$All, $ServicePrincipalId, $AppId)
                        throw 'Unmocked directory command'
                    }
                    $script:diagnosticStubs += $name
                }
            }
        }
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}
        Mock -ModuleName UTCM.Tools Write-Log {}
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipal {
            param($Filter, $ServicePrincipalId)
            if ($Filter -match '6b91db1b') {
                [pscustomobject]@{ Id = 'admin-id'; DisplayName = 'M365 Admin Services'; AppRoles = @() }
            } elseif ($Filter -match '03b07b79') {
                [pscustomobject]@{ Id = 'utcm-id'; DisplayName = 'Tenant Configuration Management'; AppRoles = @() }
            } else {
                [pscustomobject]@{
                    Id = 'graph-id'; DisplayName = 'Microsoft Graph'
                    AppRoles = @([pscustomobject]@{
                        Id = 'copilot-role'; Value = 'CopilotPolicySettings.Read'; AllowedMemberTypes = @('Application')
                    })
                }
            }
        }
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipalAppRoleAssignment {
            [pscustomobject]@{ ResourceId = 'graph-id'; AppRoleId = 'copilot-role' }
        }
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipalMemberOf {}
        Mock -ModuleName UTCM.Tools New-MgServicePrincipal {}
    }

    AfterAll {
        InModuleScope UTCM.Tools {
            foreach ($name in $script:diagnosticStubs) { Remove-Item -Path "Function:\script:$name" }
            Remove-Variable -Name diagnosticStubs -Scope Script
        }
    }

    It 'Inspects M365 Admin Services without creating a principal' {
        $result = Test-UTCMSetup
        $result.M365AdminServicesProvisioned | Should -BeTrue
        $result.M365AdminServicesObjectId | Should -Be 'admin-id'
        $result.CopilotPolicySettingsReadGranted | Should -BeNullOrEmpty
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipal -Times 0 -Exactly
    }

    It 'Warns when the M365 Admin Services prerequisite is absent' {
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipal {} -ParameterFilter { $Filter -match '6b91db1b' }
        $warnings = @()
        $result = Test-UTCMSetup -WarningVariable warnings -WarningAction SilentlyContinue
        $result.M365AdminServicesProvisioned | Should -BeFalse
        ($warnings -join ' ') | Should -Match 'M365 Admin Services is not provisioned'
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipal -Times 0 -Exactly
    }

    It 'Checks the Agent and Copilot application permission on the Graph principal' {
        (Test-UTCMSetup -IncludePreview).CopilotPolicySettingsReadGranted | Should -BeTrue
        Should -Invoke -ModuleName UTCM.Tools Get-MgServicePrincipal -Times 1 -Exactly -ParameterFilter {
            $Filter -match '00000003-0000-0000-c000-000000000000'
        }
    }

    It 'Does not mistake an assignment to another API for the Graph workload permission' {
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipalAppRoleAssignment {
            [pscustomobject]@{ ResourceId = 'other-id'; AppRoleId = 'copilot-role' }
        }
        $warnings = @()
        $result = Test-UTCMSetup -IncludePreview -WarningVariable warnings -WarningAction SilentlyContinue
        $result.CopilotPolicySettingsReadGranted | Should -BeFalse
        ($warnings -join ' ') | Should -Match 'does not have the CopilotPolicySettings.Read'
    }

    It 'Propagates directory query failures instead of reporting a missing principal' {
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipal { throw 'Directory access denied' } -ParameterFilter {
            $Filter -match '6b91db1b'
        }
        { Test-UTCMSetup } | Should -Throw '*Directory access denied*'
    }
}
