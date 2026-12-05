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

    It 'rejects malformed or nested exports: <Label>' -ForEach @(
        @{ Label = 'wrapped pages'; Json = '[{"value":[]},{"value":[]}]'; ErrorPattern = '*nested API page objects*' }
        @{ Label = 'wrapped pages inside value'; Json = '{"value":[{"value":[]}]}'; ErrorPattern = '*nested API page objects*' }
        @{ Label = 'primitive record'; Json = '{"value":[true]}'; ErrorPattern = '*item 1 must be a JSON object*' }
        @{ Label = 'null record'; Json = '{"value":[null]}'; ErrorPattern = '*item 1 must be a JSON object*' }
        @{ Label = 'empty array continuation'; Json = '{"value":[],"@odata.nextLink":[]}'; ErrorPattern = '*invalid @odata.nextLink metadata*' }
    ) {
        $path = Join-Path $TestDrive ($Label + '.json')
        $out = Join-Path $TestDrive ($Label + '-out')
        $Json | Set-Content -LiteralPath $path -Encoding UTF8
        { Invoke-Quorum -IntunePath $path -OutputPath $out } | Should -Throw $ErrorPattern
        (Test-Path -LiteralPath (Join-Path $out 'Quorum-Findings.json')) | Should -BeFalse
    }

    It 'keeps records that legitimately have an ID and a value array' {
        InModuleScope Quorum {
            $record = [pscustomobject]@{ id = 'device-1'; value = @('synthetic') }
            $items = Get-QuorumExportItems -Document @($record) -Path 'synthetic.json'
            $items.Count | Should -Be 1
            $items[0].id | Should -Be 'device-1'
        }
    }
}
