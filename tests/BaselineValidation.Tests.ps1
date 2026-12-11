BeforeAll {
    $moduleRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $moduleRoot 'Quorum.psd1') -Force
}

Describe 'Baseline finding validation' {
    It 'rejects malformed entries before writing any report: <Name>' -TestCases @(
        @{ Name = 'missing rule'; Json = '{"findings":[{"quorumIds":[]}]}'; ErrorText = 'ruleId' }
        @{ Name = 'numeric rule'; Json = '{"findings":[{"ruleId":17,"quorumIds":[]}]}'; ErrorText = 'ruleId' }
        @{ Name = 'null row'; Json = '{"findings":[null]}'; ErrorText = 'ruleId' }
        @{ Name = 'scalar id list'; Json = '{"findings":[{"ruleId":"fixture","quorumIds":"fixture-id"}]}'; ErrorText = 'quorumIds array' }
        @{ Name = 'null id'; Json = '{"findings":[{"ruleId":"fixture","quorumIds":[null]}]}'; ErrorText = 'quorumIds entry' }
    ) {
        param($Name, $Json, $ErrorText)
        $baseline = Join-Path $TestDrive 'bad-baseline.json'
        $outPath = Join-Path $TestDrive 'not-created'
        [System.IO.File]::WriteAllText($baseline, $Json)
        { Invoke-Quorum -Demo -BaselinePath $baseline -Format Json -OutputPath $outPath 6>$null } |
            Should -Throw "*finding #1*$ErrorText*"
        Test-Path -LiteralPath $outPath | Should -BeFalse
    }

    It 'accepts the JSON emitted by a previous demo and reports unchanged findings' {
        $base = Invoke-Quorum -Demo -Format Json -OutputPath (Join-Path $TestDrive 'original') 6>$null
        $result = Invoke-Quorum -Demo -Format Json -BaselinePath $base.JsonPath -OutputPath (Join-Path $TestDrive 'compared') 6>$null
        $doc = [System.IO.File]::ReadAllText($result.JsonPath) | ConvertFrom-Json
        $doc.meta.comparison.newCount | Should -Be 0
        $doc.meta.comparison.resolvedCount | Should -Be 0
        $doc.meta.comparison.unchangedCount | Should -Be $base.FindingCount
    }

    It 'accepts empty device ids for a global finding and preserves valid comparison' {
        $baseline = Join-Path $TestDrive 'global.json'
        [System.IO.File]::WriteAllText($baseline, '{"findings":[{"ruleId":"synthetic-retired-rule","quorumIds":[]}]}')
        $result = Invoke-Quorum -Demo -Format Json -BaselinePath $baseline -OutputPath (Join-Path $TestDrive 'compared-global') 6>$null
        $doc = [System.IO.File]::ReadAllText($result.JsonPath) | ConvertFrom-Json
        $doc.meta.comparison.resolvedCount | Should -Be 1
        $doc.meta.comparison.resolvedKeys[0] | Should -Be 'synthetic-retired-rule|'
    }
}
