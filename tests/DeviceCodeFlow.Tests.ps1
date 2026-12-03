BeforeAll {
    $script:ModuleRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:ModuleRoot 'Quorum.psd1') -Force
    $script:Work = Join-Path $script:ModuleRoot ('.tmp/devicecode-tests-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:Work -Force | Out-Null
    $script:Rule = Join-Path $script:ModuleRoot 'rules/Q019-device-code-flow-not-blocked.yaml'

    function script:New-DeviceCodePolicy {
        param(
            [string]$Id = '10000000-0000-4000-8000-000000000001',
            [string]$Name = 'Device code block',
            [string]$State = 'enabled'
        )
        [ordered]@{
            id = $Id
            displayName = $Name
            state = $State
            conditions = [ordered]@{
                users = [ordered]@{ includeUsers = @('All'); excludeUsers = @(); includeGroups = @(); excludeGroups = @(); includeRoles = @(); excludeRoles = @() }
                applications = [ordered]@{ includeApplications = @('All'); excludeApplications = @(); includeUserActions = @(); includeAuthenticationContextClassReferences = @() }
                authenticationFlows = [ordered]@{ transferMethods = @('deviceCodeFlow') }
            }
            grantControls = [ordered]@{ operator = 'OR'; builtInControls = @('block') }
        }
    }

    function script:Write-TestJson {
        param([string]$Name, $Value)
        $path = Join-Path $script:Work $Name
        [System.IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $Value -Depth 30))
        return $path
    }

    function script:Invoke-PolicyFile {
        param($Policies, [string]$Name, [switch]$Redact)
        $path = Write-TestJson ($Name + '.json') $Policies
        Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath $script:Rule -OutputPath (Join-Path $script:Work $Name) -Redact:$Redact 6>$null
    }
}

AfterAll {
    if ($script:Work -and (Test-Path -LiteralPath $script:Work)) { Remove-Item -LiteralPath $script:Work -Recurse -Force }
}

Describe 'Device code policy set facts and Q019' {
    It 'suppresses Q019 for an enabled unrestricted block' {
        $r = Invoke-PolicyFile @((New-DeviceCodePolicy)) 'enabled'
        $r.DeviceCount | Should -Be 0
        $r.FindingCount | Should -Be 0
    }

    It 'reports one high finding with all evidence for report-only policies' {
        $policy = New-DeviceCodePolicy -Id '10000000-0000-4000-8000-000000000002' -Name 'Quiet Lantern' -State 'enabledForReportingButNotEnforced'
        $r = Invoke-PolicyFile @{ value = @($policy) } 'report-only'
        $r.FindingCount | Should -Be 1
        $finding = $r.Findings[0]
        $finding['ruleId'] | Should -Be 'Q019'
        $finding['severity'] | Should -Be 'high'
        $evidence = @{}
        foreach ($item in @($finding['evidence'])) { $evidence[$item['key']] = $item['value'] }
        $evidence['caPolicySet.enforcingDeviceCodeBlockCount'] | Should -Be '0'
        $evidence['caPolicySet.reportOnlyDeviceCodeBlockCount'] | Should -Be '1'
        $evidence['caPolicySet.reportOnlyPolicies'] | Should -Match '10000000-0000-4000-8000-000000000002.*Quiet Lantern'
    }

    It 'reports an empty supplied policy source with numeric zero counts and an empty list' {
        $r = Invoke-PolicyFile @() 'empty'
        $r.FindingCount | Should -Be 1
        $evidence = @{}
        foreach ($item in @($r.Findings[0]['evidence'])) { $evidence[$item['key']] = $item['value'] }
        $evidence['caPolicySet.enforcingDeviceCodeBlockCount'] | Should -Be '0'
        $evidence['caPolicySet.reportOnlyDeviceCodeBlockCount'] | Should -Be '0'
        $evidence.ContainsKey('caPolicySet.reportOnlyPolicies') | Should -BeTrue
        $evidence['caPolicySet.reportOnlyPolicies'] | Should -Be ''
    }

    It 'keeps report-only evidence sorted and lets an enabled block suppress the finding' {
        $b = New-DeviceCodePolicy -Id '10000000-0000-4000-8000-00000000000b' -Name 'Second' -State 'enabledForReportingButNotEnforced'
        $a = New-DeviceCodePolicy -Id '10000000-0000-4000-8000-00000000000a' -Name 'First' -State 'enabledForReportingButNotEnforced'
        $r = Invoke-PolicyFile @($b, $a) 'sorted'
        $text = @($r.Findings[0]['evidence'] | Where-Object { $_['key'] -eq 'caPolicySet.reportOnlyPolicies' })[0]['value']
        $text.IndexOf('00000000000a') | Should -BeLessThan $text.IndexOf('00000000000b')
        $enforcing = New-DeviceCodePolicy -Id '10000000-0000-4000-8000-00000000000c'
        (Invoke-PolicyFile @($b, $enforcing, $a) 'mixed').FindingCount | Should -Be 0
    }

    It 'does not accept <Name> as proof' -ForEach @(
        @{ Name = 'disabled'; Change = { param($p) $p.state = 'disabled' } }
        @{ Name = 'unknown-state'; Change = { param($p) $p.state = 'future' } }
        @{ Name = 'wrong-flow'; Change = { param($p) $p.conditions.authenticationFlows.transferMethods = @('authenticationTransfer') } }
        @{ Name = 'no-block'; Change = { param($p) $p.grantControls.builtInControls = @('mfa') } }
        @{ Name = 'group-only'; Change = { param($p) $p.conditions.users.includeUsers = @(); $p.conditions.users.includeGroups = @('group-1') } }
        @{ Name = 'user-exclusion'; Change = { param($p) $p.conditions.users.excludeUsers = @('user-1') } }
        @{ Name = 'group-exclusion'; Change = { param($p) $p.conditions.users.excludeGroups = @('group-1') } }
        @{ Name = 'role-exclusion'; Change = { param($p) $p.conditions.users.excludeRoles = @('role-1') } }
        @{ Name = 'guest-exclusion'; Change = { param($p) $p.conditions.users.excludeGuestsOrExternalUsers = $true } }
        @{ Name = 'limited-resource'; Change = { param($p) $p.conditions.applications.includeApplications = @('app-1') } }
        @{ Name = 'resource-exclusion'; Change = { param($p) $p.conditions.applications.excludeApplications = @('app-1') } }
        @{ Name = 'platform-filter'; Change = { param($p) $p.conditions.platforms = [ordered]@{ includePlatforms = @('windows') } } }
        @{ Name = 'unknown-condition'; Change = { param($p) $p.conditions.futureCondition = [ordered]@{ values = @('x') } } }
        @{ Name = 'missing-fields'; Change = { param($p) $p.conditions = [ordered]@{} } }
    ) {
        $policy = New-DeviceCodePolicy
        & $Change $policy
        (Invoke-PolicyFile @($policy) ('negative-' + $Name)).FindingCount | Should -Be 1
    }
}

Describe 'Conditional Access policy import contract' {
    It 'accepts a policy-only inventory and counts raw policies as source records' {
        $inventory = Write-TestJson 'inventory.json' ([ordered]@{ conditionalAccessPolicies = @(
            (New-DeviceCodePolicy -Id '10000000-0000-4000-8000-000000000011' -State 'disabled'),
            (New-DeviceCodePolicy -Id '10000000-0000-4000-8000-000000000012' -State 'disabled'),
            (New-DeviceCodePolicy -Id '10000000-0000-4000-8000-000000000013' -State 'disabled')
        ) })
        $r = Invoke-Quorum -InventoryPath $inventory -RulesPath $script:Rule -OutputPath (Join-Path $script:Work 'inventory') 6>$null
        $r.DeviceCount | Should -Be 0
        $r.FindingCount | Should -Be 1
        $status = @($r.CollectorStatus | Where-Object { $_['source'] -eq 'Entra Conditional Access policies' })[0]
        $status['recordCount'] | Should -Be 3
    }

    It 'does not evaluate Q019 when the policy source is absent' {
        $entra = Write-TestJson 'one-device.json' @([ordered]@{ id = 'e1'; deviceId = 'd1'; displayName = 'test-device'; accountEnabled = $true })
        $r = Invoke-Quorum -EntraPath $entra -RulesPath $script:Rule -OutputPath (Join-Path $script:Work 'absent') 6>$null
        $r.FindingCount | Should -Be 0
        @($r.CollectorStatus | Where-Object { $_['source'] -eq 'Entra Conditional Access policies' }).Count | Should -Be 0
    }

    It 'combines an inventory without policies with a separate policy path' {
        $inventory = Write-TestJson 'devices.json' ([ordered]@{ entra = @() })
        $policies = Write-TestJson 'separate-policies.json' @()
        $r = Invoke-Quorum -InventoryPath $inventory -ConditionalAccessPolicyPath $policies -RulesPath $script:Rule -OutputPath (Join-Path $script:Work 'combined') 6>$null
        $r.FindingCount | Should -Be 1
    }

    It 'rejects duplicate, null, bare-object and wrong-type policy sources' {
        $empty = Write-TestJson 'empty-policies.json' @()
        $duplicate = Write-TestJson 'duplicate.json' ([ordered]@{ entra = @(); conditionalAccessPolicies = @() })
        { Invoke-Quorum -InventoryPath $duplicate -ConditionalAccessPolicyPath $empty -RulesPath $script:Rule -OutputPath (Join-Path $script:Work 'dup') 6>$null } | Should -Throw '*conditionalAccessPolicies*'

        $nullInventory = Write-TestJson 'null-inventory.json' ([ordered]@{ conditionalAccessPolicies = $null })
        { Invoke-Quorum -InventoryPath $nullInventory -RulesPath $script:Rule -OutputPath (Join-Path $script:Work 'null') 6>$null } | Should -Throw '*conditionalAccessPolicies*'

        $bare = Write-TestJson 'bare-policy.json' (New-DeviceCodePolicy)
        { Invoke-Quorum -ConditionalAccessPolicyPath $bare -RulesPath $script:Rule -OutputPath (Join-Path $script:Work 'bare') 6>$null } | Should -Throw '*array*'

        $wrong = Write-TestJson 'wrong-inventory.json' ([ordered]@{ entra = @(); conditionalAccessPolicies = 'wrong' })
        { Invoke-Quorum -InventoryPath $wrong -RulesPath $script:Rule -OutputPath (Join-Path $script:Work 'wrong') 6>$null } | Should -Throw '*conditionalAccessPolicies*'
    }
}

Describe 'Q019 rule contract and reporting' {
    It 'accepts Q019 and keeps policy-set facts separate from device facts' {
        (Test-QuorumRule -Path $script:Rule -Quiet) | Should -BeTrue
        InModuleScope Quorum {
            $doc = [ordered]@{ id = 'X19'; title = 't'; severity = 'low'; description = 'd'; whyItMatters = 'w'; remediation = 'Check the exported policy in the access console.'; subject = 'conditionalAccessPolicySet'; condition = [ordered]@{ fact = 'intune.present'; op = 'eq'; value = $true } }
            $path = Join-Path $script:QuorumModuleRoot '.tmp/x19.yaml'
            $yaml = "id: X19`ntitle: t`nseverity: low`nsubject: conditionalAccessPolicySet`ndescription: d`nwhyItMatters: w`nremediation: Check the exported policy in the access console.`ncondition:`n  fact: intune.present`n  op: eq`n  value: true`n"
            [System.IO.File]::WriteAllText($path, $yaml)
            try { (Test-QuorumRule -Path $path).Valid | Should -BeFalse } finally { Remove-Item -LiteralPath $path -Force }
        }
    }

    It 'redacts a policy display name from every report while preserving evidence keys' {
        $policy = New-DeviceCodePolicy -Name 'Quiet Lantern' -State 'enabledForReportingButNotEnforced'
        $r = Invoke-PolicyFile @($policy) 'redacted' -Redact
        foreach ($path in @($r.JsonPath, $r.CsvPath, $r.MarkdownPath, $r.HtmlPath)) {
            $text = [System.IO.File]::ReadAllText($path)
            $text | Should -Not -Match 'Quiet Lantern'
            $text | Should -Match 'caPolicySet.reportOnlyPolicies'
        }
    }
}
