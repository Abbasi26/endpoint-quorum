BeforeAll {
    $script:ModuleRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:ModuleRoot 'Quorum.psd1') -Force
    $script:Work = Join-Path $script:ModuleRoot '.tmp/device-code-tests'
    if (Test-Path -LiteralPath $script:Work) { Remove-Item -LiteralPath $script:Work -Recurse -Force }
    New-Item -ItemType Directory -Path $script:Work | Out-Null

    function script:New-DeviceCodePolicy {
        param([string]$State = 'enabled', [string]$Id = 'policy-a', [string]$Name = 'Global device code block')
        [ordered]@{
            id = $Id
            displayName = $Name
            state = $State
            conditions = [ordered]@{
                users = [ordered]@{ includeUsers = @('All') }
                applications = [ordered]@{ includeApplications = @('All') }
                authenticationFlows = [ordered]@{ transferMethods = @('deviceCodeFlow') }
            }
            grantControls = [ordered]@{ builtInControls = @('block') }
        }
    }

    function script:Write-RawJson {
        param([string]$Name, [string]$Json)
        $path = Join-Path $script:Work $Name
        [System.IO.File]::WriteAllText($path, $Json, (New-Object System.Text.UTF8Encoding($false)))
        return $path
    }

    function script:Write-Json {
        param([string]$Name, $Value)
        Write-RawJson $Name (ConvertTo-Json -InputObject $Value -Depth 30 -Compress)
    }
}

AfterAll {
    if ($script:Work -and (Test-Path -LiteralPath $script:Work)) { Remove-Item -LiteralPath $script:Work -Recurse -Force }
}

Describe 'Q019 device-code-flow block' {
    It 'does not report when one enabled policy globally blocks device code flow' {
        $path = Write-Json 'enabled.json' @((New-DeviceCodePolicy))
        $result = Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work 'enabled-out') 6>$null
        $result.DeviceCount | Should -Be 0
        $result.FindingCount | Should -Be 0
    }

    It 'reports sorted report-only policy details and the export limitation' {
        $policies = @(
            (New-DeviceCodePolicy -State 'enabledForReportingButNotEnforced' -Id 'policy-b' -Name 'Second block')
            (New-DeviceCodePolicy -State 'enabledForReportingButNotEnforced' -Id 'policy-a' -Name 'First block')
        )
        $path = Write-Json 'report-only.json' @{ value = $policies }
        $result = Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work 'report-out') 6>$null
        $result.FindingCount | Should -Be 1
        $result.Findings[0]['severity'] | Should -Be 'high'
        $evidence = @($result.Findings[0]['evidence'])
        (@($evidence | Where-Object key -eq 'caPolicySet.reportOnlyDeviceCodeBlockCount')[0].value) | Should -Be '2'
        ((@($evidence | Where-Object key -eq 'caPolicySet.reportOnlyPolicies')[0].value) -replace '\s', '') | Should -Match 'policy-a.*Firstblock.*policy-b.*Secondblock'
        (@($evidence | Where-Object key -eq 'caPolicySet.assessment')[0].value) | Should -Match 'export'
        @($result.CollectorStatus | Where-Object { $_['source'] -eq 'Entra Conditional Access policies' })[0]['recordCount'] | Should -Be 2
    }

    It 'removes report-only names and ids from every redacted report' {
        $policy = New-DeviceCodePolicy -State 'enabledForReportingButNotEnforced' -Id 'short-secret-id' -Name 'Hidden policy name'
        $path = Write-Json 'redacted.json' @($policy)
        $result = Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -Redact -OutputPath (Join-Path $script:Work 'redacted-out') 6>$null
        $evidence = @($result.Findings[0]['evidence'])
        @($evidence | Where-Object key -eq 'caPolicySet.reportOnlyPolicies').Count | Should -Be 0
        (@($evidence | Where-Object key -eq 'caPolicySet.reportOnlyState')[0].value) | Should -Be 'enabledForReportingButNotEnforced'
        foreach ($file in @($result.HtmlPath, $result.MarkdownPath, $result.CsvPath, $result.JsonPath)) {
            $text = [System.IO.File]::ReadAllText($file)
            $text | Should -Not -Match 'short-secret-id|Hidden policy name'
        }
    }

    It 'reports one finding for an explicitly empty policy export' {
        $path = Write-RawJson 'empty.json' '[]'
        $result = Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work 'empty-out') 6>$null
        $result.FindingCount | Should -Be 1
    }

    It 'does not evaluate Q019 when a combined inventory omits the policy property' {
        $path = Write-RawJson 'no-ca.json' '{"intune":[]}'
        $result = Invoke-Quorum -InventoryPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work 'no-ca-out') 6>$null
        $result.FindingCount | Should -Be 0
    }

    It 'accepts a direct policy array in a combined inventory' {
        $json = '{"intune":[],"conditionalAccessPolicies":[' + (ConvertTo-Json (New-DeviceCodePolicy -State 'enabled') -Depth 30 -Compress) + ']}'
        $path = Write-RawJson 'combined.json' $json
        $result = Invoke-Quorum -InventoryPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work 'combined-out') 6>$null
        $result.FindingCount | Should -Be 0
    }
}

Describe 'Conditional Access policy import validation' {
    It 'rejects invalid standalone export shapes without echoing policy data' -ForEach @(
        @{ Name = 'null'; Json = 'null' }
        @{ Name = 'scalar'; Json = '7' }
        @{ Name = 'object'; Json = '{"id":"do-not-echo"}' }
        @{ Name = 'missing-value'; Json = '{"other":[]}' }
        @{ Name = 'null-value'; Json = '{"value":null}' }
        @{ Name = 'object-value'; Json = '{"value":{}}' }
        @{ Name = 'next-link'; Json = '{"value":[],"@odata.nextLink":null}' }
        @{ Name = 'null-element'; Json = '[null]' }
        @{ Name = 'empty-element'; Json = '[{}]' }
    ) {
        $path = Write-RawJson ("bad-{0}.json" -f $Name) $Json
        { Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work ("bad-{0}-out" -f $Name)) 6>$null } | Should -Throw '*Conditional Access policy export*'
        try { Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work ("bad-{0}-again" -f $Name)) 6>$null } catch { $_.Exception.Message | Should -Not -Match 'do-not-echo' }
    }

    It 'rejects invalid combined policy shapes and pagination markers' -ForEach @(
        @{ Name = 'null'; Json = '{"intune":[],"conditionalAccessPolicies":null}' }
        @{ Name = 'object'; Json = '{"intune":[],"conditionalAccessPolicies":{"value":[]}}' }
        @{ Name = 'root-page'; Json = '{"intune":[],"@odata.nextLink":"","conditionalAccessPolicies":[]}' }
    ) {
        $path = Write-RawJson ("combined-bad-{0}.json" -f $Name) $Json
        { Invoke-Quorum -InventoryPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work ("combined-bad-{0}-out" -f $Name)) 6>$null } | Should -Throw '*Conditional Access*'
    }
}

Describe 'Conservative global scope recognition' {
    It 'rejects each populated restriction or unknown condition' -ForEach @(
        @{ Name = 'excluded-user'; Change = { param($p) $p.conditions.users.excludeUsers = @('user-a') } }
        @{ Name = 'platform'; Change = { param($p) $p.conditions.platforms = [ordered]@{ includePlatforms = @('windows') } } }
        @{ Name = 'location'; Change = { param($p) $p.conditions.locations = [ordered]@{ excludeLocations = @('place-a') } } }
        @{ Name = 'device-filter'; Change = { param($p) $p.conditions.devices = [ordered]@{ deviceFilter = [ordered]@{ mode = 'include'; rule = '' } } } }
        @{ Name = 'risk'; Change = { param($p) $p.conditions.signInRiskLevels = @('high') } }
        @{ Name = 'client-app'; Change = { param($p) $p.conditions.clientAppTypes = @('browser') } }
        @{ Name = 'application-filter'; Change = { param($p) $p.conditions.applications.applicationFilter = [ordered]@{ mode = ''; rule = 'x' } } }
        @{ Name = 'unknown'; Change = { param($p) $p.conditions.unrecognized = $null } }
        @{ Name = 'extra-flow'; Change = { param($p) $p.conditions.authenticationFlows.transferMethods = @('deviceCodeFlow', 'other') } }
    ) {
        $policy = New-DeviceCodePolicy -State 'enabled'
        & $Change $policy
        $path = Write-Json ("scope-{0}.json" -f $Name) @($policy)
        $result = Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work ("scope-{0}-out" -f $Name)) 6>$null
        $result.FindingCount | Should -Be 1
    }

    It 'accepts all documented empty optional forms' {
        $policy = New-DeviceCodePolicy -State 'enabled'
        $policy.conditions.clientAppTypes = @('all')
        $policy.conditions.platforms = [ordered]@{ includePlatforms = @(); excludePlatforms = $null }
        $policy.conditions.locations = [ordered]@{}
        $policy.conditions.devices = [ordered]@{ includeDevices = @(); excludeDevices = @(); deviceFilter = [ordered]@{ mode = ''; rule = '' } }
        $policy.conditions.userRiskLevels = @()
        $policy.conditions.signInRiskLevels = $null
        $policy.conditions.servicePrincipalRiskLevels = @()
        $policy.conditions.insiderRiskLevels = $null
        $policy.conditions.clientApplications = [ordered]@{ includeServicePrincipals = @(); excludeServicePrincipals = @(); servicePrincipalFilter = [ordered]@{} }
        $path = Write-Json 'empty-scope.json' @($policy)
        $result = Invoke-Quorum -ConditionalAccessPolicyPath $path -RulesPath (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml') -OutputPath (Join-Path $script:Work 'empty-scope-out') 6>$null
        $result.FindingCount | Should -Be 0
    }
}

Describe 'Q019 rule schema' {
    It 'accepts Q019 and rejects device facts for its subject' {
        $check = @(Test-QuorumRule -Path (Join-Path $script:ModuleRoot 'rules/Q019-device-code-not-blocked.yaml'))[0]
        $check.Valid | Should -BeTrue
        InModuleScope Quorum {
            $doc = [ordered]@{ id = 'X019'; title = 't'; severity = 'low'; description = 'd'; whyItMatters = 'w'; remediation = 'Check the policy in the access console.'; subject = 'conditionalAccessPolicySet'; condition = [ordered]@{ fact = 'intune.present'; op = 'eq'; value = $true } }
            $rule = ConvertTo-QuorumRule $doc 'x.yaml'
            $errors = New-Object System.Collections.Generic.List[string]
            Test-QuorumRuleCondition $rule.Condition $rule.Parameters $errors 'condition' $script:QuorumConditionalAccessPolicySetFacts
            ($errors -join ' ') | Should -Match "unknown fact 'intune.present'"
        }
    }
}
