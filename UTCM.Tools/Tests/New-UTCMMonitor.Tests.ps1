# Tests for New-UTCMMonitor
Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe "New-UTCMMonitor" {
    BeforeAll {
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}

        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter { $Method -eq 'POST' } {
            @{
                id = 'monitor-aaa-bbb'
                displayName = 'Exchange Monitor'
                status = 'active'
                monitorRunFrequencyInHours = 6
                mode = 'monitorOnly'
                createdDateTime = '2026-03-24T09:00:44Z'
            }
        }
    }

    It "Creates a monitor and returns the result" {
        $resources = @(
            @{
                displayName  = 'TestSharedMailbox Resource'
                resourceType = 'microsoft.exchange.sharedmailbox'
                properties   = @{
                    DisplayName = 'TestSharedMailbox'
                    Ensure      = 'Present'
                }
            }
        )

        $result = New-UTCMMonitor -DisplayName 'Exchange Monitor' -BaselineResources $resources
        $result.id | Should -Be 'monitor-aaa-bbb'
        $result.status | Should -Be 'active'
    }

    It "Passes the correct body to the POST request" {
        $resources = @(
            @{
                displayName  = 'Accepted Domain'
                resourceType = 'microsoft.exchange.accepteddomain'
                properties   = @{
                    Identity   = 'contoso.onmicrosoft.com'
                    DomainType = 'InternalRelay'
                    Ensure     = 'Present'
                }
            }
        )

        New-UTCMMonitor -DisplayName 'Domain Monitor' -Description 'Test' -BaselineResources $resources

        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter {
            $Method -eq 'POST' -and $Uri -match 'configurationMonitors' -and
            $Body.displayName -eq 'Domain Monitor' -and
            $Body.baseline.resources.Count -eq 1
        }
    }

    It "Rejects resources missing required keys" {
        $bad = @( @{ displayName = 'Bad'; resourceType = 'foo' } )  # missing properties
        { New-UTCMMonitor -DisplayName 'Bad Monitor' -BaselineResources $bad } | Should -Throw
    }

    It "Preserves explicit beta resourceVersion in the monitor request" {
        $resources = @(@{
            displayName = 'Agent sharing'; resourceType = 'microsoft.agent.sharing'; resourceVersion = 1
            properties = @{ valueObject = @{ organizationWideSharingAssignment = @{ userAssignmentCategory = 'everyone' } } }
        })
        New-UTCMMonitor -DisplayName 'Agent Monitor' -BaselineResources $resources -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -match '^/beta/' -and
            $Body.baseline.resources.Count -eq 1 -and $Body.baseline.resources[0].resourceVersion -eq 1
        }
    }

    It "Refuses to silently drop a preview resourceVersion on v1.0" {
        $resources = @(@{ displayName = 'Agent'; resourceType = 'microsoft.agent.sharing'; resourceVersion = 1; properties = @{ value = 1 } })
        { New-UTCMMonitor -DisplayName 'Agent' -BaselineResources $resources } | Should -Throw '*-ApiVersion beta*'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly -ParameterFilter { $Method -eq 'POST' }
    }

    It "Uses documented version 1 for known preview resource types" {
        $resources = @(@{ displayName = 'Agent'; resourceType = 'microsoft.agent.sharing'; properties = @{ value = 1 } })
        New-UTCMMonitor -DisplayName 'Agent' -BaselineResources $resources -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Body.baseline.resources[0].resourceVersion -eq 1
        }
    }

    It "Creates a monitor pinned to an explicit beta template version" {
        New-UTCMMonitor -DisplayName 'Template monitor' -TemplateId 'template-1' -TemplateVersion latest -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -match '^/beta/' -and $Body.mode -eq 'monitorOnly' -and
            $Body.template.templateId -eq 'template-1' -and $Body.template.version -eq 'latest' -and -not $Body.ContainsKey('baseline')
        }
    }

    It "Rejects template-linked monitors without explicit beta opt-in" {
        { New-UTCMMonitor -DisplayName 'Template monitor' -TemplateId 'template-1' -TemplateVersion 1 } |
            Should -Throw '*-ApiVersion beta*'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly -ParameterFilter { $Method -eq 'POST' }
    }

    Context "Snapshot baseline completeness" {
        BeforeEach {
            $script:monitorSnapshot = [pscustomobject]@{
                id = '00000000-0000-0000-0000-000000000000'
                status = 'succeeded'
                errorDetails = @()
                configurationItems = @(
                    [pscustomobject]@{
                        id = 'one'
                        displayName = 'One'
                        type = 'microsoft.entra.securitydefaults'
                        data = @{ Enabled = $true }
                    }
                )
            }
            Mock -ModuleName UTCM.Tools Get-UTCMSnapshot { $script:monitorSnapshot }
        }

        It "Rejects a partially successful snapshot before posting a monitor" {
            $script:monitorSnapshot.status = 'partiallySuccessful'
            $script:monitorSnapshot.errorDetails = @('Extraction denied')
            { New-UTCMMonitor -DisplayName 'Unsafe' -SnapshotId $script:monitorSnapshot.id } |
                Should -Throw '*partiallySuccessful*monitor baselines require a succeeded snapshot*Extraction denied*'
            Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly -ParameterFilter { $Method -eq 'POST' }
        }

        It "Rejects an incomplete snapshot object passed to the converter" {
            $script:monitorSnapshot.status = 'partiallySuccessful'
            { $script:monitorSnapshot | ConvertTo-UTCMMonitorResource } | Should -Throw '*partiallySuccessful*'
        }

        It "Rejects a partial snapshot represented as a dictionary" {
            $snapshot = @{
                id = $script:monitorSnapshot.id
                status = 'partiallySuccessful'
                configurationItems = $script:monitorSnapshot.configurationItems
            }
            { ConvertTo-UTCMMonitorResource -InputObject $snapshot } | Should -Throw '*partiallySuccessful*'
        }

        It "Requires a known successful status when fetching by ID" {
            $script:monitorSnapshot.PSObject.Properties.Remove('status')
            { ConvertTo-UTCMMonitorResource -SnapshotId $script:monitorSnapshot.id } |
                Should -Throw '*monitor baselines require a succeeded snapshot*'
        }

        It "Converts successful snapshots and individual items" {
            @(ConvertTo-UTCMMonitorResource -SnapshotId $script:monitorSnapshot.id).Count | Should -Be 1
            @($script:monitorSnapshot.configurationItems | ConvertTo-UTCMMonitorResource).Count | Should -Be 1
        }

        It "Uses the same preview API version for snapshot-derived monitors" {
            $script:monitorSnapshot.configurationItems[0].type = 'microsoft.agent.sharing'
            New-UTCMMonitor -DisplayName 'Agent' -SnapshotId $script:monitorSnapshot.id -ApiVersion beta | Out-Null
            Should -Invoke -ModuleName UTCM.Tools Get-UTCMSnapshot -Times 1 -Exactly -ParameterFilter { $ApiVersion -eq 'beta' }
            Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
                $Method -eq 'POST' -and $Uri -match '^/beta/' -and $Body.baseline.resources[0].resourceVersion -eq 1
            }
        }

        It "Warns when an aggregate snapshot has no status" {
            $script:monitorSnapshot.PSObject.Properties.Remove('status')
            $warnings = @()
            $resources = @($script:monitorSnapshot | ConvertTo-UTCMMonitorResource -WarningVariable warnings -WarningAction SilentlyContinue)
            $resources.Count | Should -Be 1
            ($warnings -join ' ') | Should -Match 'completeness cannot be verified'
        }
    }
}
