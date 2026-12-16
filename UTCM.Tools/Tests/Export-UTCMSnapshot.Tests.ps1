# Tests for Export-UTCMSnapshot (contract + behaviour). Output goes to $TestDrive only.
Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe "Export-UTCMSnapshot" {
    BeforeAll {
        Mock -ModuleName UTCM.Tools Write-Log {}
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}
        Mock -ModuleName UTCM.Tools Get-MgContext { $null }

        # Mock the Graph download (Invoke-MgGraphRequest writes to file)
        Mock -ModuleName UTCM.Tools Invoke-MgGraphRequest {
            param($Method, $Uri, $OutputFilePath)
            $payload = @{
                configurationItems = @(
                    @{ id='1'; displayName='TestItem'; type='microsoft.exchange.caPolicy'; data=@{x='y'} }
                )
            }
            $payload | ConvertTo-Json -Depth 10 | Out-File -LiteralPath $OutputFilePath -Encoding UTF8
        }

        $script:snap = [pscustomobject]@{
            id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            displayName = 'Test Snapshot'
            createdDateTime = '2026-02-08T10:00:00Z'
            status = 'succeeded'
            resourceLocation = 'https://graph.microsoft.com/v1.0/admin/configurationManagement/test'
        }
    }

    It "Writes JSON file to specified path" {
        $paths = Export-UTCMSnapshot -Snapshot $script:snap -Path $TestDrive -Format JSON -Overwrite
        $paths | Should -Not -BeNullOrEmpty
        $jsonFile = $paths | Where-Object { $_ -like '*.json' }
        $jsonFile | Should -Not -BeNullOrEmpty
        Test-Path $jsonFile | Should -BeTrue
        (Get-Content $jsonFile -Raw) | Should -Match '"id"'
    }

    It "Writes all three formats with documented names and returns their paths" {
        $paths = @(Export-UTCMSnapshot -Snapshot $script:snap -Path $TestDrive -Overwrite)
        $names = $paths | ForEach-Object { Split-Path $_ -Leaf }
        $names | Should -Contain "Snapshot-$($script:snap.id).json"
        $names | Should -Contain "Snapshot-$($script:snap.id).csv"
        $names | Should -Contain "Snapshot-$($script:snap.id).html"
    }

    It "Polls and refreshes the job on beta while preserving the issued artifact URL" {
        Mock -ModuleName UTCM.Tools Start-Sleep {}
        $script:jobReads = 0
        Mock -ModuleName UTCM.Tools Get-UTCMSnapshot {
            $script:jobReads++
            switch ($script:jobReads) {
                1 { @{ id = $script:snap.id; status = 'running' } }
                2 { @{ id = $script:snap.id; status = 'succeeded'; resourceLocation = $script:snap.resourceLocation } }
                3 {
                    @{
                        id = $script:snap.id; status = 'succeeded'; resourceLocation = $script:snap.resourceLocation
                        tenantId = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'; resources = @('microsoft.exchange.caPolicy')
                    }
                }
            }
        }
        $outPaths = @(Export-UTCMSnapshot -Snapshot $script:snap.id -Path $TestDrive -Format JSON -IncludeMetadata -Overwrite -ApiVersion beta)
        $outPaths | Should -Not -BeNullOrEmpty
        Should -Invoke -ModuleName UTCM.Tools Get-UTCMSnapshot -Times 3 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Get-UTCMSnapshot -Times 3 -Exactly -ParameterFilter { $ApiVersion -eq 'beta' -and $IncludeDetails }
        Should -Invoke -ModuleName UTCM.Tools Invoke-MgGraphRequest -Times 1 -Exactly -ParameterFilter {
            $Uri -eq 'https://graph.microsoft.com/v1.0/admin/configurationManagement/test'
        }
    }

    It "Writes the CSV with the documented columns" {
        $paths = @(Export-UTCMSnapshot -Snapshot $script:snap -Path $TestDrive -Format CSV -Overwrite)
        $csv = (Get-Content -LiteralPath $paths[0] -Raw) -replace "`r`n", "`n"
        $expected = @(
            '"Id","DisplayName","Type","Workload","Data"'
            '"1","TestItem","microsoft.exchange.caPolicy","exchange","{""x"":""y""}"'
            ''
        ) -join "`n"
        $csv | Should -Be $expected
    }

    It "Keeps the legacy table id in the HTML export" {
        $paths = @(Export-UTCMSnapshot -Snapshot $script:snap -Path $TestDrive -Format HTML -Overwrite)
        (Get-Content -LiteralPath $paths[0] -Raw) | Should -Match 'id="snapTable"'
    }

    It "Writes an explicit empty state when the snapshot has no items" {
        Mock -ModuleName UTCM.Tools Invoke-MgGraphRequest {
            '{"configurationItems":[]}' | Out-File -LiteralPath $OutputFilePath -Encoding UTF8
        }
        $partial = [pscustomobject]@{ id = 'cccccccc-bbbb-cccc-dddd-eeeeeeeeeeee'; displayName = 'Partial'; status = 'partiallySuccessful'; resourceLocation = 'https://graph.microsoft.com/v1.0/x'; resources = @('microsoft.entra.securitydefaults'); errorDetails = @('Synthetic extraction failure') }
        $paths = @(Export-UTCMSnapshot -Snapshot $partial -Path $TestDrive -Format HTML -Overwrite)
        $html = Get-Content -LiteralPath $paths[0] -Raw
        $html | Should -Match 'This snapshot contains no items'
        $html | Should -Match 'partiallySuccessful'
    }

    It "Writes an opt-in bundle with tenant, original scope, status, and normalized items" {
        Mock -ModuleName UTCM.Tools Invoke-MgGraphRequest {
            '{"resources":[{"resourceType":"microsoft.agent.sharing","resourceVersion":1,"displayName":"Sharing","properties":{"valueObject":{"enabled":true}}}]}' |
                Set-Content -LiteralPath $OutputFilePath -Encoding utf8
        }
        $job = [pscustomobject]@{
            id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
            displayName = 'Test'; tenantId = 'tenant-1'; status = 'succeeded'
            resources = @('microsoft.agent.sharing', 'microsoft.agent.useraccess')
            errorDetails = @(); resourceLocation = 'https://graph.microsoft.com/v1.0/x'
        }
        $paths = @(Export-UTCMSnapshot -Snapshot $job -Path $TestDrive -Format JSON -IncludeMetadata -Overwrite)
        $bundlePath = $paths | Where-Object { $_ -like '*.bundle.json' }
        $bundle = Get-Content -LiteralPath $bundlePath -Raw | ConvertFrom-Json
        $bundle.schemaVersion | Should -Be 1
        $bundle.snapshot.tenantId | Should -Be 'tenant-1'
        $bundle.snapshot.resources | Should -Contain 'microsoft.agent.useraccess'
        $bundle.snapshot.configurationItems[0].resourceVersion | Should -Be 1
        $bundle.snapshot.configurationItems[0].data.valueObject.enabled | Should -BeTrue
    }

    It "Fetches missing metadata before producing a bundle" {
        $full = [pscustomobject]@{
            id = $script:snap.id; status = 'succeeded'; tenantId = 'tenant-1'
            resources = @('microsoft.exchange.caPolicy'); errorDetails = @()
            resourceLocation = 'https://graph.microsoft.com/v1.0/x'
        }
        Mock -ModuleName UTCM.Tools Get-UTCMSnapshot { $full }
        $paths = @(Export-UTCMSnapshot -Snapshot $script:snap -Path $TestDrive -Format JSON -IncludeMetadata -Overwrite)
        @($paths | Where-Object { $_ -like '*.bundle.json' }).Count | Should -Be 1
        Should -Invoke -ModuleName UTCM.Tools Get-UTCMSnapshot -Times 1 -Exactly -ParameterFilter { $IncludeDetails }
    }

    It "Refuses a bundle when original requested resources are unavailable" {
        Mock -ModuleName UTCM.Tools Get-UTCMSnapshot {
            [pscustomobject]@{
                id = $script:snap.id; status = 'succeeded'; tenantId = 'tenant-1'
                resourceLocation = 'https://graph.microsoft.com/v1.0/x'
            }
        }
        { Export-UTCMSnapshot -Snapshot $script:snap -Path $TestDrive -IncludeMetadata } |
            Should -Throw '*original requested resources*'
        Should -Invoke -ModuleName UTCM.Tools Invoke-MgGraphRequest -Times 0 -Exactly
    }
}
