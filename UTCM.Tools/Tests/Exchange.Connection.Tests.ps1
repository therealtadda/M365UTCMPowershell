Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Explicit Exchange device-code connection' {
    InModuleScope UTCM.Tools {
        BeforeAll {
            $script:exchangeConnectionStubs = @()
            if (-not (Get-Command Get-ConnectionInformation -ErrorAction SilentlyContinue)) {
                Set-Item Function:\script:Get-ConnectionInformation { [CmdletBinding()] param() }
                $script:exchangeConnectionStubs += 'Get-ConnectionInformation'
            }
            if (-not (Get-Command Connect-ExchangeOnline -ErrorAction SilentlyContinue)) {
                Set-Item Function:\script:Connect-ExchangeOnline { [CmdletBinding()] param([switch]$Device, [switch]$ShowBanner) }
                $script:exchangeConnectionStubs += 'Connect-ExchangeOnline'
            }
        }

        BeforeEach {
            $script:exchangeConnections = @()
            Mock Get-ConnectionInformation { $script:exchangeConnections }
            Mock Connect-ExchangeOnline {}
            Mock Get-Command { [pscustomobject]@{ Parameters = @{ Device = $true } } } -ParameterFilter {
                $Name -eq 'Connect-ExchangeOnline'
            }
            Mock Write-Log {}
        }

        AfterAll {
            foreach ($name in $script:exchangeConnectionStubs) { Remove-Item "Function:\script:$name" }
            Remove-Variable exchangeConnectionStubs -Scope Script
        }

        It 'Uses device code immediately when no usable Exchange session exists' {
            Connect-UTCMExchangeDevice
            Should -Invoke Connect-ExchangeOnline -Times 1 -Exactly -ParameterFilter {
                $Device -and -not $ShowBanner
            }
        }

        It 'Reuses one existing connected unprefixed Exchange session' {
            $script:exchangeConnections = @([pscustomobject]@{
                State = 'Connected'; IsEopSession = $false; ModulePrefix = ''
            })
            Connect-UTCMExchangeDevice
            Should -Invoke Connect-ExchangeOnline -Times 0 -Exactly
        }

        It 'Does not mistake EOP, disconnected, or prefixed sessions for an unprefixed Exchange session' {
            $script:exchangeConnections = @(
                [pscustomobject]@{ State = 'Connected'; IsEopSession = $true; ModulePrefix = '' },
                [pscustomobject]@{ State = 'Disconnected'; IsEopSession = $false; ModulePrefix = '' },
                [pscustomobject]@{ State = 'Connected'; IsEopSession = $false; ModulePrefix = 'Other' }
            )
            Connect-UTCMExchangeDevice
            Should -Invoke Connect-ExchangeOnline -Times 1 -Exactly -ParameterFilter { $Device }
        }

        It 'Rejects ambiguous or incomplete existing connection information without reconnecting' {
            $script:exchangeConnections = @(
                [pscustomobject]@{ State = 'Connected'; IsEopSession = $false; ModulePrefix = '' },
                [pscustomobject]@{ State = 'Connected'; IsEopSession = $false; ModulePrefix = '' }
            )
            { Connect-UTCMExchangeDevice } | Should -Throw '*Multiple unprefixed*'
            $script:exchangeConnections = @([pscustomobject]@{ State = 'Connected' })
            { Connect-UTCMExchangeDevice } | Should -Throw '*Cannot determine*'
            Should -Invoke Connect-ExchangeOnline -Times 0 -Exactly
        }

        It 'Propagates a device-code failure without retrying interactively' {
            Mock Connect-ExchangeOnline { throw 'Device sign-in denied' }
            { Connect-UTCMExchangeDevice } | Should -Throw '*Device sign-in denied*'
            Should -Invoke Connect-ExchangeOnline -Times 1 -Exactly -ParameterFilter { $Device }
        }

        It 'Propagates connection enumeration failures without signing in' {
            Mock Get-ConnectionInformation { throw 'Exchange enumeration failed' }
            { Connect-UTCMExchangeDevice } | Should -Throw '*Exchange enumeration failed*'
            Should -Invoke Connect-ExchangeOnline -Times 0 -Exactly
        }
    }
}
