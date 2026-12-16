function Get-UTCMReleaseInfo {
    <#
    .SYNOPSIS
        Shows the installed UTCM.Tools version and its release notes.
    .DESCRIPTION
        Reads the installed module's manifest locally. No connection is required.
        The release notes describe new capabilities and link to migration guidance.
    .EXAMPLE
        Get-UTCMReleaseInfo
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $module = $MyInvocation.MyCommand.Module
    $notes = [string]$module.PrivateData.PSData.ReleaseNotes
    $version = $module.Version.ToString()
    $pattern = '(?ms)^\s*' + [regex]::Escape($version) + '\s*\r?\n(.*?)(?=^\d+\.\d+\.\d+\s*$|\z)'
    $match = [regex]::Match($notes, $pattern)
    if (-not $match.Success) {
        throw "Release notes for installed UTCM.Tools version $version are missing from the module manifest."
    }

    [pscustomobject]@{
        Version = $module.Version
        ReleaseNotes = $match.Groups[1].Value.Trim()
        DocumentationUri = 'https://github.com/therealtadda/M365UTCMPowershell#breaking-changes-and-migration'
    }
}
