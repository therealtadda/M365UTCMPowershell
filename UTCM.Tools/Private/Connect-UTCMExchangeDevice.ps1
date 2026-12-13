function Connect-UTCMExchangeDevice {
    [CmdletBinding()]
    param()

    if (-not (Get-Command Get-ConnectionInformation -ErrorAction SilentlyContinue)) {
        throw 'Exchange device sign-in requires Get-ConnectionInformation. Install ExchangeOnlineManagement 3.0.0 or later.'
    }

    $connections = @(Get-ConnectionInformation -ErrorAction Stop)
    $usable = @()
    foreach ($connection in $connections) {
        $state = $connection.PSObject.Properties['State']
        $eop = $connection.PSObject.Properties['IsEopSession']
        $prefix = $connection.PSObject.Properties['ModulePrefix']
        if (-not $state -or -not $eop -or -not $prefix -or $null -eq $eop.Value) {
            throw 'Cannot determine whether an existing Exchange connection can be reused. Inspect the connections before proceeding.'
        }
        if ($state.Value -eq 'Connected' -and $eop.Value -eq $false -and
            [string]::IsNullOrWhiteSpace([string]$prefix.Value)) {
            $usable += $connection
        }
    }
    if ($usable.Count -gt 1) {
        throw 'Multiple unprefixed Exchange connections are active. Select a single connection before proceeding.'
    }
    if ($usable.Count -eq 1) {
        Write-Log -Color Gray -Message 'Reusing an existing Exchange Online connection.'
        return
    }

    if ($PSVersionTable.PSVersion -lt [version]'7.0.3') {
        throw 'Exchange device sign-in requires PowerShell 7.0.3 or later.'
    }
    $command = Get-Command Connect-ExchangeOnline -ErrorAction Stop
    if (-not $command.Parameters.ContainsKey('Device')) {
        throw 'The loaded ExchangeOnlineManagement module does not support device sign-in. Update the module.'
    }

    Write-Log -Color Cyan -Message 'Connecting to Exchange Online using device-code authentication...'
    Connect-ExchangeOnline -ShowBanner:$false -Device -ErrorAction Stop
}
