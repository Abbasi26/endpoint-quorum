Set-StrictMode -Version 1.0

$script:QuorumConditionalAccessPolicySetFacts = @(
    'caPolicySet.hasEnabledDeviceCodeBlock',
    'caPolicySet.reportOnlyDeviceCodeBlockCount',
    'caPolicySet.reportOnlyPolicies',
    'caPolicySet.reportOnlyState',
    'caPolicySet.assessment'
)

function Get-QuorumCaPropertyNames {
    param($Object)
    if ($Object -is [System.Collections.IDictionary]) { return @($Object.Keys) }
    return @($Object.PSObject.Properties | ForEach-Object { $_.Name })
}

function Test-QuorumCaObject {
    param($Value)
    return ($null -ne $Value -and -not ($Value -is [System.Array]) -and -not ($Value -is [string]) -and -not ($Value -is [ValueType]))
}

function Test-QuorumCaKeys {
    param($Object, [string[]]$Allowed)
    if (-not (Test-QuorumCaObject $Object)) { return $false }
    foreach ($name in @(Get-QuorumCaPropertyNames $Object)) {
        if ($Allowed -cnotcontains [string]$name) { return $false }
    }
    return $true
}

function Test-QuorumCaArray {
    param($Value, [string[]]$Exact, [string]$Contains)
    if (-not ($Value -is [System.Array])) { return $false }
    if ($Exact) {
        if ($Value.Count -ne $Exact.Count) { return $false }
        for ($i = 0; $i -lt $Exact.Count; $i++) {
            if ([string]::Compare([string]$Value[$i], $Exact[$i], [StringComparison]::OrdinalIgnoreCase) -ne 0) { return $false }
        }
    }
    if ($Contains) {
        foreach ($item in $Value) {
            if ([string]::Compare([string]$item, $Contains, [StringComparison]::OrdinalIgnoreCase) -eq 0) { return $true }
        }
        return $false
    }
    return $true
}

function Test-QuorumCaEmptyProperty {
    param($Object, [string]$Name, [switch]$ObjectValue)
    $prop = $Object.PSObject.Properties[$Name]
    if ($null -eq $prop -or $null -eq $prop.Value) { return $true }
    if ($ObjectValue) { return (Test-QuorumCaObject $prop.Value) -and @(Get-QuorumCaPropertyNames $prop.Value).Count -eq 0 }
    return ($prop.Value -is [System.Array]) -and $prop.Value.Count -eq 0
}

function Test-QuorumCaFilter {
    param($Value)
    if ($null -eq $Value) { return $true }
    if (-not (Test-QuorumCaKeys $Value @('mode', 'rule'))) { return $false }
    foreach ($name in @('mode', 'rule')) {
        $prop = $Value.PSObject.Properties[$name]
        if ($prop -and $null -ne $prop.Value -and (-not ($prop.Value -is [string]) -or [string]$prop.Value -ne '')) { return $false }
    }
    return $true
}

function Test-QuorumCaEmptyScopeObject {
    param($Value, [string[]]$Arrays, [string]$Filter)
    if ($null -eq $Value) { return $true }
    $allowed = @($Arrays)
    if ($Filter) { $allowed += $Filter }
    if (-not (Test-QuorumCaKeys $Value $allowed)) { return $false }
    foreach ($name in $Arrays) {
        if (-not (Test-QuorumCaEmptyProperty $Value $name)) { return $false }
    }
    if ($Filter) {
        $prop = $Value.PSObject.Properties[$Filter]
        if ($prop -and -not (Test-QuorumCaFilter $prop.Value)) { return $false }
    }
    return $true
}

function Test-QuorumGlobalDeviceCodeBlock {
    param($Policy)
    if (-not (Test-QuorumCaObject $Policy)) { return $false }
    $conditions = Get-QuorumProperty $Policy 'conditions'
    if (-not (Test-QuorumCaKeys $conditions @('users', 'applications', 'authenticationFlows', 'clientAppTypes', 'platforms', 'locations', 'devices', 'userRiskLevels', 'signInRiskLevels', 'servicePrincipalRiskLevels', 'insiderRiskLevels', 'clientApplications'))) { return $false }

    $users = Get-QuorumProperty $conditions 'users'
    if (-not (Test-QuorumCaKeys $users @('includeUsers', 'includeGroups', 'includeRoles', 'excludeUsers', 'excludeGroups', 'excludeRoles', 'includeGuestsOrExternalUsers', 'excludeGuestsOrExternalUsers'))) { return $false }
    if (-not (Test-QuorumCaArray $users.PSObject.Properties['includeUsers'].Value @('All'))) { return $false }
    foreach ($name in @('includeGroups', 'includeRoles', 'excludeUsers', 'excludeGroups', 'excludeRoles')) { if (-not (Test-QuorumCaEmptyProperty $users $name)) { return $false } }
    foreach ($name in @('includeGuestsOrExternalUsers', 'excludeGuestsOrExternalUsers')) { if (-not (Test-QuorumCaEmptyProperty $users $name -ObjectValue)) { return $false } }

    $apps = Get-QuorumProperty $conditions 'applications'
    if (-not (Test-QuorumCaKeys $apps @('includeApplications', 'excludeApplications', 'includeUserActions', 'includeAuthenticationContextClassReferences', 'applicationFilter'))) { return $false }
    if (-not (Test-QuorumCaArray $apps.PSObject.Properties['includeApplications'].Value @('All'))) { return $false }
    foreach ($name in @('excludeApplications', 'includeUserActions', 'includeAuthenticationContextClassReferences')) { if (-not (Test-QuorumCaEmptyProperty $apps $name)) { return $false } }
    $appFilter = $apps.PSObject.Properties['applicationFilter']
    if ($appFilter -and -not (Test-QuorumCaFilter $appFilter.Value)) { return $false }

    $flows = Get-QuorumProperty $conditions 'authenticationFlows'
    if (-not (Test-QuorumCaKeys $flows @('transferMethods')) -or -not (Test-QuorumCaArray $flows.PSObject.Properties['transferMethods'].Value @('deviceCodeFlow'))) { return $false }
    $grant = Get-QuorumProperty $Policy 'grantControls'
    if (-not (Test-QuorumCaObject $grant) -or -not (Test-QuorumCaArray $grant.PSObject.Properties['builtInControls'].Value $null 'block')) { return $false }

    $clientApps = $conditions.PSObject.Properties['clientAppTypes']
    if ($clientApps -and $null -ne $clientApps.Value -and -not ((Test-QuorumCaArray $clientApps.Value) -and ($clientApps.Value.Count -eq 0 -or (Test-QuorumCaArray $clientApps.Value @('all'))))) { return $false }
    foreach ($name in @('userRiskLevels', 'signInRiskLevels', 'servicePrincipalRiskLevels')) { if (-not (Test-QuorumCaEmptyProperty $conditions $name)) { return $false } }
    $insider = $conditions.PSObject.Properties['insiderRiskLevels']; if ($insider -and $null -ne $insider.Value) { return $false }
    if (-not (Test-QuorumCaEmptyScopeObject $(if ($conditions.PSObject.Properties['platforms']) { $conditions.platforms }) @('includePlatforms', 'excludePlatforms'))) { return $false }
    if (-not (Test-QuorumCaEmptyScopeObject $(if ($conditions.PSObject.Properties['locations']) { $conditions.locations }) @('includeLocations', 'excludeLocations'))) { return $false }
    if (-not (Test-QuorumCaEmptyScopeObject $(if ($conditions.PSObject.Properties['devices']) { $conditions.devices }) @('includeDevices', 'excludeDevices') 'deviceFilter')) { return $false }
    if (-not (Test-QuorumCaEmptyScopeObject $(if ($conditions.PSObject.Properties['clientApplications']) { $conditions.clientApplications }) @('includeServicePrincipals', 'excludeServicePrincipals') 'servicePrincipalFilter')) { return $false }
    return $true
}

function Get-QuorumConditionalAccessPolicyItems {
    param($Document, [string]$Path, [switch]$Combined)
    $message = 'Conditional Access policy export must contain a JSON array of non-empty policy objects'
    if ($null -eq $Document) { throw "$message; the provided value is null." }
    if ($Combined) {
        if (-not ($Document -is [System.Array])) { throw "$message directly in conditionalAccessPolicies." }
        $items = $Document
    }
    elseif ($Document -is [System.Array]) { $items = $Document }
    elseif (Test-QuorumCaObject $Document) {
        if ($Document.PSObject.Properties['@odata.nextLink']) { throw "$message without an @odata.nextLink pagination marker." }
        $value = $Document.PSObject.Properties['value']
        if (-not $value -or -not ($value.Value -is [System.Array])) { throw "$message or an API response with a value array." }
        $items = $value.Value
    }
    else { throw "$message or an API response with a value array." }
    foreach ($item in $items) {
        if (-not (Test-QuorumCaObject $item) -or @(Get-QuorumCaPropertyNames $item).Count -eq 0) { throw "$message." }
    }
    return ,([object[]]@($items))
}

function New-QuorumConditionalAccessPolicySet {
    param($Policy)
    $enabled = $false
    $reportOnly = New-Object System.Collections.Generic.List[object]
    $index = 0
    foreach ($item in @($Policy)) {
        if (Test-QuorumGlobalDeviceCodeBlock $item) {
            $state = ConvertTo-QuorumToken (Get-QuorumProperty $item 'state')
            if ($state -eq 'enabled') { $enabled = $true }
            elseif ($state -eq 'enabledforreportingbutnotenforced') {
                $reportOnly.Add([pscustomobject]@{ id = $(Get-QuorumProperty $item 'id'); displayName = $(Get-QuorumProperty $item 'displayName'); state = 'enabledForReportingButNotEnforced'; index = $index })
            }
        }
        $index++
    }
    $sorted = @($reportOnly.ToArray())
    for ($i = 1; $i -lt $sorted.Count; $i++) {
        $current = $sorted[$i]; $j = $i - 1
        while ($j -ge 0) {
            $cmp = [string]::Compare([string]$sorted[$j].id, [string]$current.id, [StringComparison]::Ordinal)
            if ($cmp -eq 0) { $cmp = [string]::Compare([string]$sorted[$j].displayName, [string]$current.displayName, [StringComparison]::Ordinal) }
            if ($cmp -lt 0 -or ($cmp -eq 0 -and $sorted[$j].index -lt $current.index)) { break }
            $sorted[$j + 1] = $sorted[$j]; $j--
        }
        $sorted[$j + 1] = $current
    }
    $projected = @($sorted | ForEach-Object { [ordered]@{ id = $_.id; displayName = $_.displayName; state = $_.state } })
    $facts = @{
        'caPolicySet.hasEnabledDeviceCodeBlock' = $enabled
        'caPolicySet.reportOnlyDeviceCodeBlockCount' = $projected.Count
        'caPolicySet.reportOnlyPolicies' = $projected
        'caPolicySet.reportOnlyState' = $(if ($projected.Count -gt 0) { 'enabledForReportingButNotEnforced' } else { $null })
        'caPolicySet.assessment' = 'Conservative signal from the provided export; effective enforcement is not simulated.'
    }
    return New-QuorumEvalSubject -Subject 'conditionalAccessPolicySet' -Id 'conditionalAccessPolicySet' -Kind 'conditionalAccessPolicySet' -DisplayName 'Conditional Access policy set' -Source 'Entra Conditional Access policies' -Facts $facts
}
