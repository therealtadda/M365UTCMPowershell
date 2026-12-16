Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Preview configuration templates' {
    BeforeAll {
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection {}
        Mock -ModuleName UTCM.Tools Write-Log {}
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            if ($Method -eq 'GET') { return @{ value = @() } }
            return @{ id = 'template-1'; version = '2'; displayName = 'Template'; status = 'active' }
        }
    }

    BeforeEach {
        $script:templateResources = @(@{
            displayName = 'Agent sharing'
            resourceType = 'microsoft.agent.sharing'
            properties = @{ value = $true }
        })
    }

    It 'Requires explicit beta routing for preview commands' {
        { Get-UTCMTemplate -ApiVersion v1.0 } | Should -Throw
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
    }

    It 'Follows template collection pages and preserves the returned objects' {
        Mock -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry {
            if ($Uri -match 'skiptoken') {
                @{ value = @(@{ id = 'two'; displayName = 'Second' }) }
            } else {
                @{ value = @(@{ id = 'one'; displayName = 'First' }); '@odata.nextLink' = '/beta/admin/configurationManagement/configurationTemplates?skiptoken=next' }
            }
        }
        $templates = @(Get-UTCMTemplate -ApiVersion beta)
        $templates.Count | Should -Be 2
        $templates[1].id | Should -Be 'two'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 2 -Exactly
    }

    It 'Expands a template and its version baselines on request' {
        Get-UTCMTemplate -TemplateId 'template-1' -IncludeBaseline -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Uri -eq '/beta/admin/configurationManagement/configurationTemplates/template-1?$expand=versions($expand=baseline)'
        }
    }

    It 'Retrieves a version with its baseline and monitor references' {
        Get-UTCMTemplateVersion -TemplateId 'template-1' -Version 1 -IncludeBaseline -IncludeMonitorReferences -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $decoded = [uri]::UnescapeDataString($Uri)
            $decoded -like '*/configurationTemplates/template-1/versions/1?*' -and
            $decoded -like '*baseline*' -and $decoded -like '*referencedInternalMonitors*' -and
            $decoded -like '*referencedExternalMonitors($expand=monitors($select=id))*'
        }
    }

    It 'Creates exactly one initial version with the documented resource version' {
        New-UTCMTemplate -DisplayName 'Agent template' -BaselineResources $script:templateResources -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -eq '/beta/admin/configurationManagement/configurationTemplates' -and
            $Body.versions.Count -eq 1 -and $Body.versions[0].baseline.resources.Count -eq 1 -and
            $Body.versions[0].baseline.resources[0].resourceVersion -eq 1
        }
    }

    It 'Creates a version without deleting versions or updating monitors' {
        New-UTCMTemplateVersion -TemplateId 'template-1' -BaselineDisplayName 'Second baseline' `
            -BaselineResources $script:templateResources -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -eq '/beta/admin/configurationManagement/configurationTemplates/template-1/versions' -and
            $Body.baseline.displayName -eq 'Second baseline'
        }
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly -ParameterFilter {
            $Method -in @('PATCH','DELETE')
        }
    }

    It 'Rejects partial snapshots before creating either a template or a version' {
        Mock -ModuleName UTCM.Tools Get-UTCMSnapshot {
            @{ id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'partiallySuccessful'; configurationItems = @() }
        }
        { New-UTCMTemplate -DisplayName 'Unsafe' -SnapshotId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -ApiVersion beta } |
            Should -Throw '*partiallySuccessful*'
        { New-UTCMTemplateVersion -TemplateId 'template-1' -BaselineDisplayName 'Unsafe' `
            -SnapshotId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -ApiVersion beta } | Should -Throw '*partiallySuccessful*'
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly -ParameterFilter { $Method -eq 'POST' }
    }

    It 'Builds both a template and a template version from snapshot items read on beta' {
        Mock -ModuleName UTCM.Tools Get-UTCMSnapshot {
            @{
                id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; status = 'succeeded'
                configurationItems = @(@{ id = 'one'; displayName = 'Agent'; type = 'microsoft.agent.sharing'; data = @{ enabled = $true } })
            }
        }
        New-UTCMTemplate -DisplayName 'Agent' -SnapshotId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -ApiVersion beta | Out-Null
        New-UTCMTemplateVersion -TemplateId 'template-1' -BaselineDisplayName 'Agent' `
            -SnapshotId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -ApiVersion beta | Out-Null
        Should -Invoke -ModuleName UTCM.Tools Get-UTCMSnapshot -Times 2 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Get-UTCMSnapshot -Times 2 -Exactly -ParameterFilter { $ApiVersion -eq 'beta' -and $IncludeItems }
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -eq '/beta/admin/configurationManagement/configurationTemplates' -and
                $Body.versions[0].baseline.resources[0].resourceVersion -eq 1
        }
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -eq '/beta/admin/configurationManagement/configurationTemplates/template-1/versions' -and
                $Body.baseline.resources[0].resourceVersion -eq 1
        }
    }

    It 'Does not connect or write when preview changes are declined with WhatIf' {
        New-UTCMTemplate -DisplayName 'Preview' -BaselineResources $script:templateResources -ApiVersion beta -WhatIf
        New-UTCMTemplateVersion -TemplateId 'template-1' -BaselineDisplayName 'Preview' `
            -BaselineResources $script:templateResources -ApiVersion beta -WhatIf
        Update-UTCMTemplate -TemplateId 'template-1' -DisplayName 'Preview' -ApiVersion beta -WhatIf
        Remove-UTCMTemplateVersion -TemplateId 'template-1' -Version 1 -ApiVersion beta -WhatIf
        Remove-UTCMTemplate -TemplateId 'template-1' -ApiVersion beta -WhatIf
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 0 -Exactly
    }

    It 'Deletes only the requested numbered version' {
        Remove-UTCMTemplateVersion -TemplateId 'template-1' -Version 2 -ApiVersion beta -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'DELETE' -and $Uri -eq '/beta/admin/configurationManagement/configurationTemplates/template-1/versions/2'
        }
        { Remove-UTCMTemplateVersion -TemplateId 'template-1' -Version latest -ApiVersion beta -Confirm:$false } | Should -Throw
    }

    It 'Uses beta for explicit template rename and deletion' {
        Update-UTCMTemplate -TemplateId 'template-1' -DisplayName 'Revised' -ApiVersion beta
        Remove-UTCMTemplate -TemplateId 'template-1' -ApiVersion beta -Confirm:$false
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'PATCH' -and $Uri -eq '/beta/admin/configurationManagement/configurationTemplates/template-1' -and
                $Body.displayName -eq 'Revised'
        }
        Should -Invoke -ModuleName UTCM.Tools Invoke-GraphRequestWithRetry -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'DELETE' -and $Uri -eq '/beta/admin/configurationManagement/configurationTemplates/template-1'
        }
    }
}
