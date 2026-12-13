Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'Module authentication preferences' {
    BeforeEach {
        Set-UTCMAuthenticationPreference -Reset
        Mock -ModuleName UTCM.Tools Get-MgContext { throw 'Preference changes must not inspect the Graph connection.' }
        Mock -ModuleName UTCM.Tools Connect-MgGraph { throw 'Preference changes must not authenticate.' }
    }

    It 'Updates preferences independently and returns a detached copy' {
        Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -GraphAuthentication DeviceCode
        Set-UTCMAuthenticationPreference -ExchangeAuthentication DeviceCode
        $result = Get-UTCMAuthenticationPreference
        $result.TenantId | Should -Be ([guid]'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee')
        $result.GraphAuthentication | Should -Be 'DeviceCode'
        $result.ExchangeAuthentication | Should -Be 'DeviceCode'
        $result.GraphAuthentication = 'Default'
        (Get-UTCMAuthenticationPreference).GraphAuthentication | Should -Be 'DeviceCode'
        Should -Invoke -ModuleName UTCM.Tools Get-MgContext -Times 0 -Exactly
        Should -Invoke -ModuleName UTCM.Tools Connect-MgGraph -Times 0 -Exactly
    }

    It 'Clears the tenant separately and resets all settings without signing in' {
        Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' `
            -GraphAuthentication DeviceCode -ExchangeAuthentication DeviceCode
        Set-UTCMAuthenticationPreference -ClearTenantId
        $preference = Get-UTCMAuthenticationPreference
        $preference.TenantId | Should -BeNullOrEmpty
        $preference.GraphAuthentication | Should -Be 'DeviceCode'
        $preference.ExchangeAuthentication | Should -Be 'DeviceCode'
        Set-UTCMAuthenticationPreference -Reset
        $preference = Get-UTCMAuthenticationPreference
        $preference.TenantId | Should -BeNullOrEmpty
        $preference.GraphAuthentication | Should -Be 'Default'
        $preference.ExchangeAuthentication | Should -Be 'Default'
        Should -Invoke -ModuleName UTCM.Tools Connect-MgGraph -Times 0 -Exactly
    }

    It 'Rejects invalid or conflicting updates atomically' {
        Set-UTCMAuthenticationPreference -GraphAuthentication DeviceCode
        { Set-UTCMAuthenticationPreference -TenantId '00000000-0000-0000-0000-000000000000' -GraphAuthentication Default } |
            Should -Throw '*TenantId*'
        { Set-UTCMAuthenticationPreference -GraphAuthentication Default -ExchangeAuthentication Invalid } | Should -Throw
        { Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' -ClearTenantId -GraphAuthentication Default } |
            Should -Throw '*cannot be used together*'
        { Set-UTCMAuthenticationPreference -Reset -GraphAuthentication Default } | Should -Throw
        { Set-UTCMAuthenticationPreference } | Should -Throw
        $preference = Get-UTCMAuthenticationPreference
        $preference.TenantId | Should -BeNullOrEmpty
        $preference.GraphAuthentication | Should -Be 'DeviceCode'
        $preference.ExchangeAuthentication | Should -Be 'Default'
    }

    It 'Does not update or reset preferences under WhatIf' {
        Set-UTCMAuthenticationPreference -GraphAuthentication DeviceCode
        Set-UTCMAuthenticationPreference -ExchangeAuthentication DeviceCode -WhatIf
        Set-UTCMAuthenticationPreference -Reset -WhatIf
        $preference = Get-UTCMAuthenticationPreference
        $preference.GraphAuthentication | Should -Be 'DeviceCode'
        $preference.ExchangeAuthentication | Should -Be 'Default'
    }
}

Describe 'Authentication preference lifetime' {
    It 'Resets preferences on module reload without changing the Graph SDK context' {
        Set-UTCMAuthenticationPreference -TenantId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' `
            -GraphAuthentication DeviceCode -ExchangeAuthentication DeviceCode
        Mock -ModuleName UTCM.Tools Connect-MgGraph { throw 'Reload must not authenticate.' }
        Mock -ModuleName UTCM.Tools Disconnect-MgGraph { throw 'Reload must not disconnect.' }
        Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force
        $preference = Get-UTCMAuthenticationPreference
        $preference.TenantId | Should -BeNullOrEmpty
        $preference.GraphAuthentication | Should -Be 'Default'
        $preference.ExchangeAuthentication | Should -Be 'Default'
    }
}
