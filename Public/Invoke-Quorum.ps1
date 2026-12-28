Set-StrictMode -Version 1.0

function Invoke-Quorum {
    <#
    .SYNOPSIS
        Compare Intune, Entra ID, and Defender for Endpoint and report the contradictions.

    .DESCRIPTION
        Quorum reads device state from each source, matches records, and evaluates the YAML
        rules in the rules directory. It writes an HTML report, a Markdown summary, and
        CSV and JSON findings. Nothing is sent anywhere except the read calls you ask for,
        and -Demo does not touch the network at all.

        Live collection is read-only. Delegated sign-in uses the device-code flow so it
        works in PowerShell 7 on Windows, macOS, and Linux. Certificate sign-in uses an
        application registration and a client-credentials JWT.

    .PARAMETER Demo
        Run offline against the bundled synthetic inventory.

    .PARAMETER Redact
        Pseudonymize hostnames, user names, UPNs, and IP addresses consistently inside
        this run. A reversal map is written next to the report. Do not share the map.

    .PARAMETER TenantId
        Entra tenant id or verified domain for a live collection.

    .PARAMETER ClientId
        Application (client) id of the app registration that holds only the read permissions.

    .PARAMETER CertificateThumbprint
        Windows certificate-store thumbprint for app-only sign-in.

    .PARAMETER CertificatePath
        Path to a PFX certificate for app-only sign-in. Use this on macOS and Linux.

    .PARAMETER CertificatePassword
        Password for the PFX, as a SecureString.

    .PARAMETER OutputPath
        Directory for the report files. Defaults to .\quorum-out.

    .PARAMETER RulesPath
        A rules directory or a single YAML file. Defaults to the module rules directory.

    .PARAMETER DemoDataPath
        Alternate synthetic inventory. Used by tests. Ignored unless -Demo is set.

    .PARAMETER InventoryPath
        Evaluate an exported inventory offline. Same shape as data/demo-inventory.json:
        an object with intune, entra, and defender arrays of raw API objects, optional
        groups, administrativeUnits, conditionalAccessPlans, conditionalAccessPolicies,
        lifecyclePolicies, and agentIdentities arrays, and an optional asOf timestamp.
        No sign-in, no network.

    .PARAMETER IntunePath
        Offline Intune export: a JSON file with the managedDevices objects, either as an
        array or as a Graph response page with a value property. Can be combined with
        -EntraPath and -DefenderPath; a source you leave out is reported as not collected.

    .PARAMETER EntraPath
        Offline Entra ID devices export (array or Graph page with value).

    .PARAMETER DefenderPath
        Offline Defender for Endpoint machines export (array or API page with value).

    .PARAMETER GroupPath
        Offline Entra groups export (array or Graph page with value), for example from
        GET /v1.0/groups?$select=id,displayName,groupTypes,membershipRule,membershipRuleProcessingState.
        Rules with subject: directoryObject (such as Q013) evaluate these objects.

    .PARAMETER AdministrativeUnitPath
        Offline Entra administrative units export (array or Graph page with value), for example from
        GET /v1.0/directory/administrativeUnits?$select=id,displayName,membershipType,membershipRule,membershipRuleProcessingState.

    .PARAMETER ConditionalAccessPlanPath
        Offline Conditional Access policy plans export (array or Graph page with value), for example from
        GET https://graph.microsoft.com/beta/identity/conditionalAccess/plans with each plan's rules
        inlined (GET .../plans/{id}/rules). This API is documented in Graph beta only; policy plans
        are a preview feature. Rules with subject: conditionalAccessPlan (such as Q014 and Q015)
        evaluate these objects. Live collection does not read plans.

    .PARAMETER ConditionalAccessPolicyPath
        Offline standalone Conditional Access policies export (array or Graph page with value),
        from GET https://graph.microsoft.com/v1.0/identity/conditionalAccess/policies.
        Include conditions and grantControls. Live collection does not read policies.

    .PARAMETER LifecyclePolicyPath
        Offline Entra lifecycle policies export (array or Graph page with value), for example from
        GET https://graph.microsoft.com/v1.0/identityGovernance/lifecycleWorkflows/lifecyclePolicies.
        Agent identity policies have @odata.type agentIdentityLifecyclePolicy. Guest policies are
        ignored. Rules with subject: lifecyclePolicySet (such as Q016) evaluate the set.

    .PARAMETER AgentIdentityPath
        Offline Entra Agent ID identities export (array or Graph page with value), for example from
        GET https://graph.microsoft.com/v1.0/servicePrincipals/microsoft.graph.agentIdentity?$expand=sponsors,owners,lifecycle.
        Include lifecycle.effectiveGoverningPolicy when you can. Rules with subject: agentIdentity
        (such as Q017 and Q018) evaluate these objects. Live collection does not read agent identities.

    .PARAMETER BaselinePath
        Path to a Quorum-Findings.json from a previous run. When provided, the current run is
        compared against the baseline and three finding sets are reported:
        New (present now, absent in baseline), Resolved (present in baseline, absent now),
        and Unchanged (present in both). The HTML report shows counters and a filter for current findings.
        The Markdown summary includes the three counters. The JSON output adds a
        meta.comparison object with the three arrays of finding keys and counts.
        -FailOnSeverity and HighestSeverity continue to operate on the full current finding set.

    .PARAMETER AsOf
        Reference time for ages in an offline import. Defaults to the inventory asOf,
        or the current UTC time.

    .PARAMETER FailOnSeverity
        After the report is written, throw if any finding is at this severity or worse
        (critical, high, medium, low, info). Use it in scheduled tasks and pipelines.

    .PARAMETER FailOnCount
        After the report is written, throw if the number of findings reaches this threshold.
        With -FailOnSeverity: counts only findings at that severity or worse.
        Without -FailOnSeverity: counts all findings.
        Use it in scheduled tasks and pipelines. Named binding recommended.

    .PARAMETER Format
        All (default) writes HTML, Markdown, CSV, and JSON. Json writes only the JSON
        report, plus the same private reversal map if -Redact is specified.
        Existing files in the output directory are not removed. Use a fresh directory
        for Json with -Redact if a prior set of redacted reports is already there.

    .PARAMETER GraphBaseUri
        Microsoft Graph base URI, including the version. Default: https://graph.microsoft.com/v1.0

    .PARAMETER DefenderBaseUri
        Defender for Endpoint API host. Default: https://api.security.microsoft.com

    .PARAMETER AuthorityHost
        Entra token authority host. Default: https://login.microsoftonline.com

    .EXAMPLE
        Import-Module ./Quorum.psd1
        Invoke-Quorum -Demo

        Writes quorum-out\Quorum-Report.html from fictional devices.

    .EXAMPLE
        Invoke-Quorum -IntunePath .\managedDevices.json -EntraPath .\devices.json -DefenderPath .\machines.json -Redact

        Evaluates exports you already have (for example from Graph Explorer) without an app registration.

    .EXAMPLE
        Invoke-Quorum -Demo -FailOnSeverity high

        Writes the report, then throws because the demo has high findings.

    .EXAMPLE
        Invoke-Quorum -TenantId 00000000-0000-0000-0000-000000000000 -ClientId 11111111-1111-1111-1111-111111111111

        Signs in with two device codes (Graph, then Defender) and writes a live report.

    .EXAMPLE
        $secret = Read-Host -AsSecureString -Prompt 'PFX password'
        Invoke-Quorum -TenantId contoso.onmicrosoft.com -ClientId 11111111-1111-1111-1111-111111111111 -CertificatePath .\quorum.pfx -CertificatePassword $secret -Redact
    #>
    [CmdletBinding()]
    param(
        [switch]$Demo,
        [switch]$Redact,
        [string]$TenantId,
        [string]$ClientId,
        [string]$CertificateThumbprint,
        [string]$CertificatePath,
        [securestring]$CertificatePassword,
        [string]$OutputPath,
        [string]$RulesPath,
        [string]$DemoDataPath,
        [string]$InventoryPath,
        [string]$IntunePath,
        [string]$EntraPath,
        [string]$DefenderPath,
        [string]$GroupPath,
        [string]$AdministrativeUnitPath,
        [string]$ConditionalAccessPlanPath,
        [string]$ConditionalAccessPolicyPath,
        [string]$LifecyclePolicyPath,
        [string]$AgentIdentityPath,
        [Nullable[datetime]]$AsOf,
        [ValidateSet('critical', 'high', 'medium', 'low', 'info')]
        [string]$FailOnSeverity,
        [ValidateRange(1, 2147483647)]
        [int]$FailOnCount,
        [string]$GraphBaseUri = 'https://graph.microsoft.com/v1.0',
        [string]$DefenderBaseUri = 'https://api.security.microsoft.com',
        [string]$AuthorityHost = 'https://login.microsoftonline.com',
        [string]$BaselinePath,
        [ValidateSet('All', 'Json')]
        [string]$Format = 'All'
    )

    $ErrorActionPreference = 'Stop'
    if ($CertificatePath) { $CertificatePath = Resolve-QuorumPath -Path $CertificatePath }
    if ($OutputPath) { $OutputPath = Resolve-QuorumPath -Path $OutputPath }
    if ($RulesPath) { $RulesPath = Resolve-QuorumPath -Path $RulesPath }
    if ($DemoDataPath) { $DemoDataPath = Resolve-QuorumPath -Path $DemoDataPath }
    if ($InventoryPath) { $InventoryPath = Resolve-QuorumPath -Path $InventoryPath }
    if ($IntunePath) { $IntunePath = Resolve-QuorumPath -Path $IntunePath }
    if ($EntraPath) { $EntraPath = Resolve-QuorumPath -Path $EntraPath }
    if ($DefenderPath) { $DefenderPath = Resolve-QuorumPath -Path $DefenderPath }
    if ($GroupPath) { $GroupPath = Resolve-QuorumPath -Path $GroupPath }
    if ($AdministrativeUnitPath) { $AdministrativeUnitPath = Resolve-QuorumPath -Path $AdministrativeUnitPath }
    if ($ConditionalAccessPlanPath) { $ConditionalAccessPlanPath = Resolve-QuorumPath -Path $ConditionalAccessPlanPath }
    if ($ConditionalAccessPolicyPath) { $ConditionalAccessPolicyPath = Resolve-QuorumPath -Path $ConditionalAccessPolicyPath }
    if ($LifecyclePolicyPath) { $LifecyclePolicyPath = Resolve-QuorumPath -Path $LifecyclePolicyPath }
    if ($AgentIdentityPath) { $AgentIdentityPath = Resolve-QuorumPath -Path $AgentIdentityPath }
    if ($BaselinePath) { $BaselinePath = Resolve-QuorumPath -Path $BaselinePath }

    $individualSourcePaths = [bool]($IntunePath -or $EntraPath -or $DefenderPath -or $GroupPath -or $AdministrativeUnitPath -or $ConditionalAccessPlanPath -or $LifecyclePolicyPath -or $AgentIdentityPath)
    $sourcePaths = [bool]($individualSourcePaths -or $ConditionalAccessPolicyPath)
    $import = [bool]($InventoryPath -or $sourcePaths)
    if ($InventoryPath -and $individualSourcePaths) {
        throw 'Use -InventoryPath or the per-source path parameters, not both.'
    }
    if ($Demo -and $TenantId) { throw '-Demo cannot be combined with -TenantId.' }
    $modeCount = @($Demo.IsPresent, [bool]$TenantId, $import) | Where-Object { $_ }
    if (@($modeCount).Count -gt 1) { throw 'Choose one of -Demo, an offline import (-InventoryPath or -IntunePath/-EntraPath/-DefenderPath), or -TenantId.' }
    if (-not $Demo -and -not $TenantId -and -not $import) {
        throw 'Specify -Demo for the offline sample, -InventoryPath or -IntunePath/-EntraPath/-DefenderPath for exported files, or -TenantId and -ClientId for a live read-only collection.'
    }
    if ($TenantId -and -not $ClientId) { throw '-ClientId is required for a live collection.' }
    if ($CertificateThumbprint -and $CertificatePath) {
        throw 'Use either -CertificateThumbprint or -CertificatePath, not both.'
    }

    # Load and validate BaselinePath if provided
    $baselineFindings = $null
    if ($BaselinePath) {
        if (-not (Test-Path -LiteralPath $BaselinePath -PathType Leaf)) {
            throw "Baseline file not found: $BaselinePath"
        }
        $baselineText = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $BaselinePath).ProviderPath)
        try { $baselineDoc = ConvertFrom-Json -InputObject $baselineText }
        catch { throw "Baseline file $BaselinePath is not valid JSON: $(Get-QuorumErrorMessage $_)" }
        if ($baselineDoc -isnot [pscustomobject] -or -not $baselineDoc.PSObject.Properties['findings'] -or
            $baselineDoc.findings -isnot [System.Array]) {
            throw "Baseline file $BaselinePath does not contain a 'findings' array."
        }
        for ($baselineIndex = 0; $baselineIndex -lt $baselineDoc.findings.Count; $baselineIndex++) {
            $entry = $baselineDoc.findings[$baselineIndex]
            $ordinal = $baselineIndex + 1
            if ($entry -isnot [pscustomobject] -or -not $entry.PSObject.Properties['ruleId'] -or
                $entry.ruleId -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.ruleId)) {
                throw "Baseline file $BaselinePath finding #${ordinal} must have a non-empty string ruleId."
            }
            if (-not $entry.PSObject.Properties['quorumIds'] -or $entry.quorumIds -isnot [System.Array]) {
                throw "Baseline file $BaselinePath finding #${ordinal} must have a quorumIds array."
            }
            foreach ($id in $entry.quorumIds) {
                if ($id -isnot [string] -or [string]::IsNullOrWhiteSpace($id)) {
                    throw "Baseline file $BaselinePath finding #${ordinal} has a quorumIds entry that is not a non-empty string."
                }
            }
        }
        $baselineFindings = @($baselineDoc.findings)
    }

    if (-not $OutputPath) {
        $OutputPath = [System.IO.Path]::Combine([string](Get-Location), 'quorum-out')
    }
    if (-not $RulesPath) {
        $RulesPath = Join-QuorumPath $script:QuorumModuleRoot 'rules'
    }
    $rules = Import-QuorumRule -Path $RulesPath
    $mode = 'Live'
    $tenantLabel = $TenantId
    $asOfOverride = $AsOf
    $asOf = [datetime]::UtcNow
    if ($null -ne $asOfOverride) { $asOf = ([datetime]$asOfOverride).ToUniversalTime() }
    $collectors = @()
    $directoryObjects = @()
    $haveDirectory = $false
    $caPlans = @()
    $caPolicyItems = @()
    $caPolicySets = @()
    $lifecyclePolicies = @()
    $lifecyclePolicySets = @()
    $agentIdentities = @()
    $havePlans = $false
    $haveCaPolicies = $false
    $haveLifecyclePolicies = $false
    $haveAgents = $false

    if ($Demo) {
        $mode = 'Demo'
        $tenantLabel = 'Quorum demo (synthetic)'
        if (-not $DemoDataPath) {
            $DemoDataPath = Join-QuorumPath $script:QuorumModuleRoot 'data' 'demo-inventory.json'
        }
        if (-not (Test-Path -LiteralPath $DemoDataPath)) { throw "Demo inventory not found: $DemoDataPath" }
        $inventory = [System.IO.File]::ReadAllText($DemoDataPath) | ConvertFrom-Json
        $parsedAsOf = ConvertTo-QuorumDate $inventory.asOf
        if ($null -eq $parsedAsOf) { throw 'Demo inventory is missing a valid asOf timestamp.' }
        if ($null -eq $asOfOverride) { $asOf = $parsedAsOf }
        if ($inventory.tenantLabel) { $tenantLabel = [string]$inventory.tenantLabel }
        $intune = @(ConvertTo-QuorumIntuneRecord -Item $inventory.intune)
        $entra = @(ConvertTo-QuorumEntraRecord -Item $inventory.entra)
        $defender = @(ConvertTo-QuorumDefenderRecord -Item $inventory.defender)
        if ($inventory.PSObject.Properties['groups'] -or $inventory.PSObject.Properties['administrativeUnits']) {
            $haveDirectory = $true
            $directoryObjects = @(ConvertTo-QuorumDirectoryObject -Group $(if ($inventory.PSObject.Properties['groups']) { $inventory.groups }) -AdministrativeUnit $(if ($inventory.PSObject.Properties['administrativeUnits']) { $inventory.administrativeUnits }))
        }
        $gov = Read-QuorumGovernanceInventory -Inventory $inventory -AsOf $asOf
        $caPlans = $gov.Plans
        $caPolicyItems = $gov.CaPolicies
        $caPolicySets = $gov.CaPolicySets
        $lifecyclePolicies = $gov.Policies
        $lifecyclePolicySets = $gov.PolicySets
        $agentIdentities = $gov.Agents
        $havePlans = $gov.HavePlans
        $haveCaPolicies = $gov.HaveCaPolicies
        $haveLifecyclePolicies = $gov.HavePolicies
        $haveAgents = $gov.HaveAgents
        $collectors = @(
            [pscustomobject]@{ Source = 'Intune'; Records = $intune; Error = $null }
            [pscustomobject]@{ Source = 'Entra'; Records = $entra; Error = $null }
            [pscustomobject]@{ Source = 'Defender'; Records = $defender; Error = $null }
        )
    }
    elseif ($import) {
        $mode = 'Import'
        $tenantLabel = 'Offline import'
        $intuneItems = $null; $entraItems = $null; $defenderItems = $null
        $haveIntune = $false; $haveEntra = $false; $haveDefender = $false
        if ($InventoryPath) {
            $inventory = Read-QuorumExportFile -Path $InventoryPath
            if ($null -eq $inventory -or ($inventory -is [System.Array])) {
                throw "Inventory file $InventoryPath must be an object."
            }
            $hasDeviceSource = $inventory.PSObject.Properties['intune'] -or $inventory.PSObject.Properties['entra'] -or $inventory.PSObject.Properties['defender']
            $hasPolicySource = $null -ne $inventory.PSObject.Properties['conditionalAccessPolicies']
            if (-not $hasDeviceSource -and -not $hasPolicySource) {
                throw "Inventory file $InventoryPath needs intune, entra, or defender arrays, or a conditionalAccessPolicies array."
            }
            foreach ($sourceName in @(
                'intune', 'entra', 'defender', 'groups', 'administrativeUnits',
                'conditionalAccessPlans', 'conditionalAccessPolicies', 'lifecyclePolicies', 'agentIdentities'
            )) {
                $sourceProperty = $inventory.PSObject.Properties[$sourceName]
                if ($null -ne $sourceProperty -and -not ($sourceProperty.Value -is [System.Array])) {
                    throw "Inventory file $InventoryPath property $sourceName must be an array."
                }
                if ($null -ne $sourceProperty) {
                    Assert-QuorumExportItems -Items $sourceProperty.Value -Location "Inventory file $InventoryPath property $sourceName"
                }
            }
            if ($ConditionalAccessPolicyPath -and $hasPolicySource) {
                throw 'conditionalAccessPolicies was provided in both -InventoryPath and -ConditionalAccessPolicyPath.'
            }
            if ($inventory.PSObject.Properties['asOf']) {
                # An explicitly supplied invalid reference time is not the same
                # as an omitted one. Never silently age an old export against now.
                if ($inventory.asOf -isnot [string] -and $inventory.asOf -isnot [datetime]) {
                    throw "Inventory file $InventoryPath has an invalid asOf timestamp."
                }
                $parsedAsOf = ConvertTo-QuorumDate $inventory.asOf
                if ($null -eq $parsedAsOf) { throw "Inventory file $InventoryPath has an invalid asOf timestamp." }
                if ($null -eq $asOfOverride) { $asOf = $parsedAsOf }
            }
            if ($inventory.PSObject.Properties['tenantLabel'] -and $inventory.tenantLabel) { $tenantLabel = [string]$inventory.tenantLabel }
            if ($inventory.PSObject.Properties['intune']) { $haveIntune = $true; $intuneItems = $inventory.intune }
            if ($inventory.PSObject.Properties['entra']) { $haveEntra = $true; $entraItems = $inventory.entra }
            if ($inventory.PSObject.Properties['defender']) { $haveDefender = $true; $defenderItems = $inventory.defender }
            if ($inventory.PSObject.Properties['groups'] -or $inventory.PSObject.Properties['administrativeUnits']) {
                $haveDirectory = $true
                $directoryObjects = @(ConvertTo-QuorumDirectoryObject -Group $(if ($inventory.PSObject.Properties['groups']) { $inventory.groups }) -AdministrativeUnit $(if ($inventory.PSObject.Properties['administrativeUnits']) { $inventory.administrativeUnits }))
            }
            $gov = Read-QuorumGovernanceInventory -Inventory $inventory -AsOf $asOf
            $caPlans = $gov.Plans
            $caPolicyItems = $gov.CaPolicies
            $caPolicySets = $gov.CaPolicySets
            $lifecyclePolicies = $gov.Policies
            $lifecyclePolicySets = $gov.PolicySets
            $agentIdentities = $gov.Agents
            $havePlans = $gov.HavePlans
            $haveCaPolicies = $gov.HaveCaPolicies
            $haveLifecyclePolicies = $gov.HavePolicies
            $haveAgents = $gov.HaveAgents
        }
        else {
            if ($IntunePath) { $haveIntune = $true; $intuneItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $IntunePath) $IntunePath }
            if ($EntraPath) { $haveEntra = $true; $entraItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $EntraPath) $EntraPath }
            if ($DefenderPath) { $haveDefender = $true; $defenderItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $DefenderPath) $DefenderPath }
            if ($GroupPath -or $AdministrativeUnitPath) {
                $haveDirectory = $true
                $groupItems = $null; $unitItems = $null
                if ($GroupPath) { $groupItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $GroupPath) $GroupPath }
                if ($AdministrativeUnitPath) { $unitItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $AdministrativeUnitPath) $AdministrativeUnitPath }
                $directoryObjects = @(ConvertTo-QuorumDirectoryObject -Group $groupItems -AdministrativeUnit $unitItems)
            }
            if ($ConditionalAccessPlanPath) {
                $havePlans = $true
                $planItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $ConditionalAccessPlanPath) $ConditionalAccessPlanPath
                $caPlans = @(ConvertTo-QuorumConditionalAccessPlan -Plan $planItems)
            }
            if ($LifecyclePolicyPath) {
                $haveLifecyclePolicies = $true
                $policyItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $LifecyclePolicyPath) $LifecyclePolicyPath
                $policyPack = New-QuorumLifecyclePolicySet -Policy $policyItems
                $lifecyclePolicies = @($policyPack.Policies)
                $lifecyclePolicySets = @($policyPack.Set)
            }
            if ($AgentIdentityPath) {
                $haveAgents = $true
                $agentItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $AgentIdentityPath) $AgentIdentityPath
                $agentIdentities = @(ConvertTo-QuorumAgentIdentity -Identity $agentItems -AsOf $asOf)
            }
        }
        if ($ConditionalAccessPolicyPath) {
            $haveCaPolicies = $true
            $caPolicyItems = Get-QuorumExportItems (Read-QuorumExportFile -Path $ConditionalAccessPolicyPath) $ConditionalAccessPolicyPath
            $caPolicySets = @(New-QuorumConditionalAccessPolicySet -Policy $caPolicyItems)
        }
        $notCollected = 'Not provided in this offline import.'
        $collectors = @(
            [pscustomobject]@{ Source = 'Intune'; Records = $(if ($haveIntune) { @(ConvertTo-QuorumIntuneRecord -Item $intuneItems) } else { @() }); Error = $(if ($haveIntune) { $null } else { $notCollected }) }
            [pscustomobject]@{ Source = 'Entra'; Records = $(if ($haveEntra) { @(ConvertTo-QuorumEntraRecord -Item $entraItems) } else { @() }); Error = $(if ($haveEntra) { $null } else { $notCollected }) }
            [pscustomobject]@{ Source = 'Defender'; Records = $(if ($haveDefender) { @(ConvertTo-QuorumDefenderRecord -Item $defenderItems) } else { @() }); Error = $(if ($haveDefender) { $null } else { $notCollected }) }
        )
    }
    else {
        $token = Get-QuorumAccessToken -TenantId $TenantId -ClientId $ClientId -CertificateThumbprint $CertificateThumbprint -CertificatePath $CertificatePath -CertificatePassword $CertificatePassword -AuthorityHost $AuthorityHost
        $graphToken = [string]$token.Graph
        $defenderToken = [string]$token.Defender
        $graphUri = $GraphBaseUri
        $defenderUri = $DefenderBaseUri
        $collectors = @(
            (Invoke-QuorumCollector -Name 'Intune' -Action { Get-QuorumIntuneDevice -AccessToken $graphToken -BaseUri $graphUri }.GetNewClosure())
            (Invoke-QuorumCollector -Name 'Entra' -Action { Get-QuorumEntraDevice -AccessToken $graphToken -BaseUri $graphUri }.GetNewClosure())
            (Invoke-QuorumCollector -Name 'Defender' -Action { Get-QuorumDefenderMachine -AccessToken $defenderToken -BaseUri $defenderUri }.GetNewClosure())
        )
    }

    $records = New-Object System.Collections.Generic.List[object]
    $failed = 0
    foreach ($collector in $collectors) {
        if ($collector.Error) { $failed++ }
        foreach ($record in @($collector.Records)) {
            if ($null -ne $record) { $records.Add($record) }
        }
    }

    $devices = Merge-QuorumDevice -Record $records.ToArray()
    $findings = Invoke-QuorumRule -Device $devices -Rule $rules -AsOf $asOf -DirectoryObject $directoryObjects -ConditionalAccessPlan $caPlans -ConditionalAccessPolicySet $caPolicySets -LifecyclePolicy $lifecyclePolicies -LifecyclePolicySet $lifecyclePolicySets -AgentIdentity $agentIdentities
    if ($haveDirectory) {
        $collectors = @($collectors) + @([pscustomobject]@{ Source = 'Entra groups and AUs'; Records = @($directoryObjects); Error = $null })
    }
    if ($havePlans) {
        $collectors = @($collectors) + @([pscustomobject]@{ Source = 'Entra Conditional Access plans'; Records = @($caPlans); Error = $null })
    }
    if ($haveCaPolicies) {
        $collectors = @($collectors) + @([pscustomobject]@{ Source = 'Entra Conditional Access policies'; Records = @($caPolicyItems); Error = $null })
    }
    if ($haveLifecyclePolicies) {
        $collectors = @($collectors) + @([pscustomobject]@{ Source = 'Entra Agent ID lifecycle policies'; Records = @($lifecyclePolicies); Error = $null })
    }
    if ($haveAgents) {
        $collectors = @($collectors) + @([pscustomobject]@{ Source = 'Entra Agent ID identities'; Records = @($agentIdentities); Error = $null })
    }
    $model = New-QuorumViewModel -Device $devices -Finding $findings -Rule $rules -Collector $collectors -AsOf $asOf -Mode $mode -TenantLabel $tenantLabel -Redacted $Redact.IsPresent -BaselineFinding $baselineFindings
    $map = $null
    if ($Redact) {
        $policyNames = @($caPolicyItems | ForEach-Object { Get-QuorumProperty $_ 'displayName' } | Where-Object { $_ })
        $map = Protect-QuorumReport -Model $model -PolicyDisplayName $policyNames
    }
    $written = New-QuorumReport -Model $model -OutputPath $OutputPath -RedactionMap $map -Format $Format
    $primaryReport = if ($written.HtmlPath) { $written.HtmlPath } else { $written.JsonPath }
    $highest = $null
    foreach ($finding in @($model['findings'])) {
        $sev = [string]$finding['severity']
        if ($null -eq $highest -or (Get-QuorumSeverityRank $sev) -lt (Get-QuorumSeverityRank $highest)) { $highest = $sev }
    }

    if ($mode -eq 'Live' -and $failed -eq $collectors.Count) {
        throw "Every collector failed. A partial report was still written to $primaryReport."
    }

    Write-Host ("Quorum wrote {0} findings for {1} devices." -f $model['meta']['findingCount'], $model['meta']['deviceCount'])
    if ($written.HtmlPath) {
        Write-Host ("HTML report: {0}" -f $written.HtmlPath)
    }
    else {
        Write-Host ("JSON report: {0}" -f $written.JsonPath)
    }

    $result = [pscustomobject]@{
        PSTypeName       = 'Quorum.Result'
        Mode             = $mode
        DeviceCount      = [int]$model['meta']['deviceCount']
        FindingCount     = [int]$model['meta']['findingCount']
        OutputPath       = $OutputPath
        HtmlPath         = $written.HtmlPath
        MarkdownPath     = $written.MarkdownPath
        CsvPath          = $written.CsvPath
        JsonPath         = $written.JsonPath
        RedactionMapPath = $written.RedactionMapPath
        CollectorStatus  = @($model['collectors'])
        Findings         = @($model['findings'])
        Devices          = @($model['devices'])
        HighestSeverity  = $highest
    }
    if ($FailOnSeverity -and -not $FailOnCount) {
        $limit = Get-QuorumSeverityRank $FailOnSeverity
        $over = @($model['findings'] | Where-Object { (Get-QuorumSeverityRank ([string]$_['severity'])) -le $limit })
        if ($over.Count -gt 0) {
            throw ("Quorum found {0} finding(s) at severity {1} or worse. The report was written to {2}." -f $over.Count, $FailOnSeverity, $primaryReport)
        }
    }

    if ($FailOnCount) {
        if ($FailOnSeverity) {
            $severityLimit = Get-QuorumSeverityRank $FailOnSeverity
            $over = @($model['findings'] | Where-Object { (Get-QuorumSeverityRank ([string]$_['severity'])) -le $severityLimit })
            $msg = "Quorum found {0} finding(s) at severity {1} or worse. Threshold: {2}. The report was written to {3}." -f $over.Count, $FailOnSeverity, $FailOnCount, $primaryReport
        }
        else {
            $over = @($model['findings'])
            $msg = "Quorum found {0} total finding(s). Threshold: {1}. The report was written to {2}." -f $over.Count, $FailOnCount, $primaryReport
        }
        if ($over.Count -ge $FailOnCount) {
            throw $msg
        }
    }
    return $result
}

function Read-QuorumGovernanceInventory {
    param($Inventory, [datetime]$AsOf)
    $plans = @()
    $caPolicies = @()
    $caPolicySets = @()
    $policies = @()
    $sets = @()
    $agents = @()
    $havePlans = $false
    $haveCaPolicies = $false
    $havePolicies = $false
    $haveAgents = $false
    if ($null -eq $Inventory) {
        return [pscustomobject]@{ Plans = $plans; CaPolicies = $caPolicies; CaPolicySets = $caPolicySets; Policies = $policies; PolicySets = $sets; Agents = $agents; HavePlans = $havePlans; HaveCaPolicies = $haveCaPolicies; HavePolicies = $havePolicies; HaveAgents = $haveAgents }
    }
    if ($Inventory.PSObject.Properties['conditionalAccessPlans']) {
        $havePlans = $true
        $plans = @(ConvertTo-QuorumConditionalAccessPlan -Plan $Inventory.conditionalAccessPlans)
    }
    if ($Inventory.PSObject.Properties['conditionalAccessPolicies']) {
        if (-not ($Inventory.conditionalAccessPolicies -is [System.Array])) { throw 'Inventory property conditionalAccessPolicies must be an array.' }
        $haveCaPolicies = $true
        $caPolicies = @($Inventory.conditionalAccessPolicies)
        $caPolicySets = @(New-QuorumConditionalAccessPolicySet -Policy $caPolicies)
    }
    if ($Inventory.PSObject.Properties['lifecyclePolicies']) {
        $havePolicies = $true
        $pack = New-QuorumLifecyclePolicySet -Policy $Inventory.lifecyclePolicies
        $policies = @($pack.Policies)
        $sets = @($pack.Set)
    }
    if ($Inventory.PSObject.Properties['agentIdentities']) {
        $haveAgents = $true
        $agents = @(ConvertTo-QuorumAgentIdentity -Identity $Inventory.agentIdentities -AsOf $AsOf)
    }
    return [pscustomobject]@{ Plans = $plans; CaPolicies = $caPolicies; CaPolicySets = $caPolicySets; Policies = $policies; PolicySets = $sets; Agents = $agents; HavePlans = $havePlans; HaveCaPolicies = $haveCaPolicies; HavePolicies = $havePolicies; HaveAgents = $haveAgents }
}

function Read-QuorumExportText {
    # Reads an export as text. A gzip file (magic bytes 1F 8B, for example export.json.gz)
    # is decompressed first, whatever its extension. Encoding is detected from a BOM, else UTF-8.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [ValidateRange(1, 268435456)][int64]$MaxBytes = 268435456
    )
    $file = [System.IO.File]::OpenRead($Path)
    try {
        if ($file.Length -gt $MaxBytes) {
            throw "Export file $Path exceeds the maximum size of $MaxBytes bytes."
        }
        $first = $file.ReadByte()
        $second = $file.ReadByte()
        $file.Position = 0
        $isGzip = $first -eq 0x1F -and $second -eq 0x8B
        $reader = $file
        if ($isGzip) {
            $reader = New-Object System.IO.Compression.GZipStream($file, [System.IO.Compression.CompressionMode]::Decompress)
        }
        $output = New-Object System.IO.MemoryStream
        try {
            $buffer = New-Object byte[] 65536
            while ($true) {
                try { $read = $reader.Read($buffer, 0, $buffer.Length) }
                catch {
                    if ($isGzip) { throw "Export file $Path looks like gzip but cannot be decompressed: $(Get-QuorumErrorMessage $_)" }
                    throw
                }
                if ($read -eq 0) { break }
                if (($output.Length + $read) -gt $MaxBytes) {
                    throw "Export file $Path exceeds the maximum decoded size of $MaxBytes bytes."
                }
                $output.Write($buffer, 0, $read)
            }
            $length = [int]$output.Length
            $bytes = $output.GetBuffer()
        }
        finally {
            $output.Dispose()
            if ($isGzip) { $reader.Dispose() }
        }
        if ($isGzip -and $length -eq 0) {
            throw "Export file $Path looks like gzip but decompresses to nothing (truncated or empty archive)."
        }
    }
    finally { $file.Dispose() }
    # Match the previous BOM detection, but do not silently substitute invalid characters.
    if ($length -eq 0) { return '' }
    $codePage = 65001
    $offset = 0
    $prefix = [System.BitConverter]::ToString($bytes, 0, [Math]::Min(4, $length))
    if ($prefix.StartsWith('FF-FE-00-00')) { $codePage = 12000; $offset = 4 }
    elseif ($prefix.StartsWith('00-00-FE-FF')) { $codePage = 12001; $offset = 4 }
    elseif ($prefix.StartsWith('EF-BB-BF')) { $offset = 3 }
    elseif ($prefix.StartsWith('FF-FE')) { $codePage = 1200; $offset = 2 }
    elseif ($prefix.StartsWith('FE-FF')) { $codePage = 1201; $offset = 2 }
    $encoding = [System.Text.Encoding]::GetEncoding(
        $codePage, [System.Text.EncoderFallback]::ExceptionFallback, [System.Text.DecoderFallback]::ExceptionFallback)
    try { return $encoding.GetString($bytes, $offset, $length - $offset) }
    catch { throw "Export file $Path has invalid text encoding." }
}

function Read-QuorumExportFile {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Export file not found: $Path" }
    $text = Read-QuorumExportText -Path (Resolve-Path -LiteralPath $Path).ProviderPath
    try { $parsed = ConvertFrom-Json -InputObject $text }
    catch { throw "Export file $Path is not valid JSON: $(Get-QuorumErrorMessage $_)" }
    # Keep one-element and empty arrays as arrays on every PowerShell version.
    if ($text.TrimStart().StartsWith('[')) { return ,([object[]]@($parsed)) }
    return $parsed
}

function Get-QuorumExportItems {
    param($Document, [string]$Path)
    if ($Document -is [System.Array]) {
        $items = $Document
    }
    elseif ($null -ne $Document -and $Document.PSObject.Properties['value']) {
        if (-not ($Document.value -is [System.Array])) { throw "Export file $Path property value must be an array." }
        $nextLink = $Document.PSObject.Properties['@odata.nextLink']
        if ($nextLink -and $null -ne $nextLink.Value) {
            if ($nextLink.Value -isnot [string]) {
                throw "Export file $Path has invalid @odata.nextLink metadata. Save all pages as one JSON array before importing."
            }
            if (-not [string]::IsNullOrWhiteSpace($nextLink.Value)) {
                throw "Export file $Path is an incomplete API page with @odata.nextLink. Save all pages as one JSON array before importing."
            }
        }
        $items = $Document.value
    }
    else {
        throw "Export file $Path must be a JSON array or an API response with a value array."
    }

    Assert-QuorumExportItems -Items $items -Location "Export file $Path"
    return ,$items
}

function Assert-QuorumExportItems {
    param([System.Array]$Items, [string]$Location)

    for ($index = 0; $index -lt $items.Count; $index++) {
        $item = $items[$index]
        if ($null -eq $item -or $item -isnot [PSCustomObject]) {
            throw "$Location item $($index + 1) must be a JSON object."
        }
        # A failed Graph capture is not an inventory record. Do not silently
        # report zero findings when an exported array contains an error envelope.
        $graphError = $item.PSObject.Properties['error']
        if ($graphError -and $graphError.Value -is [PSCustomObject] -and -not $item.PSObject.Properties['id']) {
            $code = $graphError.Value.PSObject.Properties['code']
            if ($code -and $code.Value -is [string] -and -not [string]::IsNullOrWhiteSpace($code.Value)) {
                throw "$Location item $($index + 1) is an API error response, not an inventory record. Export the successful response before importing."
            }
        }
        # Catch files that contain whole response pages instead of their records.
        # An ordinary record may have both a top-level ID and an array-valued field.
        $value = $item.PSObject.Properties['value']
        if ($value -and $value.Value -is [System.Array] -and -not $item.PSObject.Properties['id']) {
            throw "$Location contains nested API page objects. Save all pages as one JSON array of records before importing."
        }
    }
}

function Invoke-QuorumCollector {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Action
    )
    try {
        $records = @(& $Action)
        return [pscustomobject]@{ Source = $Name; Records = $records; Error = $null }
    }
    catch {
        $message = Get-QuorumErrorMessage $_
        Write-Warning ("{0} collector failed: {1}" -f $Name, $message)
        return [pscustomobject]@{ Source = $Name; Records = @(); Error = $message }
    }
}
