BeforeAll {
    Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'Quorum.psd1') -Force
}

Describe 'Offline Graph error envelopes' {
    It 'rejects a failed registration response mixed into an otherwise usable page' {
        $path = Join-Path $TestDrive 'failed-registration.json'
        $out = Join-Path $TestDrive 'identity-out'
        [System.IO.File]::WriteAllText($path, '{"value":[{"id":"sample","methodsRegistered":["mobilePhone"]},{"error":{"code":"Forbidden","message":"synthetic failure"}}]}')
        { Invoke-QuorumIdentityCheck -RegistrationDetailsPath $path -OutputPath $out } |
            Should -Throw '*item 2 is an API error response*'
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'rejects a failed collection embedded in the combined inventory' {
        $path = Join-Path $TestDrive 'failed-inventory.json'
        $out = Join-Path $TestDrive 'inventory-out'
        [System.IO.File]::WriteAllText($path, '{"intune":[],"groups":[{"error":{"code":"Forbidden","message":"synthetic failure"}}]}')
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json } |
            Should -Throw '*property groups item 1 is an API error response*'
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'does not reject an identifiable inventory record with an error-shaped field' {
        $path = Join-Path $TestDrive 'identified-registration.json'
        $out = Join-Path $TestDrive 'identified-out'
        [System.IO.File]::WriteAllText($path, '[{"id":"sample","methodsRegistered":["mobilePhone"],"error":{"code":"Unrelated"}}]')
        $result = Invoke-QuorumIdentityCheck -RegistrationDetailsPath $path -OutputPath $out
        $result.FindingCount | Should -Be 1
        Test-Path -LiteralPath $result.JsonPath | Should -BeTrue
    }
}
