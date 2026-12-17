BeforeAll {
    Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'Quorum.psd1') -Force
}

Describe 'Combined offline inventory source validation' {
    It 'rejects malformed <Source> inventory before reporting it as collected' -ForEach @(
        @{ Source = 'intune'; Json = '{"intune":null,"entra":[]}' }
        @{ Source = 'entra'; Json = '{"intune":[],"entra":{"value":[]}}' }
        @{ Source = 'defender'; Json = '{"intune":[],"defender":false}' }
        @{ Source = 'conditionalAccessPolicies'; Json = '{"intune":[],"conditionalAccessPolicies":""}' }
    ) {
        $path = Join-Path $TestDrive ($Source + '.json')
        $out = Join-Path $TestDrive ($Source + '-out')
        [System.IO.File]::WriteAllText($path, $Json)
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json } |
            Should -Throw "*property $Source must be an array*"
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'rejects malformed entries in combined <Source> inventory before writing reports' -ForEach @(
        @{ Source = 'intune'; Json = '{"intune":[{},42]}'; ErrorText = 'item 2 must be a JSON object' }
        @{ Source = 'entra'; Json = '{"entra":[null]}'; ErrorText = 'item 1 must be a JSON object' }
        @{ Source = 'defender'; Json = '{"defender":[{"value":[],"@odata.nextLink":"https://example.test/next"}]}'; ErrorText = 'contains nested API page objects' }
        @{ Source = 'conditionalAccessPolicies'; Json = '{"conditionalAccessPolicies":[false]}'; ErrorText = 'item 1 must be a JSON object' }
    ) {
        $path = Join-Path $TestDrive ($Source + '-items.json')
        $out = Join-Path $TestDrive ($Source + '-items-out')
        [System.IO.File]::WriteAllText($path, $Json)
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json } |
            Should -Throw "*property $Source $ErrorText*"
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'accepts deliberately empty source arrays' {
        $path = Join-Path $TestDrive 'empty.json'
        $out = Join-Path $TestDrive 'empty-out'
        [System.IO.File]::WriteAllText($path, '{"intune":[],"entra":[],"defender":[],"conditionalAccessPolicies":[]}')
        $result = Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json
        $result.Mode | Should -Be 'Import'
        $result.DeviceCount | Should -Be 0
        Test-Path -LiteralPath $result.JsonPath | Should -BeTrue
    }
}

Describe 'Combined offline directory and governance validation' {
    It 'rejects malformed <Source> before reporting it as collected' -ForEach @(
        @{ Source = 'groups'; Value = 'null'; ErrorText = 'must be an array' }
        @{ Source = 'administrativeUnits'; Value = '[false]'; ErrorText = 'item 1 must be a JSON object' }
        @{ Source = 'conditionalAccessPlans'; Value = '{"value":[]}'; ErrorText = 'must be an array' }
        @{ Source = 'lifecyclePolicies'; Value = '[null]'; ErrorText = 'item 1 must be a JSON object' }
        @{ Source = 'agentIdentities'; Value = '[{"value":[]}]'; ErrorText = 'contains nested API page objects' }
    ) {
        $path = Join-Path $TestDrive ($Source + '.json')
        $out = Join-Path $TestDrive ($Source + '-out')
        [System.IO.File]::WriteAllText($path, ('{"intune":[],"' + $Source + '":' + $Value + '}'))
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json } |
            Should -Throw "*property $Source $ErrorText*"
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'accepts deliberately empty supplemental arrays' {
        $path = Join-Path $TestDrive 'supplemental-empty.json'
        $out = Join-Path $TestDrive 'supplemental-empty-out'
        [System.IO.File]::WriteAllText($path, '{"intune":[],"groups":[],"administrativeUnits":[],"conditionalAccessPlans":[],"lifecyclePolicies":[],"agentIdentities":[]}')
        $result = Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json
        $result.Mode | Should -Be 'Import'
        Test-Path -LiteralPath $result.JsonPath | Should -BeTrue
    }
}
