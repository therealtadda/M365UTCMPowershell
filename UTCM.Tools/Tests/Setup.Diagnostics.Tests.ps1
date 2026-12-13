Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Read-only setup diagnostics' {
    BeforeAll {
        InModuleScope UTCM.Tools {
            $script:setupConnectionImplementation = ${function:Ensure-GraphConnection}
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
            Remove-Variable -Name setupConnectionImplementation -Scope Script
        }
    }

    It 'Inspects M365 Admin Services without creating a principal' {
        $result = Test-UTCMSetup
        $result.M365AdminServicesProvisioned | Should -BeTrue
        $result.M365AdminServicesObjectId | Should -Be 'admin-id'
        $result.CopilotPolicySettingsReadGranted | Should -BeNullOrEmpty
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipal -Times 0 -Exactly
    }

    It 'Forwards explicit tenant and device-code options with the diagnostic scopes' {
        Test-UTCMSetup -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -UseDeviceCode | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly -ParameterFilter {
            $TenantId -eq [guid]'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -and $UseDeviceCode -and
            $Scopes.Count -eq 2 -and $Scopes -contains 'Directory.Read.All' -and $Scopes -contains 'Application.Read.All'
        }
    }

    It 'Forwards an explicitly false device-code option instead of applying the preference' {
        Set-UTCMAuthenticationPreference -GraphAuthentication DeviceCode
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {
            param($Scopes, [switch]$UseDeviceCode)
            if (-not $PSBoundParameters.ContainsKey('UseDeviceCode') -or $UseDeviceCode) {
                throw 'Expected an explicit false device-code switch.'
            }
        }
        try {
            Test-UTCMSetup -UseDeviceCode:$false | Out-Null
            Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly
        } finally {
            Set-UTCMAuthenticationPreference -Reset
        }
    }

    It 'Does not supply authentication overrides by default' {
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {
            if ($PSBoundParameters.ContainsKey('TenantId') -or $PSBoundParameters.ContainsKey('UseDeviceCode')) {
                throw 'Unexpected authentication override'
            }
        }
        Test-UTCMSetup | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly
    }

    It 'Rejects an invalid tenant before connection or diagnostic queries: <InvalidTenant>' -ForEach @(
        @{ InvalidTenant = 'invalid' }, @{ InvalidTenant = '00000000-0000-0000-0000-000000000000' }
    ) {
        { Test-UTCMSetup -TenantId $InvalidTenant } | Should -Throw '*TenantId*'
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Get-MgServicePrincipal -Times 0 -Exactly
    }

    It 'Prevents directory queries for a mismatching tenant on an existing or new connection: <NewConnection>' -ForEach @(
        @{ NewConnection = $false }, @{ NewConnection = $true }
    ) {
        InModuleScope UTCM.Tools -Parameters @{ NewConnection = $NewConnection } {
            Mock Ensure-GraphConnection {
                param($Scopes, $TenantId, [switch]$UseDeviceCode)
                & $script:setupConnectionImplementation @PSBoundParameters
            }
            $script:setupTenantContext = if ($NewConnection) { $null } else {
                [pscustomobject]@{ TenantId = '11111111-2222-3333-4444-555555555555'; AuthType = 'AppOnly' }
            }
            Mock Get-MgContext { $script:setupTenantContext }
            Mock Connect-MgGraph {
                $script:setupTenantContext = [pscustomobject]@{
                    TenantId = '11111111-2222-3333-4444-555555555555'; AuthType = 'AppOnly'
                }
            }
            try {
                { Test-UTCMSetup -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' } |
                    Should -Throw '*does not match the requested tenant*'
                Should -Invoke Get-MgServicePrincipal -Times 0 -Exactly
                Should -Invoke Connect-MgGraph -Times ([int]$NewConnection) -Exactly
            } finally {
                Remove-Variable -Name setupTenantContext -Scope Script
            }
        }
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
