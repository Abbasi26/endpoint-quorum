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

    It 'rejects malformed <Name> inventory text before writing reports' -ForEach @(
        @{ Name = 'UTF-8'; CodePage = 65001; Invalid = [byte[]]@(0xFF); Preamble = [byte[]]@() }
        @{ Name = 'UTF-16LE'; CodePage = 1200; Invalid = [byte[]]@(0x00, 0xD8); Preamble = [byte[]]@(0xFF, 0xFE) }
    ) {
        $path = Join-Path $TestDrive ($Name + '-malformed.json')
        $out = Join-Path $TestDrive ($Name + '-malformed-out')
        $encoding = [Text.Encoding]::GetEncoding($CodePage)
        $prefix = $encoding.GetBytes('{"intune":[{"deviceName":"')
        $suffix = $encoding.GetBytes('"}]}')
        [IO.File]::WriteAllBytes($path, [byte[]]($Preamble + $prefix + $Invalid + $suffix))
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json } |
            Should -Throw '*invalid text encoding*'
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'accepts <Name> inventory with its existing BOM' -ForEach @(
        @{ Name = 'UTF-8'; CodePage = 65001 }
        @{ Name = 'UTF-16LE'; CodePage = 1200 }
        @{ Name = 'UTF-16BE'; CodePage = 1201 }
        @{ Name = 'UTF-32LE'; CodePage = 12000 }
        @{ Name = 'UTF-32BE'; CodePage = 12001 }
    ) {
        $path = Join-Path $TestDrive ($Name + '.json')
        $out = Join-Path $TestDrive ($Name + '-out')
        $encoding = [Text.Encoding]::GetEncoding($CodePage)
        [IO.File]::WriteAllBytes($path, [byte[]]($encoding.GetPreamble() + $encoding.GetBytes('{"intune":[]}')))
        $result = Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json
        $result.Mode | Should -Be 'Import'
        $result.DeviceCount | Should -Be 0
        Test-Path -LiteralPath $result.JsonPath | Should -BeTrue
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

Describe 'Offline export size checks' {
    It 'rejects oversized raw input before writing a report' {
        $path = Join-Path $TestDrive 'large.json'
        $out = Join-Path $TestDrive 'large-out'
        $file = [IO.File]::OpenWrite($path)
        try { $file.SetLength(268435457) } finally { $file.Dispose() }
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json } |
            Should -Throw '*maximum size*'
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'bounds decompression separately from the compressed size' {
        $path = Join-Path $TestDrive 'compressed.json'
        $file = [IO.File]::Create($path)
        $stream = [IO.Compression.GZipStream]::new($file, [IO.Compression.CompressionMode]::Compress)
        try {
            $decoded = [Text.Encoding]::UTF8.GetBytes(' ' * 512)
            $stream.Write($decoded, 0, $decoded.Length)
        } finally { $stream.Dispose(); $file.Dispose() }
        (Get-Item -LiteralPath $path).Length | Should -BeLessThan 64
        InModuleScope Quorum -Parameters @{ InputFile = $path } {
            param($InputFile)
            { Read-QuorumExportText -Path $InputFile -MaxBytes 64 } | Should -Throw '*maximum decoded size*'
        }
    }
}

Describe 'Offline inventory reference time validation' {
    It 'rejects explicit invalid asOf (<Name>) before replacing reports' -ForEach @(
        @{ Name = 'false'; Value = 'false' }
        @{ Name = 'zero'; Value = '0' }
        @{ Name = 'null'; Value = 'null' }
        @{ Name = 'empty'; Value = '""' }
        @{ Name = 'whitespace'; Value = '" "' }
        @{ Name = 'array'; Value = '["2026-04-15T12:00:00Z"]' }
        @{ Name = 'object'; Value = '{}' }
        @{ Name = 'invalid text'; Value = '"not a date"' }
    ) {
        $path = Join-Path $TestDrive ($Name + '.json')
        $out = Join-Path $TestDrive ($Name + '-out')
        [void](New-Item -ItemType Directory -Path $out)
        $report = Join-Path $out 'Quorum-Findings.json'
        [IO.File]::WriteAllText($report, 'previous report')
        [IO.File]::WriteAllText($path, ('{"intune":[],"asOf":' + $Value + '}'))
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json } |
            Should -Throw '*invalid asOf timestamp*'
        { Invoke-Quorum -InventoryPath $path -OutputPath $out -Format Json -AsOf ([datetime]'2026-04-15T12:00:00Z') } |
            Should -Throw '*invalid asOf timestamp*'
        [IO.File]::ReadAllText($report) | Should -BeExactly 'previous report'
    }

    It 'retains a valid reference time and an explicit override' {
        $path = Join-Path $TestDrive 'timestamp.json'
        [IO.File]::WriteAllText($path, '{"intune":[],"asOf":"2026-04-15T14:00:00+02:00"}')
        $result = Invoke-Quorum -InventoryPath $path -OutputPath (Join-Path $TestDrive 'timestamp-out') -Format Json
        ([IO.File]::ReadAllText($result.JsonPath) | ConvertFrom-Json).meta.asOf | Should -Be '2026-04-15 12:00 UTC'
        $result = Invoke-Quorum -InventoryPath $path -OutputPath (Join-Path $TestDrive 'override-out') -Format Json -AsOf ([datetime]'2026-05-01T10:00:00Z')
        ([IO.File]::ReadAllText($result.JsonPath) | ConvertFrom-Json).meta.asOf | Should -Be '2026-05-01 10:00 UTC'
    }

    It 'accepts an omitted reference time and uses the explicit override' {
        $path = Join-Path $TestDrive 'omitted.json'
        [IO.File]::WriteAllText($path, '{"intune":[]}')
        $result = Invoke-Quorum -InventoryPath $path -OutputPath (Join-Path $TestDrive 'omitted-out') -Format Json -AsOf ([datetime]'2026-05-01T10:00:00Z')
        ([IO.File]::ReadAllText($result.JsonPath) | ConvertFrom-Json).meta.asOf | Should -Be '2026-05-01 10:00 UTC'
    }
}
