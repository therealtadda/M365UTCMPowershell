function Show-UTCMReleaseNotice {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] $Invocation,
        [bool] $Interactive = (
            [Environment]::UserInteractive -and
            -not [Console]::IsInputRedirected -and
            [Environment]::GetCommandLineArgs() -notcontains '-NonInteractive' -and
            (
                [Environment]::GetCommandLineArgs() -contains '-NoExit' -or
                @([Environment]::GetCommandLineArgs() | Where-Object {
                    $_ -match '^-(?:c|command|e|enc|encodedcommand|f|file)$'
                }).Count -eq 0
            )
        )
    )

    if (-not $Interactive -or $Invocation.ScriptName -or
        $Invocation.Statement -notmatch '^\s*(?:(?:Microsoft\.PowerShell\.Core\\)?Import-Module|ipmo)\b' -or
        $env:UTCM_HIDE_RELEASE_NOTICE -eq '1') { return }

    $info = Get-UTCMReleaseInfo
    $shown = Get-Variable -Name UTCMReleaseNoticeVersion -Scope Global -ErrorAction SilentlyContinue
    if ($shown -and $shown.Value -eq $info.Version.ToString()) { return }

    Write-Information ("UTCM.Tools {0}: run Get-UTCMReleaseInfo for what's new and migration guidance." -f $info.Version) -InformationAction Continue
    Set-Variable -Name UTCMReleaseNoticeVersion -Scope Global -Value $info.Version.ToString()
}
