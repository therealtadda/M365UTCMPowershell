function Get-UTCMApiUri {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $Uri,
        [ValidateSet('v1.0','beta')][string] $ApiVersion = 'v1.0'
    )

    if ($Uri -notmatch '^/v1\.0/admin/configurationManagement(?:/|$)') {
        throw "Expected a UTCM configuration-management endpoint."
    }
    return ($Uri -replace '^/v1\.0/', "/$ApiVersion/")
}
