# Tests for Get-UTCMMonitoringResult
Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe "Get-UTCMMonitoringResult" {
    BeforeAll {
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}

        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            @{
                value = @(
                    @{
                        id = 'run-1'
                        monitorId = 'mon-1'
                        tenantId = 'tenant-1'
                        driftsCount = 3
                        runStatus = 'successful'
                        runInitiationDateTime = '2026-03-24T12:00:00Z'
                        runCompletionDateTime = '2026-03-24T12:05:00Z'
                    },
                    @{
                        id = 'run-2'
                        monitorId = 'mon-1'
                        tenantId = 'tenant-1'
                        driftsCount = 0
                        runStatus = 'successful'
                        runInitiationDateTime = '2026-03-24T06:00:00Z'
                        runCompletionDateTime = '2026-03-24T06:04:00Z'
                    }
                )
            }
        }
    }

    It "Returns monitoring results sorted by runInitiationDateTime descending" {
        $r = Get-UTCMMonitoringResult
        $r.Count | Should -Be 2
        $r[0].id | Should -Be 'run-1'
        $r[0].driftsCount | Should -Be 3
    }

    It "Limits results with -Top" {
        $r = Get-UTCMMonitoringResult -Top 1
        $r.Count | Should -Be 1
    }

    It "Returns JSON when -AsJson is used" {
        $json = Get-UTCMMonitoringResult -AsJson
        $json | Should -Match '"driftsCount".*3'
    }

    It "Filters by monitor ID via URI" {
        Get-UTCMMonitoringResult -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter {
            $Uri -match 'filter.*monitorId'
        }
    }

    It "Retrieves a single monitoring result by ID" {
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; tenantId = 't'; runStatus = 'successful' }
        }
        (Get-UTCMMonitoringResult -ResultId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -IncludeTenant).tenantId |
            Should -Be 't'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Uri -match '/configurationMonitoringResults/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee\?'
        }
    }

    It "Routes an individual monitoring result read to beta when requested" {
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; runStatus = 'successful' }
        }
        Get-UTCMMonitoringResult -ResultId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Uri -match '^/beta/admin/configurationManagement/configurationMonitoringResults/'
        }
    }

    It "Requests newest-first pages and stops after Top items" {
        $script:resultPage = 0
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            $script:resultPage++
            @{
                value = @(@{ id = "r$script:resultPage"; runInitiationDateTime = "2026-03-0$(4 - $script:resultPage)T00:00:00Z" })
                '@odata.nextLink' = '/v1.0/next'
            }
        }
        @(Get-UTCMMonitoringResult -Top 2).Count | Should -Be 2
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 2 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            [uri]::UnescapeDataString($Uri) -match '\$orderby=runInitiationDateTime desc' -and $Uri -match '\$top=2'
        }
    }
}
