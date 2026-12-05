BeforeAll {
    Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'Quorum.psd1') -Force
}

Describe 'Offline paginated export validation' {
    It 'rejects a partial API page rather than evaluating an incomplete device inventory' {
        $path = Join-Path $TestDrive 'partial.json'
        $out = Join-Path $TestDrive 'partial-out'
        '{"value":[],"@odata.nextLink":"https://example.test/continuation"}' |
            Set-Content -LiteralPath $path -Encoding UTF8
        { Invoke-Quorum -IntunePath $path -OutputPath $out } |
            Should -Throw '*incomplete API page*Save all pages as one JSON array*'
        (Test-Path -LiteralPath (Join-Path $out 'Quorum-Findings.json')) | Should -BeFalse
    }

    It 'accepts complete or aggregated JSON: <Label>' -ForEach @(
        @{ Label = 'array'; Json = '[]' }
        @{ Label = 'single page'; Json = '{"value":[]}' }
        @{ Label = 'final page'; Json = '{"value":[],"@odata.nextLink":null}' }
    ) {
        $path = Join-Path $TestDrive ($Label + '.json')
        $out = Join-Path $TestDrive ($Label + '-out')
        $Json | Set-Content -LiteralPath $path -Encoding UTF8
        $result = Invoke-Quorum -IntunePath $path -OutputPath $out
        $result.Mode | Should -Be 'Import'
        $result.DeviceCount | Should -Be 0
    }
}
