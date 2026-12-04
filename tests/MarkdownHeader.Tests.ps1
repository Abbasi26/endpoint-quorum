BeforeAll {
    Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'Quorum.psd1') -Force
}

Describe 'Markdown summary header' {
    BeforeEach {
        $script:HeaderModel = @{
            meta = @{ mode = 'Import'; asOf = '2026-01-01'; generatedAt = '2026-01-01'; deviceCount = 0; findingCount = 0; clearCount = 0; redacted = $false }
            findings = @()
            rules = @(
                @{ id = 'Q005'; severity = 'info'; title = 'Unused rule' }
                @{ id = 'Q004'; severity = 'low'; title = 'Low rule' }
                @{ id = 'Q003'; severity = 'medium'; title = 'Medium rule' }
                @{ id = 'Q002'; severity = 'high'; title = 'High rule' }
                @{ id = 'Q001'; severity = 'high'; title = 'Another high rule' }
                @{ id = 'Q006'; severity = 'critical'; title = 'Critical rule' }
            )
            collectors = @()
        }
    }

    It 'explicitly reports no finding rules even when rules were loaded' {
        $header = (InModuleScope Quorum -Parameters @{ Model = $script:HeaderModel } { param($Model) New-QuorumMarkdown $Model }) -split '## Severity', 2
        $header[0] | Should -Match '(?m)^\| Finding rules \| None \|\r?$'
        $header[0] | Should -Not -Match 'Q00[1-6]'
    }

    It 'reports a single rule without requiring multiple findings' {
        $script:HeaderModel.findings = @(@{ ruleId = 'Q004'; severity = 'low'; evidence = @() })
        $header = (InModuleScope Quorum -Parameters @{ Model = $script:HeaderModel } { param($Model) New-QuorumMarkdown $Model }) -split '## Severity', 2
        $header[0] | Should -Match '(?m)^\| Finding rules \| Q004 \(low\) \|\r?$'
    }

    It 'deduplicates finding rules and orders them by severity then id' {
        $script:HeaderModel.findings = @(
            @{ ruleId = 'Q004'; severity = 'low'; evidence = @() }
            @{ ruleId = 'Q002'; severity = 'high'; evidence = @() }
            @{ ruleId = 'Q001'; severity = 'high'; evidence = @() }
            @{ ruleId = 'Q003'; severity = 'medium'; evidence = @() }
            @{ ruleId = 'Q006'; severity = 'critical'; evidence = @() }
            @{ ruleId = 'Q001'; severity = 'high'; evidence = @() }
        )
        $header = (InModuleScope Quorum -Parameters @{ Model = $script:HeaderModel } { param($Model) New-QuorumMarkdown $Model }) -split '## Severity', 2
        $header[0] | Should -Match '(?m)^\| Finding rules \| Q006 \(critical\); Q001 \(high\); Q002 \(high\); Q003 \(medium\); Q004 \(low\) \|\r?$'
        $header[0] | Should -Not -Match 'Q005'

        [array]::Reverse($script:HeaderModel.findings)
        [array]::Reverse($script:HeaderModel.rules)
        ((InModuleScope Quorum -Parameters @{ Model = $script:HeaderModel } { param($Model) New-QuorumMarkdown $Model }) -split '## Severity', 2)[0] | Should -BeExactly $header[0]
    }

    It 'includes info findings without copying names or rule prose into the header' {
        $script:HeaderModel.findings = @(@{ ruleId = 'Q005'; severity = 'info'; hostname = 'device.example.test'; evidence = @() })
        $script:HeaderModel.rules[0].title = "Private label | <script>alert(1)</script>`n# Injected"
        $header = (InModuleScope Quorum -Parameters @{ Model = $script:HeaderModel } { param($Model) New-QuorumMarkdown $Model }) -split '## Severity', 2
        $header[0] | Should -Match '(?m)^\| Finding rules \| Q005 \(info\) \|\r?$'
        $header[0] | Should -Not -Match 'device\.example\.test|Private label|<script>|Injected'
    }

    It 'writes the header for a redacted policy-plan report before a severity failure' {
        $rule = Join-Path (Split-Path -Parent $PSScriptRoot) 'rules/Q014-ca-plan-no-enforcing-rule.yaml'
        $out = Join-Path $TestDrive 'policy-report'
        { Invoke-Quorum -Demo -RulesPath $rule -OutputPath $out -Redact -FailOnSeverity medium 6>$null } |
            Should -Throw '*severity medium or worse*'
        $markdown = Get-Content -LiteralPath (Join-Path $out 'Quorum-Summary.md') -Raw
        ($markdown -split '## Severity', 2)[0] | Should -Match '(?m)^\| Finding rules \| Q014 \(medium\) \|\r?$'
    }
}
