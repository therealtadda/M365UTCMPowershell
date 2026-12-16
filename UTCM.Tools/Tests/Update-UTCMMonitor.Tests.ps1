# Tests for Update-UTCMMonitor and Remove-UTCMMonitor
Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe "UTCM monitor lifecycle" {
    BeforeAll {
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; displayName = 'Updated'; status = 'active' }
        }
        Mock -ModuleName UTCM.Tools Get-UTCMMonitor {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; displayName = 'Updated'; status = 'active' }
        }
    }

    It "Updates a monitor by PATCH" {
        $r = Update-UTCMMonitor -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -DisplayName 'Updated'
        $r.id | Should -Be 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter {
            $Method -eq 'PATCH' -and $Uri -match '/configurationMonitors/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
        }
    }

    It "Requires at least one update property" {
        { Update-UTCMMonitor -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' } | Should -Throw '*at least one property*'
    }

    It "Refuses to update an applyOnce preview monitor" {
        Mock -ModuleName UTCM.Tools Get-UTCMMonitor { @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; mode = 'applyOnce' } }
        { Update-UTCMMonitor -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -Status active -ApiVersion beta } |
            Should -Throw '*applyOnce*outside this module*'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly -ParameterFilter { $Method -eq 'PATCH' }
    }

    It "Keeps preview monitor validation, update and readback on beta" {
        Mock -ModuleName UTCM.Tools Get-UTCMMonitor {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; mode = 'monitorOnly' }
        }
        Update-UTCMMonitor -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -Status active -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Get-UTCMMonitor -Times 2 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Get-UTCMMonitor -Times 2 -Exactly -ParameterFilter { $ApiVersion -eq 'beta' }
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'PATCH' -and $Uri -eq '/beta/admin/configurationManagement/configurationMonitors/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -and
                $Body.status -eq 'active' -and -not $Body.ContainsKey('mode')
        }
    }

    It "Rejects a preview baseline on the GA endpoint" {
        $baseline = @{ resources = @(@{ displayName = 'Agent'; resourceType = 'microsoft.agent.sharing'; properties = @{ value = 1 } }) }
        { Update-UTCMMonitor -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -Baseline $baseline } |
            Should -Throw '*-ApiVersion beta*'
    }

    It "Deletes a monitor by DELETE" {
        Remove-UTCMMonitor -MonitorId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter {
            $Method -eq 'DELETE' -and $Uri -match '/configurationMonitors/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
        }
    }
}
