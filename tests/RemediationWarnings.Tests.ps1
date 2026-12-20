BeforeAll {
    $script:ModuleRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:ModuleRoot 'Quorum.psd1') -Force
    $script:Work = Join-Path ([System.IO.Path]::GetTempPath()) ('remediation-warnings-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:Work -Force | Out-Null

    function script:Write-Rule {
        param(
            [string]$Name,
            [string]$Remediation,
            [string]$Fact = 'intune.present',
            [string]$Id = 'X100'
        )
        $path = Join-Path $script:Work $Name
        $yaml = @"
id: $Id
title: Example rule
severity: low
description: Example observation
whyItMatters: Example impact
remediation: $Remediation
condition:
  fact: $Fact
  op: eq
  value: true
"@
        [System.IO.File]::WriteAllText($path, $yaml)
        return $path
    }
}

AfterAll {
    if ($script:Work -and (Test-Path -LiteralPath $script:Work)) {
        Remove-Item -LiteralPath $script:Work -Recurse -Force
    }
}

Describe 'Remediation sentence counting' {
    It 'counts <Expected> complete sentences in <Text>' -ForEach @(
        @{ Text = $null; Expected = 0 }
        @{ Text = ''; Expected = 0 }
        @{ Text = '   '; Expected = 0 }
        @{ Text = 'Hello.World'; Expected = 0 }
        @{ Text = 'Hello.World.'; Expected = 1 }
        @{ Text = 'Open example.test using v1.0 and 7.6.'; Expected = 1 }
        @{ Text = 'Use e.g. the access console.'; Expected = 1 }
        @{ Text = 'Use i.e. the access console. Check the exported policy.'; Expected = 2 }
        @{ Text = 'Use z.B. the access console. Check the exported policy.'; Expected = 2 }
        @{ Text = 'Open the console. Check the policy!!!'; Expected = 2 }
        @{ Text = 'Open the console. Check the policy'; Expected = 1 }
        @{ Text = '!!!'; Expected = 0 }
        @{ Text = 'Öffne die Konsole jetzt.'; Expected = 1 }
    ) {
        InModuleScope Quorum -Parameters @{ Value = $Text; Count = $Expected } {
            Get-QuorumRemediationSentenceCount -Remediation $Value | Should -Be $Count
            (Get-QuorumRemediationSentenceCount -Remediation $Value).GetType().FullName | Should -Be 'System.Int32'
        }
    }

    It 'normalizes LF and CRLF inside sentences' {
        InModuleScope Quorum {
            Get-QuorumRemediationSentenceCount "Open the access`nconsole. Check the`r`npolicy." | Should -Be 2
        }
    }

    It 'does not export the private counter' {
        @(Get-Command -Module Quorum).Name | Should -Not -Contain 'Get-QuorumRemediationSentenceCount'
    }
}

Describe 'Test-QuorumRule remediation warnings' {
    It 'returns one non-blocking warning for one complete sentence' {
        $path = Write-Rule 'one.yaml' 'Open the access console.'
        $check = @(Test-QuorumRule -Path $path -WarningAction Stop)

        $check.Count | Should -Be 1
        $check[0].Valid | Should -BeTrue
        @($check[0].Errors).Count | Should -Be 0
        @($check[0].Warnings).Count | Should -Be 1
        $check[0].Warnings[0] | Should -Be 'remediation should contain at least two complete sentences.'
        $check[0].Errors.GetType().FullName | Should -Be 'System.String[]'
        $check[0].Warnings.GetType().FullName | Should -Be 'System.String[]'
        @(Test-QuorumRule -Path $path -Quiet).Count | Should -Be 1
        Test-QuorumRule -Path $path -Quiet | Should -BeTrue
    }

    It 'does not warn for two or more complete sentences' -ForEach @(
        'Open the access console. Check the policy.',
        'Open the access console? Check the policy!',
        'Open the access console. Check the policy!!! Review the result.'
    ) {
        $check = Test-QuorumRule -Path (Write-Rule ('complete-' + [guid]::NewGuid().ToString('N') + '.yaml') $_)
        $check.Valid | Should -BeTrue
        @($check.Warnings).Count | Should -Be 0
        $check.Warnings.GetType().FullName | Should -Be 'System.String[]'
    }

    It 'treats folded and literal YAML with either line ending consistently' -ForEach @(
        @{ Style = '>'; Ending = "`n" },
        @{ Style = '|'; Ending = "`n" },
        @{ Style = '>'; Ending = "`r`n" },
        @{ Style = '|'; Ending = "`r`n" }
    ) {
        $name = 'block-' + [guid]::NewGuid().ToString('N') + '.yaml'
        $path = Join-Path $script:Work $name
        $lines = @(
            'id: X101', 'title: Example rule', 'severity: low',
            'description: Example observation', 'whyItMatters: Example impact',
            ('remediation: ' + $Style), '  Open the access', '  console. Check the policy.',
            'condition:', '  fact: intune.present', '  op: eq', '  value: true'
        )
        [System.IO.File]::WriteAllText($path, ($lines -join $Ending) + $Ending)
        $check = Test-QuorumRule -Path $path
        $check.Valid | Should -BeTrue
        @($check.Warnings).Count | Should -Be 0
    }

    It 'uses the precise minimum-remediation error and no warning for invalid text' -ForEach @(
        'fix it',
        'one two three.',
        'open the console now'
    ) {
        $check = Test-QuorumRule -Path (Write-Rule ('short-' + [guid]::NewGuid().ToString('N') + '.yaml') $_)
        $check.Valid | Should -BeFalse
        $check.Errors | Should -Contain "remediation is too short to be actionable. Use at least four whitespace-separated words and include '.', '?' or '!'."
        @($check.Warnings).Count | Should -Be 0
        Test-QuorumRule -Path $check.Path -Quiet | Should -BeFalse
    }

    It 'warns when an inner point satisfies the existing minimum check' {
        $check = Test-QuorumRule -Path (Write-Rule 'inner-point.yaml' 'Open example.test console now')
        $check.Valid | Should -BeTrue
        @($check.Warnings).Count | Should -Be 1
    }

    It 'keeps warnings when another lint error exists' {
        $check = Test-QuorumRule -Path (Write-Rule 'unknown.yaml' 'Open the access console.' 'unknown.fact')
        $check.Valid | Should -BeFalse
        @($check.Errors).Count | Should -Be 1
        @($check.Warnings).Count | Should -Be 1
    }

    It 'keeps a warning beside a duplicate-id error' {
        $dir = Join-Path $script:Work 'duplicate'
        New-Item -ItemType Directory -Path $dir | Out-Null
        Copy-Item -LiteralPath (Write-Rule 'duplicate-source.yaml' 'Open the access console.' 'intune.present' 'X150') -Destination (Join-Path $dir 'a.yaml')
        Copy-Item -LiteralPath (Write-Rule 'duplicate-source.yaml' 'Open the access console.' 'intune.present' 'X150') -Destination (Join-Path $dir 'b.yaml')

        $checks = @(Test-QuorumRule -Path $dir)
        $checks[1].Valid | Should -BeFalse
        $checks[1].Errors | Should -Match 'Duplicate rule id'
        @($checks[1].Warnings).Count | Should -Be 1
    }

    It 'keeps the error array typed when several lint errors exist' {
        $path = Join-Path $script:Work 'multiple-errors.yaml'
        [System.IO.File]::WriteAllText($path, @'
id: X151
title: Example rule
severity: low
description: Example observation
whyItMatters: Example impact
remediation: Open the access console. Check the policy.
condition:
  fact: unknown.fact
  op: unknown
'@)
        $check = Test-QuorumRule -Path $path
        @($check.Errors).Count | Should -BeGreaterThan 1
        $check.Errors.GetType().FullName | Should -Be 'System.String[]'
        $check.Warnings.GetType().FullName | Should -Be 'System.String[]'
    }

    It 'returns sorted results with stable fields and warning arrays' {
        $dir = Join-Path $script:Work 'ordered'
        New-Item -ItemType Directory -Path $dir | Out-Null
        foreach ($item in @(
            @{ Name = 'c.yaml'; Id = 'X203'; Text = 'Open the access console.'; Fact = 'unknown.fact' },
            @{ Name = 'a.yaml'; Id = 'X201'; Text = 'Open the access console.'; Fact = 'intune.present' },
            @{ Name = 'b.yaml'; Id = 'X202'; Text = 'Open the access console. Check the policy.'; Fact = 'intune.present' }
        )) {
            $path = Join-Path $dir $item.Name
            Copy-Item -LiteralPath (Write-Rule ($item.Id + '.yaml') $item.Text $item.Fact $item.Id) -Destination $path
        }
        $checks = @(Test-QuorumRule -Path $dir)
        @($checks.Id) -join ',' | Should -Be 'X201,X202,X203'
        @($checks.Valid) -join ',' | Should -Be 'True,True,False'
        @($checks | ForEach-Object { @($_.Warnings).Count }) -join ',' | Should -Be '1,0,1'
        @($checks[0].PSObject.Properties.Name) -join ',' | Should -Be 'Path,Id,Valid,Errors,Warnings'
        foreach ($check in $checks) {
            $check.Errors.GetType().FullName | Should -Be 'System.String[]'
            $check.Warnings.GetType().FullName | Should -Be 'System.String[]'
        }
        Test-QuorumRule -Path $dir -Quiet | Should -BeFalse
    }

    It 'returns no warnings for schema and YAML errors' {
        $missing = Join-Path $script:Work 'missing.yaml'
        [System.IO.File]::WriteAllText($missing, "id: X300`ntitle: Missing remediation`n")
        $nullValue = Join-Path $script:Work 'null.yaml'
        [System.IO.File]::WriteAllText($nullValue, "id: X301`ntitle: Null remediation`nremediation:`n")
        $emptyValue = Join-Path $script:Work 'empty-value.yaml'
        [System.IO.File]::WriteAllText($emptyValue, "id: X302`ntitle: Empty remediation`nremediation: ''`n")
        $invalid = Join-Path $script:Work 'invalid.yaml'
        [System.IO.File]::WriteAllText($invalid, "id: X303`n`tbad indentation")

        foreach ($path in @($missing, $nullValue, $emptyValue, $invalid)) {
            $check = Test-QuorumRule -Path $path
            $check.Valid | Should -BeFalse
            @($check.Errors).Count | Should -BeGreaterThan 0
            @($check.Warnings).Count | Should -Be 0
        }
    }

    It 'preserves missing-path and empty-directory errors in quiet mode' {
        $empty = Join-Path $script:Work 'empty'
        New-Item -ItemType Directory -Path $empty | Out-Null
        { Test-QuorumRule -Path (Join-Path $script:Work 'absent') -Quiet } | Should -Throw '*Rules path not found:*'
        { Test-QuorumRule -Path $empty -Quiet } | Should -Throw '*No YAML rules found in*'
    }
}

Describe 'Test-QuorumRule predicate warnings' {
    It 'reports nested ambiguity and keeps the rule valid in quiet mode' {
        $path = Join-Path $script:Work 'ambiguous-predicate.yaml'
        [System.IO.File]::WriteAllText($path, @'
id: X304
title: Example rule
severity: low
description: Example observation
whyItMatters: Example impact
remediation: Open the access console. Check the policy.
parameters:
  baseline: true
condition:
  not:
    fact: intune.present
    op: eq
    value: false
    valueFrom: baseline
'@)
        $check = Test-QuorumRule -Path $path
        $check.Valid | Should -BeTrue
        @($check.Warnings).Count | Should -Be 1
        $check.Warnings[0] | Should -Be "condition.not fact 'intune.present' sets both value and valueFrom; valueFrom takes precedence."
        Test-QuorumRule -Path $path -Quiet | Should -BeTrue

        $yaml = [System.IO.File]::ReadAllText($path)
        [System.IO.File]::WriteAllText($path, ($yaml -replace '(?m)^    value: false\r?\n', ''))
        $check = Test-QuorumRule -Path $path
        $check.Valid | Should -BeTrue
        @($check.Warnings).Count | Should -Be 0
    }
}
