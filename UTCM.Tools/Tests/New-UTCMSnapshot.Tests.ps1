# Updated tests for New-UTCMSnapshot
Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe "New-UTCMSnapshot" {
    BeforeAll {
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}
        Mock -ModuleName UTCM.Tools Start-Sleep {}

        # Create job (POST)
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter { $Method -eq 'POST' } {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' }
        }

        # Polling status (two running then succeeded)
        $script:pollCount = 0
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter { $Method -eq 'GET' -and $Uri -match 'snapshotJobs\/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' } {
            $script:pollCount++
            if ($script:pollCount -lt 3) { return @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'running' } }
            else                         { return @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'succeeded'; resourceLocation = 'https://graph.microsoft.com/v1.0/test' } }
        }
    }

    It "Returns snapshot job object after completion" {
        $result = New-UTCMSnapshot -PollingIntervalSeconds 5
        $result.id | Should -Be 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
        $result.status | Should -Be 'succeeded'
    }

    It "Returns the submitted job without polling when NoWait is selected" {
        $result = New-UTCMSnapshot -NoWait
        $result.id | Should -Be 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly -ParameterFilter { $Method -eq 'GET' }
    }

    It "Does not connect or submit a snapshot under WhatIf" {
        New-UTCMSnapshot -WhatIf
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly
    }

    It "Uses beta for both submission and polling when explicitly requested" {
        $script:pollCount = 0
        New-UTCMSnapshot -ApiVersion beta -PollingIntervalSeconds 5 | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -match '^/beta/'
        }
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 3 -Exactly -ParameterFilter {
            $Method -eq 'GET' -and $Uri -match '^/beta/'
        }
    }

    It "Materializes preset resources as plain strings for Graph request serialization" {
        $script:capturedSnapshotBody = $null
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -ParameterFilter { $Method -eq 'POST' } {
            $script:capturedSnapshotBody = $Body
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' }
        }

        New-UTCMSnapshot -Preset FullWithBeta -ApiVersion beta -NoWait | Out-Null

        $script:capturedSnapshotBody.resources.GetType() | Should -Be ([string[]])
        $script:capturedSnapshotBody.resources.Count | Should -Be 266
    }

    It "Reports the job ID and last status when waiting times out" {
        Mock -ModuleName UTCM.Tools Get-UTCMSnapshot {
            [System.Threading.Thread]::Sleep(1100)
            [pscustomobject]@{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'running' }
        }
        { New-UTCMSnapshot -TimeoutSeconds 1 } |
            Should -Throw "*aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee*last status: 'running'*not deleted*"
    }

    It "Times out while exporting a running job without creating files" {
        Mock -ModuleName UTCM.Tools Get-UTCMSnapshot {
            [System.Threading.Thread]::Sleep(1100)
            [pscustomobject]@{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'running' }
        }
        $job = [pscustomobject]@{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'running' }
        { Export-UTCMSnapshot -Snapshot $job -Path $TestDrive -TimeoutSeconds 1 } |
            Should -Throw "*aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee*last status: 'running'*not deleted*"
        @(Get-ChildItem -LiteralPath $TestDrive).Count | Should -Be 0
    }
}