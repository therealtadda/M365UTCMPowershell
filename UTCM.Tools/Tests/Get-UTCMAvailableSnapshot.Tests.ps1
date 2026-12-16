# Updated tests for Get-UTCMAvailableSnapshot
Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe "Get-UTCMAvailableSnapshot" {
    BeforeAll {
        # Ensure we don't hit the network or real auth
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}

        # Return a single page (no @odata.nextLink) with two snapshots
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            @{
                value = @(
                    @{ id='2'; displayName='Snap2'; createdDateTime='2026-02-08T10:00:00Z'; status='succeeded' },
                    @{ id='1'; displayName='Snap1'; createdDateTime='2026-02-07T10:00:00Z'; status='succeeded' }
                )
            }
        }
    }

    It "Returns snapshots sorted by createdDateTime desc" {
        $r = Get-UTCMAvailableSnapshot
        $r.Count              | Should -Be 2
        $r[0].id              | Should -Be '2'
        $r[1].id              | Should -Be '1'
    }

    It "Can return JSON when -AsJson is used" {
        $json = Get-UTCMAvailableSnapshot -AsJson
        $json | Should -Match '"id":\s*"2"'
    }

    It "Uses beta for job listing and detailed retrieval without changing the Graph context" {
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter { $Uri -like '*/configurationSnapshotJobs/*' } {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'succeeded' }
        }
        Get-UTCMAvailableSnapshot -ApiVersion beta | Out-Null
        $job = Get-UTCMSnapshot -SnapshotId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -IncludeDetails -ApiVersion beta
        $job.status | Should -Be 'succeeded'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'GET' -and $Uri -match '^/beta/admin/configurationManagement/configurationSnapshotJobs(?:\?|$)'
        }
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'GET' -and $Uri -like '/beta/admin/configurationManagement/configurationSnapshotJobs/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee?*'
        }
    }

    It "Continues paging until Top downloadable snapshots are found" {
        $script:snapshotPage = 0
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            $script:snapshotPage++
            if ($script:snapshotPage -eq 1) {
                @{ value = @(@{ id = 'new'; createdDateTime = '2026-02-08T10:00:00Z'; resourceLocation = '' }); '@odata.nextLink' = '/v1.0/next' }
            } else {
                @{ value = @(@{ id = 'downloadable'; createdDateTime = '2026-02-07T10:00:00Z'; resourceLocation = '/v1.0/file' }); '@odata.nextLink' = '/v1.0/extra' }
            }
        }
        $result = @(Get-UTCMAvailableSnapshot -Top 1 -DownloadableOnly -Select id)
        $result.Count | Should -Be 1
        $result[0].id | Should -Be 'downloadable'
        $result[0].PSObject.Properties.Name | Should -Be @('id')
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 2 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            [uri]::UnescapeDataString($Uri) -match '\$orderby=createdDateTime desc' -and
            [uri]::UnescapeDataString($Uri) -match 'resourceLocation'
        }
    }
}
