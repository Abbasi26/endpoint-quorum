Set-StrictMode -Version 1.0

$script:QuorumConditionalAccessPolicySetFacts = @(
    'caPolicySet.enforcingDeviceCodeBlockCount',
    'caPolicySet.reportOnlyDeviceCodeBlockCount',
    'caPolicySet.reportOnlyPolicies'
)

function New-QuorumConditionalAccessPolicySet {
    param($Policy)
    $enforcing = 0
    $reportOnly = New-Object System.Collections.Generic.List[object]
    foreach ($item in @($Policy)) {
        if ($null -eq $item -or -not (Test-QuorumUnrestrictedDeviceCodeBlock $item)) { continue }
        $state = ConvertTo-QuorumToken (Get-QuorumProperty $item 'state')
        if ($state -eq 'enabled') { $enforcing++; continue }
        if ($state -eq 'enabledforreportingbutnotenforced') {
            $id = [string](Get-QuorumProperty $item 'id')
            $name = [string](Get-QuorumProperty $item 'displayName')
            $reportOnly.Add([pscustomobject]@{ Id = $id; Text = ('{0} ({1})' -f $id, $name) })
        }
    }
    $reportText = @($reportOnly | Sort-Object Id | ForEach-Object { $_.Text }) -join '; '
    $facts = @{
        'caPolicySet.enforcingDeviceCodeBlockCount' = [int]$enforcing
        'caPolicySet.reportOnlyDeviceCodeBlockCount' = [int]$reportOnly.Count
        'caPolicySet.reportOnlyPolicies' = [string]$reportText
    }
    return New-QuorumEvalSubject -Subject 'conditionalAccessPolicySet' -Id 'conditionalAccessPolicySet:deviceCodeFlow' -Kind 'conditionalAccessPolicySet' -DisplayName 'Conditional Access device code flow' -Source 'Entra' -Facts $facts
}

function Test-QuorumUnrestrictedDeviceCodeBlock {
    param($Policy)
    $conditions = Get-QuorumProperty $Policy 'conditions'
    $users = Get-QuorumProperty $conditions 'users'
    $apps = Get-QuorumProperty $conditions 'applications'
    $flows = Get-QuorumProperty $conditions 'authenticationFlows'
    $grant = Get-QuorumProperty $Policy 'grantControls'
    if (-not (Test-QuorumContainsToken (Get-QuorumProperty $users 'includeUsers') 'all')) { return $false }
    if (-not (Test-QuorumContainsToken (Get-QuorumProperty $apps 'includeApplications') 'all')) { return $false }
    if (-not (Test-QuorumContainsToken (Get-QuorumProperty $flows 'transferMethods') 'devicecodeflow')) { return $false }
    if (-not (Test-QuorumContainsToken (Get-QuorumProperty $grant 'builtInControls') 'block')) { return $false }
    if (-not (Test-QuorumObjectHasOnly $users @('includeUsers'))) { return $false }
    if (-not (Test-QuorumObjectHasOnly $apps @('includeApplications'))) { return $false }
    if (-not (Test-QuorumObjectHasOnly $flows @('transferMethods'))) { return $false }
    return (Test-QuorumObjectHasOnly $conditions @('users', 'applications', 'authenticationFlows'))
}

function Test-QuorumContainsToken {
    param($Value, [string]$Token)
    foreach ($item in @($Value)) {
        if ((ConvertTo-QuorumToken $item) -eq $Token) { return $true }
    }
    return $false
}

function Test-QuorumObjectHasOnly {
    param($Object, [string[]]$Allowed)
    if ($null -eq $Object) { return $false }
    foreach ($property in @($Object.PSObject.Properties)) {
        if ($property.Name -match '^@odata') { continue }
        if ($Allowed -contains $property.Name) { continue }
        if (-not (Test-QuorumEmptyValue $property.Value)) { return $false }
    }
    return $true
}

function Test-QuorumEmptyValue {
    param($Value)
    if ($null -eq $Value) { return $true }
    if ($Value -is [bool]) { return -not [bool]$Value }
    if ($Value -is [string]) { return [string]::IsNullOrWhiteSpace($Value) }
    if (Test-QuorumNumber $Value) { return ([double]$Value -eq 0) }
    if ($Value -is [System.Collections.IEnumerable]) {
        foreach ($item in $Value) {
            if (-not (Test-QuorumEmptyValue $item)) { return $false }
        }
        return $true
    }
    foreach ($property in @($Value.PSObject.Properties | Where-Object { $_.Name -notmatch '^@odata' })) {
        if (-not (Test-QuorumEmptyValue $property.Value)) { return $false }
    }
    return $true
}
