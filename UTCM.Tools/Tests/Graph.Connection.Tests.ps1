Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Graph connection permission handling' {
    InModuleScope UTCM.Tools {
        BeforeEach {
            Set-UTCMAuthenticationPreference -Reset
            $script:connectionTestContext = [pscustomobject]@{
                AuthType = 'Delegated'; Scopes = @('ConfigurationMonitoring.Read.All')
                Environment = 'Global'; TenantId = 'test-tenant'
            }
            Mock Get-MgContext { $script:connectionTestContext }
            Mock Connect-MgGraph {
                param($Scopes, $TenantId)
                $script:connectionTestContext = [pscustomobject]@{
                    AuthType = 'Delegated'; Scopes = $Scopes; TenantId = $TenantId
                }
            }
        }

        It 'Reuses a sufficient delegated read-only context without reconnecting' {
            Ensure-GraphConnection -ReadOnly
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Accepts read/write permission as satisfying the corresponding read permission' {
            $script:connectionTestContext.Scopes = @('ConfigurationMonitoring.ReadWrite.All','Application.ReadWrite.All')
            Ensure-GraphConnection -ReadOnly
            Ensure-GraphConnection -Scopes @('Application.Read.All')
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Rejects an insufficient existing context without silently replacing the tenant or account' {
            { Ensure-GraphConnection } | Should -Throw '*missing required scope*ConfigurationMonitoring.ReadWrite.All*'
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
            $script:connectionTestContext.TenantId | Should -Be 'test-tenant'
        }

        It 'Requests only the read permission for a new read-only connection' {
            $script:connectionTestContext = $null
            Ensure-GraphConnection -ReadOnly
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $Scopes.Count -eq 1 -and $Scopes[0] -eq 'ConfigurationMonitoring.Read.All' -and $NoWelcome
            }
        }

        It 'Honors explicitly requested setup scopes when ReadOnly is present' {
            $script:connectionTestContext = $null
            Ensure-GraphConnection -ReadOnly -Scopes @('Application.ReadWrite.All','AppRoleAssignment.ReadWrite.All')
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $Scopes -contains 'Application.ReadWrite.All' -and $Scopes -contains 'AppRoleAssignment.ReadWrite.All'
            }
        }

        It 'Leaves tenant, device code, and context scope unset for default sign-in' {
            $script:connectionTestContext = $null
            Ensure-GraphConnection
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                -not $TenantId -and -not $UseDeviceCode -and -not $ContextScope
            }
        }

        It 'Uses preferred tenant and device code with each command''s requested scopes' {
            Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -GraphAuthentication DeviceCode
            $script:connectionTestContext = $null
            Ensure-GraphConnection -ReadOnly
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $Scopes.Count -eq 1 -and $Scopes[0] -eq 'ConfigurationMonitoring.Read.All' -and
                $TenantId -eq 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -and $UseDeviceCode -and $ContextScope -eq 'Process'
            }
        }

        It 'Applies preferences automatically when a public monitor command connects' {
            Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -GraphAuthentication DeviceCode
            $script:connectionTestContext = $null
            Mock Invoke-GraphRequestWithRetry { @{ value = @() } }
            Get-UTCMMonitor | Out-Null
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $Scopes.Count -eq 1 -and $Scopes[0] -eq 'ConfigurationMonitoring.Read.All' -and
                $TenantId -eq 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -and $UseDeviceCode
            }
            Should -Invoke Invoke-GraphRequestWithRetry -Times 1 -Exactly
        }

        It 'Lets explicit tenant and false device switch override preferences for a single call' {
            Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -GraphAuthentication DeviceCode
            $script:connectionTestContext = $null
            Connect-UTCMGraph -Scopes 'Directory.Read.All' -TenantId '11111111-2222-3333-4444-555555555555' -UseDeviceCode:$false
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $TenantId -eq '11111111-2222-3333-4444-555555555555' -and -not $UseDeviceCode -and
                $Scopes.Count -eq 1 -and $Scopes[0] -eq 'Directory.Read.All' -and $ContextScope -eq 'Process'
            }
            $preference = Get-UTCMAuthenticationPreference
            $preference.TenantId | Should -Be ([guid]'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee')
            $preference.GraphAuthentication | Should -Be 'DeviceCode'
        }

        It 'Enforces the preferred tenant for an existing <AuthType> connection without reconnecting' -ForEach @(
            @{ AuthType = 'Delegated' }, @{ AuthType = 'AppOnly' }, @{ AuthType = 'UserProvidedAccessToken' }
        ) {
            Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            $script:connectionTestContext.AuthType = $AuthType
            $script:connectionTestContext.TenantId = '11111111-2222-3333-4444-555555555555'
            { Ensure-GraphConnection -ReadOnly } | Should -Throw '*does not match the requested tenant*'
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Rejects a missing preferred tenant on an existing context without reconnecting' {
            Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            $script:connectionTestContext.PSObject.Properties.Remove('TenantId')
            { Ensure-GraphConnection -ReadOnly } | Should -Throw '*does not match the requested tenant*'
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Preserves a matching preferred tenant but never escalates missing scopes' {
            Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -GraphAuthentication DeviceCode
            $script:connectionTestContext.TenantId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            { Ensure-GraphConnection } | Should -Throw '*missing required scope*'
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Propagates preferred device-code failures without interactive retry' {
            Set-UTCMAuthenticationPreference -GraphAuthentication DeviceCode
            $script:connectionTestContext = $null
            Mock Connect-MgGraph { throw 'Device denied' }
            { Ensure-GraphConnection -ReadOnly } | Should -Throw '*Device denied*'
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter { $UseDeviceCode }
        }

        It 'Connects with explicitly requested scopes and process scope using the public command' {
            $script:connectionTestContext = $null
            Connect-UTCMGraph -Scopes 'Directory.Read.All','Application.Read.All' `
                -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -UseDeviceCode
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $Scopes.Count -eq 2 -and $Scopes -contains 'Directory.Read.All' -and
                $Scopes -contains 'Application.Read.All' -and $UseDeviceCode -and
                $TenantId -eq 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -and $ContextScope -eq 'Process'
            }
        }

        It 'Uses process scope but keeps interactive sign-in by default for the public command' {
            $script:connectionTestContext = $null
            Connect-UTCMGraph -Scopes 'ConfigurationMonitoring.Read.All'
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $ContextScope -eq 'Process' -and -not $UseDeviceCode -and -not $TenantId
            }
        }

        It 'Retains an existing <AuthType> context when using the public command' -ForEach @(
            @{ AuthType = 'Delegated' }, @{ AuthType = 'AppOnly' }, @{ AuthType = 'UserProvidedAccessToken' }
        ) {
            $script:connectionTestContext.AuthType = $AuthType
            $script:connectionTestContext.TenantId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            Connect-UTCMGraph -Scopes 'ConfigurationMonitoring.Read.All' `
                -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -UseDeviceCode
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Rejects missing, invalid, or insufficient public connection inputs without reconnecting' {
            { Connect-UTCMGraph -Scopes @() } | Should -Throw
            { Connect-UTCMGraph -Scopes 'ConfigurationMonitoring.Read.All' -TenantId '00000000-0000-0000-0000-000000000000' } |
                Should -Throw '*TenantId*'
            { Connect-UTCMGraph -Scopes 'ConfigurationMonitoring.ReadWrite.All' } |
                Should -Throw '*missing required scope*'
            { Connect-UTCMGraph -Scopes 'ConfigurationMonitoring.Read.All' -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' } |
                Should -Throw '*does not match the requested tenant*'
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Targets a new interactive connection at the requested tenant without selecting device code' {
            $script:connectionTestContext = $null
            Ensure-GraphConnection -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $TenantId -eq 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -and
                $ContextScope -eq 'Process' -and -not $UseDeviceCode
            }
        }

        It 'Uses device code only when selected, with optional tenant targeting: <WithTenant>' -ForEach @(
            @{ WithTenant = $true }, @{ WithTenant = $false }
        ) {
            $script:connectionTestContext = $null
            $parameters = @{ UseDeviceCode = $true; Scopes = @('Directory.Read.All','Application.Read.All') }
            if ($WithTenant) { $parameters.TenantId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' }
            Ensure-GraphConnection @parameters
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $UseDeviceCode -and $ContextScope -eq 'Process' -and $NoWelcome -and
                $Scopes.Count -eq 2 -and $Scopes -contains 'Directory.Read.All' -and
                $Scopes -contains 'Application.Read.All' -and
                (($WithTenant -and $TenantId -eq 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee') -or
                 (-not $WithTenant -and -not $TenantId))
            }
        }

        It 'Routes SDK device-code output to the host instead of the null sink' {
            $script:connectionTestContext = $null
            $script:displayedDevicePrompt = $false
            Mock Connect-MgGraph {
                param($Scopes, $TenantId)
                'To sign in, open the device login page and enter ABCD-EFGH.'
                $script:connectionTestContext = [pscustomobject]@{
                    AuthType = 'Delegated'; Scopes = $Scopes; TenantId = $TenantId
                }
            }
            Mock Out-Default {
                $script:displayedDevicePrompt = $true
            }

            Ensure-GraphConnection -UseDeviceCode -Scopes 'Directory.Read.All'

            $script:displayedDevicePrompt | Should -BeTrue
            Should -Invoke Out-Default -Times 1 -Exactly
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter { $UseDeviceCode }
        }

        It 'Does not enable device code or change context scope for an explicitly false switch' {
            $script:connectionTestContext = $null
            Ensure-GraphConnection -UseDeviceCode:$false
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                -not $UseDeviceCode -and -not $ContextScope
            }
        }

        It 'Reuses a matching existing <AuthType> context even when device code is selected' -ForEach @(
            @{ AuthType = 'Delegated' }, @{ AuthType = 'AppOnly' }, @{ AuthType = 'UserProvidedAccessToken' }
        ) {
            $script:connectionTestContext.AuthType = $AuthType
            $script:connectionTestContext.TenantId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            Ensure-GraphConnection -ReadOnly -TenantId 'AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE' -UseDeviceCode
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Rejects an existing tenant mismatch before permission checks for <AuthType>' -ForEach @(
            @{ AuthType = 'Delegated' }, @{ AuthType = 'AppOnly' }, @{ AuthType = 'UserProvidedAccessToken' }
        ) {
            $script:connectionTestContext.AuthType = $AuthType
            $script:connectionTestContext.TenantId = '11111111-2222-3333-4444-555555555555'
            { Ensure-GraphConnection -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -UseDeviceCode } |
                Should -Throw '*does not match the requested tenant*Disconnect-MgGraph*'
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Rejects a newly established context with an unverified tenant: <ReturnedTenant>' -ForEach @(
            @{ ReturnedTenant = '11111111-2222-3333-4444-555555555555' },
            @{ ReturnedTenant = 'invalid' },
            @{ ReturnedTenant = $null },
            @{ ReturnedTenant = 'missing-property' }
        ) {
            $script:connectionTestContext = $null
            Mock Connect-MgGraph {
                param($Scopes)
                $script:connectionTestContext = [pscustomobject]@{
                    AuthType = 'Delegated'; Scopes = $Scopes; TenantId = $ReturnedTenant
                }
                if ($ReturnedTenant -eq 'missing-property') {
                    $script:connectionTestContext.PSObject.Properties.Remove('TenantId')
                }
            }
            { Ensure-GraphConnection -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' } |
                Should -Throw '*does not match the requested tenant*'
            Should -Invoke Connect-MgGraph -Times 1 -Exactly
        }

        It 'Rejects an invalid tenant before attempting authentication: <InvalidTenant>' -ForEach @(
            @{ InvalidTenant = 'not-a-guid' }, @{ InvalidTenant = '00000000-0000-0000-0000-000000000000' }
        ) {
            { Ensure-GraphConnection -TenantId $InvalidTenant } | Should -Throw '*TenantId*'
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Propagates authentication failure without trying another flow: <DeviceCode>' -ForEach @(
            @{ DeviceCode = $false }, @{ DeviceCode = $true }
        ) {
            $script:connectionTestContext = $null
            Mock Connect-MgGraph { throw 'account not found' }
            { Ensure-GraphConnection -UseDeviceCode:$DeviceCode } | Should -Throw '*account not found*'
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                [bool]$UseDeviceCode -eq $DeviceCode
            }
        }

        It 'Does not replace an app-only or caller-supplied-token connection: <AuthType>' -ForEach @(
            @{ AuthType = 'AppOnly' }, @{ AuthType = 'UserProvidedAccessToken' }
        ) {
            $script:connectionTestContext.AuthType = $AuthType
            $script:connectionTestContext.Scopes = @()
            Ensure-GraphConnection
            Should -Invoke Connect-MgGraph -Times 0 -Exactly
        }

        It 'Preserves an explicit monitoring write scope even if ReadOnly is specified' {
            $script:connectionTestContext = $null
            Ensure-GraphConnection -ReadOnly -Scopes @('ConfigurationMonitoring.ReadWrite.All')
            Should -Invoke Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
                $Scopes.Count -eq 1 -and $Scopes[0] -eq 'ConfigurationMonitoring.ReadWrite.All'
            }
        }

        It 'Throws if connection did not establish a context' {
            $script:connectionTestContext = $null
            Mock Connect-MgGraph {}
            { Ensure-GraphConnection -ReadOnly } | Should -Throw '*did not establish a Graph context*'
        }
    }
}
