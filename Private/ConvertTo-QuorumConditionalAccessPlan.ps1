Set-StrictMode -Version 1.0

# Conditional Access policy plans (Microsoft Graph beta only; preview).
# Rules with subject: conditionalAccessPlan evaluate these objects.
# Live collection does not read plans.

$script:QuorumConditionalAccessPlanFacts = @(
    'plan.displayName', 'plan.description', 'plan.ownerCount', 'plan.hasOwners',
    'plan.tagCount', 'plan.version', 'plan.templateId',
    'plan.ruleCount', 'plan.enforcingRuleCount', 'plan.reportOnlyRuleCount',
    'plan.disabledRuleCount', 'plan.hasEnforcingRule', 'plan.hasSharedConditions',
    'plan.rulesExpanded'
)

function ConvertTo-QuorumConditionalAccessPlan {
    param($Plan)
    $items = New-Object System.Collections.Generic.List[object]
    foreach ($raw in @($Plan)) {
        if ($null -eq $raw) { continue }
        $items.Add((New-QuorumConditionalAccessPlan $raw))
    }
    return $items.ToArray()
}

function New-QuorumConditionalAccessPlan {
    param($Raw)
    $id = ''
    $rawId = Get-QuorumProperty $Raw 'id'
    if ($null -ne $rawId) { $id = [string]$rawId }
    $name = $id
    $display = Get-QuorumProperty $Raw 'displayName'
    if ($null -ne $display) { $name = [string]$display }

    $ownersPresent = $false
    $ownerCount = $null
    if ($null -ne $Raw -and $Raw.PSObject.Properties['owners']) {
        $ownersPresent = $true
        $ownerCount = Get-QuorumItemCount $Raw.owners
        if ($null -eq $ownerCount) { $ownerCount = 0 }
    }

    $tagCount = $null
    if ($null -ne $Raw -and $Raw.PSObject.Properties['tags']) {
        $tagCount = Get-QuorumItemCount $Raw.tags
        if ($null -eq $tagCount) { $tagCount = 0 }
    }

    $version = Get-QuorumProperty $Raw 'version'
    $templateId = Get-QuorumProperty $Raw 'templateId'
    $description = Get-QuorumProperty $Raw 'description'

    $hasShared = $false
    $shared = Get-QuorumProperty $Raw 'sharedConditions'
    if ($null -ne $shared) {
        $props = @($shared.PSObject.Properties | Where-Object { $_.Name -notmatch '^@odata' })
        if ($props.Count -gt 0) { $hasShared = $true }
    }

    $rulesExpanded = $false
    $ruleCount = $null
    $enforcing = $null
    $reportOnly = $null
    $disabled = $null
    # Graph may return an expanded rule collection with its own continuation.
    # Never conclude that no rule enforces a plan from an incomplete export.
    $rulesNextLink = Get-QuorumProperty $Raw 'rules@odata.nextLink'
    if ($null -ne $rulesNextLink -and ($rulesNextLink -isnot [string] -or -not [string]::IsNullOrWhiteSpace($rulesNextLink))) {
        throw 'Conditional Access plan has incomplete or invalid rules@odata.nextLink metadata. Inline all rule pages as one rules array before importing.'
    }
    if ($null -ne $Raw -and $Raw.PSObject.Properties['rules']) {
        if ($Raw.rules -isnot [System.Array]) { throw 'Conditional Access plan rules must be a JSON array.' }
        Assert-QuorumExportItems -Items $Raw.rules -Location 'Conditional Access plan rules'
        $rulesCountProperty = $Raw.PSObject.Properties['rules@odata.count']
        if ($null -ne $rulesCountProperty) {
            $declaredCount = $rulesCountProperty.Value
            if (-not (Test-QuorumNumber $declaredCount) -or $declaredCount -ne $Raw.rules.Count) {
                throw 'Conditional Access plan rules@odata.count is invalid or does not match the inline rules array. Export every rule before importing.'
            }
        }
        $rulesExpanded = $true
        $enforcing = 0
        $reportOnly = 0
        $disabled = 0
        $n = 0
        foreach ($rule in @($Raw.rules)) {
            if ($null -eq $rule) { continue }
            $n++
            $state = ConvertTo-QuorumToken (Get-QuorumProperty $rule 'state')
            if ($state -eq 'enabled') { $enforcing++ }
            elseif ($state -eq 'enabledforreportingbutnotenforced') { $reportOnly++ }
            elseif ($state -eq 'disabled') { $disabled++ }
            else { throw 'Conditional Access plan rule state is missing or unsupported. Export all rules with their documented state values.' }
        }
        $ruleCount = $n
    }
    else {
        $odataCount = Get-QuorumProperty $Raw 'rules@odata.count'
        if ($null -ne $odataCount -and (Test-QuorumNumber $odataCount)) {
            $ruleCount = [int][double]$odataCount
        }
    }

    $hasEnforcing = $null
    if ($rulesExpanded) { $hasEnforcing = ($enforcing -gt 0) }
    elseif ($null -ne $ruleCount -and $ruleCount -eq 0) { $hasEnforcing = $false }

    $hasOwners = $null
    if ($ownersPresent) { $hasOwners = ($ownerCount -gt 0) }

    $facts = @{
        'plan.displayName'         = $name
        'plan.description'         = $(if ($null -ne $description) { [string]$description } else { $null })
        'plan.ownerCount'          = $ownerCount
        'plan.hasOwners'           = $hasOwners
        'plan.tagCount'            = $tagCount
        'plan.version'             = $version
        'plan.templateId'          = $(if ($null -ne $templateId) { [string]$templateId } else { $null })
        'plan.ruleCount'           = $ruleCount
        'plan.enforcingRuleCount'  = $enforcing
        'plan.reportOnlyRuleCount' = $reportOnly
        'plan.disabledRuleCount'   = $disabled
        'plan.hasEnforcingRule'    = $hasEnforcing
        'plan.hasSharedConditions' = $hasShared
        'plan.rulesExpanded'       = $rulesExpanded
    }
    return New-QuorumEvalSubject -Subject 'conditionalAccessPlan' -Id ('plan:{0}' -f $id) -Kind 'conditionalAccessPlan' -DisplayName $name -Source 'Entra' -Facts $facts
}
