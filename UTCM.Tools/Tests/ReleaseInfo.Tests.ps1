Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Release information' {
    It 'Returns the installed version and current release notes without Graph' {
        Mock -ModuleName UTCM.Tools Ensure-GraphConnection { throw 'Unexpected Graph connection' }
        $info = Get-UTCMReleaseInfo
        $info.Version | Should -Be (Get-Module UTCM.Tools).Version
        $info.ReleaseNotes | Should -Match 'HTML reports'
        $info.DocumentationUri | Should -Be 'https://github.com/therealtadda/M365UTCMPowershell#breaking-changes-and-migration'
        Should -Invoke -ModuleName UTCM.Tools Ensure-GraphConnection -Times 0 -Exactly
    }

    Context 'Interactive notice' {
        BeforeEach {
            $script:oldNotice = Get-Variable UTCMReleaseNoticeVersion -Scope Global -ErrorAction SilentlyContinue
            $script:oldSuppression = $env:UTCM_HIDE_RELEASE_NOTICE
            Remove-Variable UTCMReleaseNoticeVersion -Scope Global -ErrorAction SilentlyContinue
            Remove-Item Env:\UTCM_HIDE_RELEASE_NOTICE -ErrorAction SilentlyContinue
        }
        AfterEach {
            Remove-Variable UTCMReleaseNoticeVersion -Scope Global -ErrorAction SilentlyContinue
            if ($script:oldNotice) { Set-Variable UTCMReleaseNoticeVersion -Scope Global -Value $script:oldNotice.Value }
            if ($null -eq $script:oldSuppression) { Remove-Item Env:\UTCM_HIDE_RELEASE_NOTICE -ErrorAction SilentlyContinue }
            else { $env:UTCM_HIDE_RELEASE_NOTICE = $script:oldSuppression }
        }

        It 'Shows once per session on explicit interactive imports without success output' {
            InModuleScope UTCM.Tools {
                $invocation = [pscustomobject]@{ ScriptName = ''; Statement = 'Import-Module UTCM.Tools -Force' }
                $first = @(Show-UTCMReleaseNotice -Invocation $invocation -Interactive $true 6>&1)
                $second = @(Show-UTCMReleaseNotice -Invocation $invocation -Interactive $true 6>&1)
                $first.Count | Should -Be 1
                $first[0] | Should -BeOfType ([System.Management.Automation.InformationRecord])
                $first[0].MessageData | Should -Match 'Get-UTCMReleaseInfo'
                $second.Count | Should -Be 0
            }
        }

        It 'Suppresses the notice for noninteractive, scripted, automatic, and opted-out imports' {
            InModuleScope UTCM.Tools {
                $explicit = [pscustomobject]@{ ScriptName = ''; Statement = 'Import-Module UTCM.Tools' }
                $scripted = [pscustomobject]@{ ScriptName = 'script.ps1'; Statement = 'Import-Module UTCM.Tools' }
                $automatic = [pscustomobject]@{ ScriptName = ''; Statement = '' }
                @(Show-UTCMReleaseNotice -Invocation $explicit -Interactive $false 6>&1).Count | Should -Be 0
                @(Show-UTCMReleaseNotice -Invocation $scripted -Interactive $true 6>&1).Count | Should -Be 0
                @(Show-UTCMReleaseNotice -Invocation $automatic -Interactive $true 6>&1).Count | Should -Be 0
                $env:UTCM_HIDE_RELEASE_NOTICE = '1'
                @(Show-UTCMReleaseNotice -Invocation $explicit -Interactive $true 6>&1).Count | Should -Be 0
                Get-Variable UTCMReleaseNoticeVersion -Scope Global -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            }
        }

        It 'Retains the notice state across a forced module reload' {
            $global:UTCMReleaseNoticeVersion = (Get-Module UTCM.Tools).Version.ToString()
            $output = @(Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force 6>&1)
            $output.Count | Should -Be 0
            InModuleScope UTCM.Tools {
                $invocation = [pscustomobject]@{ ScriptName = ''; Statement = 'Import-Module UTCM.Tools -Force' }
                @(Show-UTCMReleaseNotice -Invocation $invocation -Interactive $true 6>&1).Count | Should -Be 0
            }
        }
    }
}
