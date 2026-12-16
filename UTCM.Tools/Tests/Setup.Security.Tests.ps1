Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Privileged setup safety and permission requirements' {
    BeforeAll {
        InModuleScope UTCM.Tools {
            $script:setupTestStubs = @()
            foreach ($name in @(
                'Get-MgServicePrincipal','New-MgServicePrincipal',
                'Get-MgServicePrincipalAppRoleAssignment','New-MgServicePrincipalAppRoleAssignment',
                'Get-MgDirectoryRole','Get-MgDirectoryRoleTemplate','New-MgDirectoryRole',
                'Get-MgDirectoryRoleMember','New-MgDirectoryRoleMemberByRef',
                'Get-ServicePrincipal','New-ServicePrincipal','Get-ManagementRoleAssignment','New-ManagementRoleAssignment',
                'Get-ConnectionInformation'
            )) {
                if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
                    Set-Item -Path "Function:\script:$name" -Value {
                        [CmdletBinding()]
                        param($Filter, [switch]$All, $AppId, $ServicePrincipalId, $DirectoryRoleId, $BodyParameter,
                              $Identity, $ObjectId, $DisplayName, $RoleAssignee, $Role, $Name, $App)
                        throw "Unmocked SDK command: $($PSBoundParameters.Keys -join ', ')"
                    }
                    if (-not (Get-Command Connect-ExchangeOnline -ErrorAction SilentlyContinue)) {
                        Set-Item Function:\script:Connect-ExchangeOnline {
                            [CmdletBinding()]
                            param([switch]$Device, [switch]$ShowBanner)
                            throw 'Unmocked Exchange sign-in'
                        }
                        $script:setupTestStubs += 'Connect-ExchangeOnline'
                    }
                    $script:setupTestStubs += $name
                }
            }
        }
        Mock -ModuleName UTCM.Tools Write-Log {}
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}
        Mock -ModuleName UTCM.Tools Resolve-UTCMGraphUri { param($Uri) "https://graph.microsoft.com$Uri" }
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipal {
            param($Filter)
            if ($Filter -match '03b07b79-c5bc-4b5e-9bfa-13acf4a99998') {
                [pscustomobject]@{ Id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'UTCM' }
            } else {
                [pscustomobject]@{
                    Id = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'
                    DisplayName = 'Microsoft Graph'
                    AppRoles = @(
                        'Policy.Read.All','Directory.Read.All','Organization.Read.All','TeamSettings.Read.All',
                        'CopilotPolicySettings.Read','Policy.Read.AuthenticationMethod','AdministrativeUnit.Read.All',
                        'RoleManagement.Read.Directory','EntitlementManagement.Read.All','Group.Read.All',
                        'DeviceManagementConfiguration.Read.All','DeviceManagementScripts.Read.All','Team.ReadBasic.All' |
                            ForEach-Object {
                                [pscustomobject]@{
                                    Value = $_
                                    Id = switch ($_) {
                                        'CopilotPolicySettings.Read' { 'ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee' }
                                        'Policy.Read.AuthenticationMethod' { 'aaaaaaaa-1111-2222-3333-444444444444' }
                                        'AdministrativeUnit.Read.All' { '134fd756-38ce-4afd-ba33-e9623dbe66c2' }
                                        'RoleManagement.Read.Directory' { '483bed4a-2ad3-4361-a73b-c83ccdbdc53c' }
                                        'EntitlementManagement.Read.All' { 'c74fd47d-ed3c-45c3-9a9e-b8676de685d2' }
                                        'Group.Read.All' { '5b567255-7703-4780-807c-7be8301ae99b' }
                                        'DeviceManagementConfiguration.Read.All' { 'dc377aa6-52d8-4e23-b271-2a7ae04cedf3' }
                                        'DeviceManagementScripts.Read.All' { 'c7a5be92-2b3d-4540-8a67-c96dcaae8b43' }
                                        'Organization.Read.All' { '498476ce-e0fe-48b0-b801-37ba7e2685c6' }
                                        'Team.ReadBasic.All' { '2280dda6-0bfd-44ee-a2f4-cb867cfc4c1e' }
                                        default { 'cccccccc-bbbb-cccc-dddd-eeeeeeeeeeee' }
                                    }
                                    AllowedMemberTypes = @('Application'); IsEnabled = $true
                                }
                            }
                    )
                }
            }
        }
        Mock -ModuleName UTCM.Tools New-MgServicePrincipal {}
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipalAppRoleAssignment {}
        Mock -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment {}
        Mock -ModuleName UTCM.Tools Get-MgDirectoryRole {
            [pscustomobject]@{ Id = 'dddddddd-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'Global Reader' }
        }
        Mock -ModuleName UTCM.Tools Get-MgDirectoryRoleTemplate {
            [pscustomobject]@{ Id = 'eeeeeeee-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'Global Reader' }
        }
        Mock -ModuleName UTCM.Tools New-MgDirectoryRole {
            [pscustomobject]@{ Id = 'dddddddd-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'Global Reader' }
        }
        Mock -ModuleName UTCM.Tools Get-MgDirectoryRoleMember {}
        Mock -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef {}
    }

    AfterAll {
        InModuleScope UTCM.Tools {
            foreach ($name in $script:setupTestStubs) {
                Remove-Item -Path "Function:\script:$name"
            }
            Remove-Variable -Name setupTestStubs -Scope Script
        }
    }

    BeforeEach {
        Set-UTCMAuthenticationPreference -Reset
    }

    It 'Supports high-impact confirmation and WhatIf on <Command>' -ForEach @(
        @{ Command = 'Initialize-UTCM' }, @{ Command = 'Enable-UTCM' }, @{ Command = 'Grant-UTCMWorkloadAccess' }
    ) {
        $commandInfo = Get-Command $Command
        $commandInfo.Parameters.Keys | Should -Contain 'WhatIf'
        ($commandInfo.ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }).ConfirmImpact |
            Should -Be 'High'
        & $Command -WhatIf
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Get-MgServicePrincipal -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipal -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRole -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 0 -Exactly
    }

    It 'Requests only the service-principal creation scope in Enable' {
        Enable-UTCM -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly -ParameterFilter {
            $Scopes.Count -eq 1 -and $Scopes[0] -eq 'Application.ReadWrite.All'
        }
    }

    It 'Does not request role management for the Entra starter option' {
        Grant-UTCMWorkloadAccess -Workloads Entra -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly -ParameterFilter {
            $Scopes.Count -eq 2 -and $Scopes -contains 'Application.ReadWrite.All' -and
            $Scopes -contains 'AppRoleAssignment.ReadWrite.All' -and $Scopes -notcontains 'Directory.ReadWrite.All'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 0 -Exactly -ParameterFilter {
            $BodyParameter.AppRoleId -eq 'aaaaaaaa-1111-2222-3333-444444444444'
        }
    }

    It 'Grants exactly the documented read application roles and deduplicates overlapping workload selections' {
        Mock -ModuleName UTCM.Tools Get-MgDirectoryRole -ParameterFilter { $Filter -eq "displayName eq 'Security Reader'" } {
            [pscustomobject]@{ Id = 'dddddddd-1111-2222-3333-444444444444'; DisplayName = 'Security Reader' }
        }

        Grant-UTCMWorkloadAccess -Workloads EntraAdministrativeUnits,EntraEntitlementManagement,`
            IntuneWindowsCompliance,Teams,TeamsUser,TeamsUser -Confirm:$false

        $roleIds = @(
            '134fd756-38ce-4afd-ba33-e9623dbe66c2', '483bed4a-2ad3-4361-a73b-c83ccdbdc53c',
            'c74fd47d-ed3c-45c3-9a9e-b8676de685d2', '5b567255-7703-4780-807c-7be8301ae99b',
            'dc377aa6-52d8-4e23-b271-2a7ae04cedf3', 'c7a5be92-2b3d-4540-8a67-c96dcaae8b43',
            '498476ce-e0fe-48b0-b801-37ba7e2685c6', '2280dda6-0bfd-44ee-a2f4-cb867cfc4c1e',
            'cccccccc-bbbb-cccc-dddd-eeeeeeeeeeee'
        )
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times $roleIds.Count -Exactly
        foreach ($roleId in $roleIds) {
            Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 1 -Exactly -ParameterFilter {
                $BodyParameter.AppRoleId -eq $roleId -and $BodyParameter.ResourceId -eq 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'
            }
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 2 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 1 -Exactly -ParameterFilter {
            $DirectoryRoleId -eq 'dddddddd-1111-2222-3333-444444444444'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 1 -Exactly -ParameterFilter {
            $DirectoryRoleId -eq 'dddddddd-bbbb-cccc-dddd-eeeeeeeeeeee'
        }
    }

    It 'Requests directory-role management in both setup entry points for the Entra Security Reader options' {
        Mock -ModuleName UTCM.Tools Get-MgDirectoryRole {
            [pscustomobject]@{ Id = 'dddddddd-1111-2222-3333-444444444444'; DisplayName = 'Security Reader' }
        }
        Mock -ModuleName UTCM.Tools Enable-UTCM {}
        Initialize-UTCM -Workloads EntraAdministrativeUnits,EntraEntitlementManagement -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 2 -Exactly -ParameterFilter {
            $Scopes.Count -eq 3 -and $Scopes -contains 'RoleManagement.ReadWrite.Directory' -and
                $Scopes -contains 'AppRoleAssignment.ReadWrite.All' -and $Scopes -contains 'Application.ReadWrite.All'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 3 -Exactly
    }

    It 'Leaves resource-specific setup entirely offline under WhatIf' {
        $workloads = @('EntraAdministrativeUnits','EntraEntitlementManagement','IntuneWindowsCompliance','TeamsUser')
        Grant-UTCMWorkloadAccess -Workloads $workloads -WhatIf
        Initialize-UTCM -Workloads $workloads -WhatIf
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Get-MgServicePrincipal -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 0 -Exactly
    }

    It 'Grants authentication method policy read access only when explicitly selected' {
        Grant-UTCMWorkloadAccess -Workloads EntraAuthenticationMethods -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly -ParameterFilter {
            $Scopes.Count -eq 2 -and $Scopes -contains 'Application.ReadWrite.All' -and
            $Scopes -contains 'AppRoleAssignment.ReadWrite.All' -and $Scopes -notcontains 'Policy.Read.AuthenticationMethod'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 1 -Exactly -ParameterFilter {
            $BodyParameter.AppRoleId -eq 'aaaaaaaa-1111-2222-3333-444444444444' -and
            $BodyParameter.ResourceId -eq 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 0 -Exactly
    }

    It 'Does not grant authentication method policy read access when already assigned' {
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipalAppRoleAssignment {
            [pscustomobject]@{
                ResourceId = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'
                AppRoleId = 'aaaaaaaa-1111-2222-3333-444444444444'
            }
        }
        Grant-UTCMWorkloadAccess -Workloads EntraAuthenticationMethods -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 0 -Exactly
    }

    It 'Does not connect or grant authentication method policy access under WhatIf' {
        Grant-UTCMWorkloadAccess -Workloads EntraAuthenticationMethods -WhatIf
        Initialize-UTCM -Workloads EntraAuthenticationMethods -WhatIf
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 0 -Exactly
    }

    It 'Forwards authentication method workload selection through initialization' {
        Mock -ModuleName UTCM.Tools Enable-UTCM {}
        Mock -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess {}
        Initialize-UTCM -Workloads EntraAuthenticationMethods -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess -Times 1 -Exactly -ParameterFilter {
            $Workloads.Count -eq 1 -and $Workloads[0] -eq 'EntraAuthenticationMethods'
        }
    }

    It 'Grants the Agent and Copilot application role only when explicitly selected' {
        Grant-UTCMWorkloadAccess -Workloads AgentAndCopilot -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly -ParameterFilter {
            $Scopes.Count -eq 2 -and $Scopes -contains 'Application.ReadWrite.All' -and
            $Scopes -contains 'AppRoleAssignment.ReadWrite.All' -and $Scopes -notcontains 'CopilotPolicySettings.Read'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 1 -Exactly -ParameterFilter {
            $BodyParameter.AppRoleId -eq 'ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee' -and
            $BodyParameter.ResourceId -eq 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 0 -Exactly
    }

    It 'Does not grant the preview role when it is already assigned' {
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipalAppRoleAssignment {
            [pscustomobject]@{
                ResourceId = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'
                AppRoleId = 'ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee'
            }
        }
        Grant-UTCMWorkloadAccess -Workloads AgentAndCopilot -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 0 -Exactly
    }

    It 'Does not connect or grant preview access under WhatIf' {
        Grant-UTCMWorkloadAccess -Workloads AgentAndCopilot -WhatIf
        Initialize-UTCM -Workloads AgentAndCopilot -WhatIf
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 0 -Exactly
    }

    It 'Forwards preview workload selection through initialization' {
        Mock -ModuleName UTCM.Tools Enable-UTCM {}
        Mock -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess {}
        Initialize-UTCM -Workloads AgentAndCopilot -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess -Times 1 -Exactly -ParameterFilter {
            $Workloads.Count -eq 1 -and $Workloads[0] -eq 'AgentAndCopilot'
        }
    }

    It 'Keeps preview access out of the default initialization workloads' {
        Mock -ModuleName UTCM.Tools Enable-UTCM {}
        Mock -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess {}
        Initialize-UTCM -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess -Times 1 -Exactly -ParameterFilter {
            $Workloads.Count -eq 5 -and $Workloads -notcontains 'AgentAndCopilot' -and
            $Workloads -notcontains 'EntraAuthenticationMethods' -and
            $Workloads -contains 'Entra' -and $Workloads -contains 'Exchange' -and
            $Workloads -contains 'Intune' -and $Workloads -contains 'SecurityAndCompliance' -and
            $Workloads -contains 'Teams'
        }
    }

    It 'Fails rather than granting an unavailable preview application role' {
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipal {
            param($Filter)
            if ($Filter -match '03b07b79') {
                [pscustomobject]@{ Id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'UTCM' }
            } else {
                [pscustomobject]@{ Id = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'; AppRoles = @() }
            }
        }
        { Grant-UTCMWorkloadAccess -Workloads AgentAndCopilot -Confirm:$false } |
            Should -Throw "*Role 'CopilotPolicySettings.Read' not found*"
        Should -Invoke -ModuleName UTCM.Tools New-MgServicePrincipalAppRoleAssignment -Times 0 -Exactly
    }

    It 'Includes the required Teams role-management scope but no Directory.ReadWrite.All' {
        Grant-UTCMWorkloadAccess -Workloads Teams -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly -ParameterFilter {
            $Scopes.Count -eq 3 -and $Scopes -contains 'RoleManagement.ReadWrite.Directory' -and
            $Scopes -notcontains 'Directory.ReadWrite.All'
        }
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef -Times 1 -Exactly
    }

    It 'Obtains all setup scopes before initialization and suppresses duplicate child confirmations' {
        Mock -ModuleName UTCM.Tools Enable-UTCM {}
        Mock -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess {}
        Initialize-UTCM -Workloads Teams -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 1 -Exactly -ParameterFilter {
            $Scopes -contains 'RoleManagement.ReadWrite.Directory' -and $Scopes -notcontains 'Directory.ReadWrite.All'
        }
        Should -Invoke -ModuleName UTCM.Tools Enable-UTCM -Times 1 -Exactly -ParameterFilter { -not $Confirm }
        Should -Invoke -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess -Times 1 -Exactly -ParameterFilter { -not $Confirm }
    }

    It 'Forwards explicit Exchange device-code selection through initialization' {
        Mock -ModuleName UTCM.Tools Enable-UTCM {}
        Mock -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess {}
        Initialize-UTCM -Workloads Exchange -ExchangeUseDeviceCode -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess -Times 1 -Exactly -ParameterFilter {
            $ExchangeUseDeviceCode -and $Workloads.Count -eq 1 -and $Workloads[0] -eq 'Exchange' -and -not $Confirm
        }
    }

    It 'Forwards an explicitly false Exchange switch through initialization' {
        Set-UTCMAuthenticationPreference -ExchangeAuthentication DeviceCode
        Mock -ModuleName UTCM.Tools Enable-UTCM {}
        Mock -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess {
            param([switch]$ExchangeUseDeviceCode)
            if (-not $PSBoundParameters.ContainsKey('ExchangeUseDeviceCode') -or $ExchangeUseDeviceCode) {
                throw 'Expected an explicit false Exchange device-code switch.'
            }
        }
        Initialize-UTCM -Workloads Exchange -ExchangeUseDeviceCode:$false -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Grant-UTCMWorkloadAccess -Times 1 -Exactly
    }

    It 'Does not connect during an Exchange device-code WhatIf preview' {
        Mock -ModuleName UTCM.Tools Connect-UTCMExchangeDevice {}
        Initialize-UTCM -Workloads Exchange -ExchangeUseDeviceCode -WhatIf
        Grant-UTCMWorkloadAccess -Workloads Exchange -ExchangeUseDeviceCode -WhatIf
        Should -Invoke -ModuleName UTCM.Tools Connect-UTCMExchangeDevice -Times 0 -Exactly
    }

    It 'Uses the Exchange device-code path with selection <Selection>' -ForEach @(
        @{ Selection = 'explicit' }, @{ Selection = 'preference' }
    ) {
        Mock -ModuleName UTCM.Tools Get-Module { [pscustomobject]@{ Name = 'ExchangeOnlineManagement' } } -ParameterFilter {
            $ListAvailable -and $Name -eq 'ExchangeOnlineManagement'
        }
        Mock -ModuleName UTCM.Tools Import-Module {} -ParameterFilter { $Name -eq 'ExchangeOnlineManagement' }
        Mock -ModuleName UTCM.Tools Connect-UTCMExchangeDevice {}
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipal {
            param($Filter)
            if ($Filter -match '03b07b79') {
                [pscustomobject]@{ Id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'UTCM' }
            } else {
                [pscustomobject]@{
                    Id = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'Exchange'
                    AppRoles = @([pscustomobject]@{
                        Value = 'Exchange.ManageAsApp'; Id = 'cccccccc-bbbb-cccc-dddd-eeeeeeeeeeee'
                        AllowedMemberTypes = @('Application'); IsEnabled = $true
                    })
                }
            }
        }
        Mock -ModuleName UTCM.Tools Get-ServicePrincipal { [pscustomobject]@{ DisplayName = 'UTCM' } }
        Mock -ModuleName UTCM.Tools Get-ManagementRoleAssignment {}
        Mock -ModuleName UTCM.Tools New-ManagementRoleAssignment {}
        if ($Selection -eq 'preference') {
            Set-UTCMAuthenticationPreference -ExchangeAuthentication DeviceCode
            Grant-UTCMWorkloadAccess -Workloads Exchange -Confirm:$false
        } else {
            Grant-UTCMWorkloadAccess -Workloads Exchange -ExchangeUseDeviceCode -Confirm:$false
        }
        Should -Invoke -ModuleName UTCM.Tools Connect-UTCMExchangeDevice -Times 1 -Exactly
    }

    It 'Preserves automatic Exchange fallback for <Selection>' -ForEach @(
        @{ Selection = 'default' }, @{ Selection = 'explicit false override' }
    ) {
        Mock -ModuleName UTCM.Tools Get-Module { [pscustomobject]@{ Name = 'ExchangeOnlineManagement' } } -ParameterFilter {
            $ListAvailable -and $Name -eq 'ExchangeOnlineManagement'
        }
        Mock -ModuleName UTCM.Tools Import-Module {} -ParameterFilter { $Name -eq 'ExchangeOnlineManagement' }
        Mock -ModuleName UTCM.Tools Get-ConnectionInformation {}
        Mock -ModuleName UTCM.Tools Connect-ExchangeOnline { if (-not $Device) { throw 'Interactive failure' } }
        Mock -ModuleName UTCM.Tools Connect-UTCMExchangeDevice {}
        Mock -ModuleName UTCM.Tools Get-MgServicePrincipal {
            param($Filter)
            if ($Filter -match '03b07b79') {
                [pscustomobject]@{ Id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'UTCM' }
            } else {
                [pscustomobject]@{
                    Id = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'; DisplayName = 'Exchange'
                    AppRoles = @([pscustomobject]@{
                        Value = 'Exchange.ManageAsApp'; Id = 'cccccccc-bbbb-cccc-dddd-eeeeeeeeeeee'
                        AllowedMemberTypes = @('Application'); IsEnabled = $true
                    })
                }
            }
        }
        Mock -ModuleName UTCM.Tools Get-ServicePrincipal { [pscustomobject]@{ DisplayName = 'UTCM' } }
        Mock -ModuleName UTCM.Tools Get-ManagementRoleAssignment {}
        Mock -ModuleName UTCM.Tools New-ManagementRoleAssignment {}
        if ($Selection -eq 'explicit false override') {
            Set-UTCMAuthenticationPreference -ExchangeAuthentication DeviceCode
            Grant-UTCMWorkloadAccess -Workloads Exchange -ExchangeUseDeviceCode:$false -Confirm:$false
        } else {
            Grant-UTCMWorkloadAccess -Workloads Exchange -Confirm:$false
        }
        Should -Invoke -ModuleName UTCM.Tools Connect-ExchangeOnline -Times 1 -Exactly -ParameterFilter { -not $Device }
        Should -Invoke -ModuleName UTCM.Tools Connect-ExchangeOnline -Times 1 -Exactly -ParameterFilter { $Device }
        Should -Invoke -ModuleName UTCM.Tools Connect-UTCMExchangeDevice -Times 0 -Exactly
    }

    It 'Does not connect to Exchange for non-Exchange workloads with a device-code preference' {
        Set-UTCMAuthenticationPreference -ExchangeAuthentication DeviceCode
        Mock -ModuleName UTCM.Tools Connect-UTCMExchangeDevice { throw 'Unexpected Exchange sign-in' }
        Grant-UTCMWorkloadAccess -Workloads Entra -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Connect-UTCMExchangeDevice -Times 0 -Exactly
    }

    It 'Does not treat an arbitrary Request_BadRequest as a successful role assignment' {
        Mock -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef { throw 'Request_BadRequest: invalid role request' }
        { Grant-UTCMWorkloadAccess -Workloads Teams -Confirm:$false } | Should -Throw '*invalid role request*'
        Should -Invoke -ModuleName UTCM.Tools Get-MgDirectoryRoleMember -Times 2 -Exactly
    }

    It 'Does not trust even an already-exists message without verifying membership' {
        Mock -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef { throw 'added object references already exist' }
        { Grant-UTCMWorkloadAccess -Workloads Teams -Confirm:$false } | Should -Throw '*added object references already exist*'
    }

    It 'Accepts a concurrent assignment only after verifying the intended principal is a member' {
        $script:memberChecks = 0
        Mock -ModuleName UTCM.Tools Get-MgDirectoryRoleMember {
            $script:memberChecks++
            if ($script:memberChecks -gt 1) {
                [pscustomobject]@{ Id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' }
            }
        }
        Mock -ModuleName UTCM.Tools New-MgDirectoryRoleMemberByRef { throw 'Request_BadRequest: duplicate' }
        { Grant-UTCMWorkloadAccess -Workloads Teams -Confirm:$false } | Should -Not -Throw
        Should -Invoke -ModuleName UTCM.Tools Get-MgDirectoryRoleMember -Times 2 -Exactly
    }

    It 'Propagates directory-role lookup failures instead of activating another role' {
        Mock -ModuleName UTCM.Tools Get-MgDirectoryRole { throw 'Directory read denied' }
        { Grant-UTCMWorkloadAccess -Workloads Teams -Confirm:$false } | Should -Throw '*Directory read denied*'
        Should -Invoke -ModuleName UTCM.Tools New-MgDirectoryRole -Times 0 -Exactly
    }
}
