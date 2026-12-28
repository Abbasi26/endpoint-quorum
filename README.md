<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/logo-light.svg">
    <img src="docs/assets/logo-light.svg" alt="endpoint-quorum" height="64">
  </picture>
</p>

<p align="center">Finds the devices Intune, Entra ID and Defender disagree about.</p>

<p align="center">
  <img src="docs/assets/readme-hero.png" width="800" alt="Terminal output of an Invoke-Quorum -Demo run, with findings grouped by rule and a -FailOnSeverity high gate.">
</p>

# Quorum

[![CI](https://github.com/Abbasi26/endpoint-quorum/actions/workflows/ci.yml/badge.svg)](https://github.com/Abbasi26/endpoint-quorum/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Quorum reads Intune, Entra ID, and Defender for Endpoint and reports the contradictions between them.

The repository is named `endpoint-quorum`; the PowerShell module is named `Quorum`. From the repository directory, import it with `Import-Module ./Quorum.psd1`.

Intune can still call a laptop compliant while Defender has not seen it for weeks. Entra can keep that laptop enabled, so a device-based access rule keeps trusting an object nobody has checked. Each console is internally consistent. The gap between them is the signal.

Example: `win11-stale-sensor` synced to Intune yesterday and is compliant. Defender last saw it 41 days ago. Entra still has the device enabled. Quorum matches the three records on the Entra device id and raises that pair of facts as a finding, with the values from each source side by side.

v0.1 is read-only. It does not compare configuration baselines, author policy as code, simulate Conditional Access, or talk to MECM. Those problems already have other tools.

## Demo video

[![Demo video for endpoint-quorum](docs/media/brag.jpg)](docs/media/brag.mp4)

Quorum is a read-only PowerShell module that cross-checks Intune, Entra ID and Defender for Endpoint and reports where device state disagrees. `Invoke-Quorum -Demo` runs offline on the bundled synthetic inventory and writes HTML, Markdown, CSV and JSON findings. (Click the image to play the video.)

Music: Sascha Ende ([ende.app](https://ende.app)), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## How this differs from existing tools

Microsoft365DSC, Maester, CIPP, the Intune and Entra built-in reports, and Conditional Access What-If cover configuration drift, policy tests, and Conditional Access simulation. Quorum only cross-checks device state across Intune, Entra ID, and Defender for Endpoint.

## Try it in a minute

Requires [PowerShell 7.6 (LTS) or 7.7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell); Windows PowerShell 5.1 works for the same commands. PowerShell 7.4 and 7.5 are out of support since 10 November 2026 and are no longer tested. From this directory:

```powershell
Import-Module ./Quorum.psd1
Invoke-Quorum -Demo
```

`-Demo` does not use the network. It evaluates the fictional inventory in `data/demo-inventory.json` (51 fictional devices) and writes:

| File | What it is |
| --- | --- |
| `quorum-out/Quorum-Report.html` | One HTML file. Filter by severity, search, and open a device. No CDN. |
| `quorum-out/Quorum-Summary.md` | Short Markdown summary |
| `quorum-out/Quorum-Findings.csv` | One row per finding |
| `quorum-out/Quorum-Findings.json` | The same findings as JSON |

Both device and identity CSV reports prefix formula-like text with an apostrophe to reduce accidental interpretation as a spreadsheet formula. Signed day counts stay numeric. Use JSON for the unmodified text values.

For scheduled jobs that only consume JSON, use `Invoke-Quorum -Demo -Format Json -OutputPath .\quorum-json`.
It writes only `Quorum-Findings.json` (plus the private reversal map if `-Redact` is requested).
Other result paths are null, and existing files in an output folder are not removed. Use a fresh directory for `-Format Json -Redact` if an earlier multi-format report with a reversal map is already there; the command will not overwrite that map. Default output is unchanged.

Open the HTML file in a browser. A full demo run should finish in well under a minute.

For tickets, the Markdown header lists each rule with findings and its severity once,
ordered by severity then rule id. Reports without findings show `None`.

```powershell
$report = Invoke-Quorum -Demo -Redact
Get-Content -LiteralPath $report.MarkdownPath -TotalCount 14
```

To share that report without real names, add `-Redact`:

```powershell
Invoke-Quorum -Demo -Redact -OutputPath .\quorum-out
```

Hostnames, display names, UPNs, and IP addresses become stable tokens for that run (`host-`..., `user-`..., `ip-`...). Quorum also writes `Quorum-RedactionMap.json`. Keep the map local. Anyone with the map can reverse the report.

## Evaluate exports you already have

No app registration yet? Export the three inventories once (Graph Explorer, an existing script, or the Defender API) and let Quorum read the files offline:

```powershell
Invoke-Quorum -IntunePath .\managedDevices.json -EntraPath .\devices.json -DefenderPath .\machines.json -Redact
```

Each source file can be a plain JSON array or a single complete API response with a `value` array. If the response includes `@odata.nextLink`, combine all pages into one JSON array first. Combine the records inside each page's `value` array, not the page objects themselves. The offline import rejects incomplete or malformed pages and never follows continuation links. Leave a source out and the report marks it as not provided. For one combined file in the shape of `data/demo-inventory.json`, use `-InventoryPath`. Every import path also accepts a gzip-compressed file (for example `managedDevices.json.gz`); Quorum recognises gzip by its content, not by the file name. `-AsOf` sets the reference time for the age facts (default: the inventory `asOf`, or now if the field is omitted). An explicitly supplied invalid `asOf` (including null, false or an empty string) is rejected before reports are written, even when `-AsOf` is set.

### Device-code flow policy check

Device-code phishing can lead someone to approve an attacker-controlled code on a genuine sign-in page. Q019 checks a saved standalone Conditional Access policy export and reports when it cannot prove that an enabled policy blocks `deviceCodeFlow` for all users and resources without exclusions or extra filters. Matching report-only policies appear as evidence.

```powershell
# GET /v1.0/identity/conditionalAccess/policies, including conditions and grantControls
Invoke-Quorum -ConditionalAccessPolicyPath .\policies.json
Invoke-Quorum -InventoryPath .\inventory.json -ConditionalAccessPolicyPath .\policies.json
```

The standalone-policy endpoint is v1.0 and differs from the beta policy-plan endpoint below. A combined inventory may instead contain a `conditionalAccessPolicies` array. Do not provide that array and `-ConditionalAccessPolicyPath` together. Missing policy data skips Q019; an explicit empty array is evaluated and produces a finding.

Blocking device-code flow can prevent legitimate sign-ins, including Quorum's delegated live collection. Review usage before enforcing a policy. Certificate sign-in is the non-device-code alternative already supported by `Invoke-Quorum`.

### Dynamic groups and administrative units (memberOf)

Since 3 November 2026, dynamic groups and dynamic administrative units whose rule uses the `memberOf` operator no longer update and keep their last known members ([Microsoft Learn](https://learn.microsoft.com/en-us/entra/identity/users/groups-dynamic-rule-member-of)). Rule Q013 finds them in an export:

```powershell
# Graph Explorer or any Graph client, read-only (Group.Read.All / AdministrativeUnit.Read.All):
# GET https://graph.microsoft.com/v1.0/groups?$select=id,displayName,groupTypes,membershipRule,membershipRuleProcessingState
# GET https://graph.microsoft.com/v1.0/directory/administrativeUnits?$select=id,displayName,membershipType,membershipRule,membershipRuleProcessingState
Invoke-Quorum -GroupPath .\groups.json -AdministrativeUnitPath .\administrativeUnits.json
```

Both files can be combined with the device exports, or put into an inventory file as `groups` and `administrativeUnits` arrays. The live collection does not read groups or administrative units, so it needs no extra permissions.

### Conditional Access policy plans (preview)

Policy plans group Conditional Access rules under shared conditions ([Microsoft Learn](https://learn.microsoft.com/en-us/entra/identity/conditional-access/concept-conditional-access-policy-plans)). They are a preview feature. The list API is documented in Microsoft Graph **beta** only (`GET /identity/conditionalAccess/plans`); requesting the v1.0 docs still serves the beta page, and examples use `https://graph.microsoft.com/beta/...`. Existing standalone policies keep working; plans are additive, and Quorum does not simulate sign-in or What-If.

Rules Q014 and Q015 evaluate an export. Inline each plan's `rules` (from `GET /beta/identity/conditionalAccess/plans/{id}/rules`) so Quorum can see each rule's `state` (`enabled`, `disabled`, or `enabledForReportingButNotEnforced`). Merge every rule page into the array before importing; a `rules@odata.nextLink` continuation, a declared rule count that is invalid or disagrees with the inline array, a malformed rules array, or a missing/unsupported rule state is rejected rather than being mistaken for no enforcement. See [the documented preview rule resource](https://learn.microsoft.com/en-us/graph/api/resources/conditionalaccesspolicyrule?view=graph-rest-beta). A plan that only has `rules@odata.count` is counted, but Q014 does not flag it, because the rule states are unknown. Least-privileged read permission: `Policy.Read.ConditionalAccess`.

```powershell
# Graph Explorer or any Graph client, read-only, beta:
# GET https://graph.microsoft.com/beta/identity/conditionalAccess/plans
# GET https://graph.microsoft.com/beta/identity/conditionalAccess/plans/{id}/rules
Invoke-Quorum -ConditionalAccessPlanPath .\plans.json
```

### Agent ID identities and lifecycle policies

[Agent ID lifecycle policies](https://learn.microsoft.com/en-us/entra/id-governance/agent-lifecycle-policies) (preview) govern agent identities with inactivity, sponsor, and periodic reconfirmation rules. Microsoft also ships a [default inactivity policy](https://learn.microsoft.com/en-us/entra/id-governance/agent-default-inactivity-policy) to every tenant. These objects are documented in Microsoft Graph **v1.0** and beta:

- Policies: `GET /v1.0/identityGovernance/lifecycleWorkflows/lifecyclePolicies` (`LifecyclePolicies-AgentId.Read.All`). Agent policies have `@odata.type` `#microsoft.graph.identityGovernance.agentIdentityLifecyclePolicy`. Guest policies in the same list are ignored.
- Identities: `GET /v1.0/servicePrincipals/microsoft.graph.agentIdentity` (`AgentIdentity.Read.All`). Expand `sponsors`, `owners`, and `lifecycle` (and `lifecycle/effectiveGoverningPolicy` when your client can). Q017 and Q018 only use those properties when they are present in the export.

```powershell
# Graph Explorer or any Graph client, read-only, v1.0:
# GET https://graph.microsoft.com/v1.0/identityGovernance/lifecycleWorkflows/lifecyclePolicies
# GET https://graph.microsoft.com/v1.0/servicePrincipals/microsoft.graph.agentIdentity?$expand=sponsors,owners,lifecycle
Invoke-Quorum -LifecyclePolicyPath .\lifecyclePolicies.json -AgentIdentityPath .\agentIdentities.json
```

These arrays can also live in an inventory file as `conditionalAccessPlans`, `lifecyclePolicies`, and `agentIdentities`. The live collection does not read them, so it still requests only the device permissions in the table below.

## Gate a scheduled run

`-FailOnSeverity` writes the report first and then throws if any finding is at that severity or worse. The result object also carries `HighestSeverity`.

`-FailOnCount` fails the run when the finding count reaches this threshold. With `-FailOnSeverity` it counts only findings at that severity or worse; alone it counts all findings.

```powershell
Invoke-Quorum -Demo -FailOnSeverity high       # throws: the demo has 21 high findings
Invoke-Quorum -Demo -FailOnSeverity critical   # passes
Invoke-Quorum -Demo -FailOnCount 45            # throws: demo has 45 total findings
Invoke-Quorum -Demo -FailOnCount 46            # passes
Invoke-Quorum -Demo -FailOnSeverity high -FailOnCount 10  # throws: 21 high >= 10
Invoke-Quorum -Demo -FailOnSeverity high -FailOnCount 25  # passes
```

## Identity retirement checks (offline)

`Invoke-QuorumIdentityCheck` evaluates saved Microsoft Graph JSON exports only. It does not sign in or call Graph. `-Demo` uses the fictional exports in `data/demo-identity`.

```powershell
Import-Module ./Quorum.psd1
Invoke-QuorumIdentityCheck -Demo
```

It writes `Quorum-IdentityFindings.json`, `Quorum-IdentityFindings.csv`, and `Quorum-IdentitySummary.md`. Add `-Redact` to replace UPNs with `user-...` tokens in the findings; keep the local reversal map private. `-FailOnSeverity` writes those files before throwing.

- E001, [MFA relies only on SMS or voice](https://learn.microsoft.com/en-us/entra/identity/authentication/concept-sms-voice-retirement): Microsoft-provided telephony delivery retires on February 1, 2027 for most users, and on July 1, 2027 for Global Administrators and external users. Internal guests remain on the February date. The check identifies telephony-only registrations from the export. It cannot determine Global Administrator status, distinguish external from internal guests, or determine whether a tenant uses a Microsoft Security Store telephony provider.
- E002, [Dynamic membership rule uses memberOf](https://learn.microsoft.com/en-us/entra/identity/users/groups-dynamic-rule-member-of): after November 3, 2026, dynamic membership groups and administrative units using `memberOf` stop updating and remain in their last known state. Entitlement management auto-assignment policies are out of scope.
- E003, Windows security baseline profile older than the expected version: the [Windows 11, version 26H2 security baseline](https://learn.microsoft.com/en-us/intune/whats-new/) is available in Intune, and existing baseline profiles don't update automatically. Per the [security baselines overview](https://learn.microsoft.com/en-us/intune/device-security/security-baselines/overview), settings in profiles on older versions become read-only. The check reads `templateReference` from the configuration policies export, considers only `templateFamily` `baseline` profiles for Windows (not Defender for Endpoint, Edge, or Microsoft 365), and compares the `yyHn` token in `templateDisplayVersion` with `-ExpectedWindowsBaseline` (default `26H2`). Older is medium. A missing version is low. A version without a `yyHn` token, such as `November 2021`, counts as older. This is a version check, so it has no date. Baseline profiles created before May 2023 use the older intents format and are not read.

Export these requests and save each response unchanged, or save its `value` array. The registration details endpoint requires `AuditLog.Read.All` for delegated and application access according to the [List userRegistrationDetails page](https://learn.microsoft.com/en-us/graph/api/authenticationmethodsroot-list-userregistrationdetails?view=graph-rest-1.0). For groups and administrative units, see their linked Graph resource pages for permissions.

```text
GET https://graph.microsoft.com/v1.0/reports/authenticationMethods/userRegistrationDetails
GET https://graph.microsoft.com/v1.0/groups?$filter=groupTypes/any(c:c eq 'DynamicMembership')&$select=id,displayName,groupTypes,membershipRule,membershipRuleProcessingState
GET https://graph.microsoft.com/v1.0/directory/administrativeUnits?$select=id,displayName,membershipType,membershipRule,membershipRuleProcessingState
GET https://graph.microsoft.com/beta/deviceManagement/configurationPolicies?$select=id,name,templateReference,lastModifiedDateTime
```

The [userRegistrationDetails resource](https://learn.microsoft.com/en-us/graph/api/resources/userregistrationdetails?view=graph-rest-1.0) describes the registration export. The [administrativeUnit resource](https://learn.microsoft.com/en-us/graph/api/resources/administrativeunit?view=graph-rest-1.0) describes the administrative-unit export. The [templateReference resource](https://learn.microsoft.com/en-us/graph/api/resources/intune-deviceconfigv2-devicemanagementconfigurationpolicytemplatereference?view=graph-rest-beta) (beta) describes the baseline fields.

## Live, read-only collection

Create one app registration. Grant only the permissions in the table below, and admin-consent them. Enable public client flows if you will use device-code sign-in. Quorum never requests a write scope, and it has no client-secret flow.

Delegated sign-in (works in PowerShell 7 on Windows, macOS, and Linux). You approve two device codes: Graph first, then Defender.

```powershell
Invoke-Quorum -TenantId 00000000-0000-0000-0000-000000000000 -ClientId 11111111-1111-1111-1111-111111111111
```

Certificate sign-in. On Windows you can pass a thumbprint from `Cert:\CurrentUser\My` or `Cert:\LocalMachine\My`. On macOS and Linux, pass a PFX.

```powershell
$secret = Read-Host -AsSecureString -Prompt 'PFX password'
Invoke-Quorum `
  -TenantId 'contoso.onmicrosoft.com' `
  -ClientId '11111111-1111-1111-1111-111111111111' `
  -CertificatePath .\quorum.pfx `
  -CertificatePassword $secret `
  -Redact `
  -OutputPath .\quorum-out
```

If one collector fails, Quorum still writes a report from the sources that succeeded and says which source failed. If every collector fails, it writes that partial report and then throws.

Optional parameters: `-RulesPath` (a directory or one YAML file), `-OutputPath`, `-GraphBaseUri`, `-DefenderBaseUri`, `-AuthorityHost`.

## Permissions

All of these are read permissions. Delegated Graph calls use Microsoft Graph. Defender calls use `https://api.security.microsoft.com`, because `Machine.Read` is narrower than a Graph hunting permission.

| Source | Request | Delegated | Application |
| --- | --- | --- | --- |
| Intune managed devices | `GET https://graph.microsoft.com/v1.0/deviceManagement/managedDevices` | `DeviceManagementManagedDevices.Read.All` | `DeviceManagementManagedDevices.Read.All` |
| Entra ID devices | `GET https://graph.microsoft.com/v1.0/devices` | `Device.Read.All` | `Device.Read.All` |
| Defender for Endpoint machines | `GET https://api.security.microsoft.com/api/machines` | `Machine.Read` on WindowsDefenderATP | `Machine.Read.All` on WindowsDefenderATP |

The token request itself asks for the two Graph delegated scopes in one device-code prompt, and `Machine.Read` in a second prompt. Application sign-in sends a certificate JWT twice: once for `https://graph.microsoft.com/.default`, once for `https://api.securitycenter.microsoft.com/.default`. Those `.default` scopes only include the application permissions you consented on the app.

## How a device is matched

1. Records that share an Entra device id (`azureADDeviceId`, `deviceId`, `aadDeviceId`) form one device. Confidence is **high** (score 0.95).
2. A record with no device id can join the one cluster that has the same hostname and does not already have that source. An exact hostname is **medium** (0.70). A short name matched to an FQDN (`lab-edge` and `lab-edge.lab.example`) is **low** (0.45).
3. Two records with different device ids are never merged, even when the hostname matches. They stay separate and are marked duplicate.
4. A device seen in only one source is **uncorroborated**.

The HTML report shows the method and confidence on each device.

## Windows Server as a device class

Enrolled Windows Server devices appear under the Windows platform in Intune, alongside PCs. Quorum therefore does not treat Intune `operatingSystem` `Windows` as proof that a device is a client. It assigns `device.class` `windows-server` when any of these documented signals is present:

- Intune `skuNumber` 7, 8, 79, 80, or 407, or the assignment-filter names `ServerStandard`, `ServerDatacenter`, `ServerStandardEval`, `ServerDatacenterEval`, or `ServerTurbine` ([filter properties](https://learn.microsoft.com/en-us/intune/fundamentals/filters/ref-device-properties), [preview guide](https://learn.microsoft.com/en-us/intune/solutions/end-to-end-guides/windows-server-endpoints-get-started)). `ServerRdsh` (175) is Windows 10/11 Enterprise multi-session and stays `windows`.
- Entra `operatingSystem` equal to `Windows Server` ([Entra PowerShell](https://learn.microsoft.com/en-us/powershell/entra-powershell/manage-devices?view=entra-powershell)).
- Defender `osPlatform` equal to `Windows Server`, or a compact value that starts with `WindowsServer` ([OS platform change](https://techcommunity.microsoft.com/blog/intunecustomersuccess/windows-server-devices-managed-by-defender-for-endpoint-now-recognized-as-a-new-/3767773)). The Defender machine resource does not publish a full `osPlatform` enumeration.

Microsoft Intune can manage eligible Windows Server devices only as an Insider preview, for nonproduction testing, and only for Windows Server vNext builds 29621.1000 or later with Desktop Experience. Server enrollment is blocked by default. See [What's new in Microsoft Intune](https://learn.microsoft.com/en-us/intune/whats-new/) (week of 16 November 2026, service release 2611) and the [end-to-end preview guide](https://learn.microsoft.com/en-us/intune/solutions/end-to-end-guides/windows-server-endpoints-get-started). Graph `skuNumber` and `skuFamily` are documented on [managedDevice in Graph beta](https://learn.microsoft.com/en-us/graph/api/resources/intune-devices-manageddevice?view=graph-rest-beta); they are not listed on the v1.0 page. The live collector stays on v1.0 by default and reads those properties when the payload includes them (a beta export, or `-GraphBaseUri https://graph.microsoft.com/beta`). If Intune only reports `operatingSystem` `Windows` and no server SKU, the class stays `windows`.

The demo inventory includes `winsrv-pilot-01`, an enrolled preview server, and `entra-only-04`, a released Windows Server 2022 object that has no Intune record.

## Rules

Rules are YAML files in `rules/`. Each file needs:

| Field | Required | Meaning |
| --- | --- | --- |
| `id` | yes | Short id, unique in the directory. Letters, numbers, `.`, `_`, `-`. |
| `title` | yes | One line shown in the report. |
| `severity` | yes | `critical`, `high`, `medium`, `low`, or `info`. |
| `description` | yes | What was observed. |
| `whyItMatters` | yes | Why the contradiction is a security signal. |
| `remediation` | yes | What an admin should check. Quorum does not change the device. |
| `condition` | yes | `all`, `any`, `not`, or a `fact` predicate. |
| `parameters` | no | Numbers or strings the condition can reference with `valueFrom`. |
| `groupBy` | no | A fact name. Matching devices that share it become one finding. |
| `subject` | no | `device` (default), `directoryObject`, `conditionalAccessPlan`, `conditionalAccessPolicySet`, `lifecyclePolicy`, `lifecyclePolicySet`, or `agentIdentity`. Non-device subjects evaluate the matching export; they never join device matching. |
| `enabled` | no | `true` by default. `false` keeps the file but skips it. |

A predicate looks like this:

```yaml
- fact: defender.lastSeenAgeDays
  op: gt
  valueFrom: defenderStaleDays
```

Operators: `eq`, `ne`, `gt`, `gte`, `lt`, `lte`, `contains`, `in`, `nin`, `exists`. `exists` takes `true` or `false`. Comparisons are case-insensitive for text. Unknown facts do not match.

Facts a rule can use:

| Fact | Meaning |
| --- | --- |
| `intune.present`, `entra.present`, `defender.present` | That source contributed a record. |
| `intune.complianceState` | Lower-case Intune compliance state, such as `compliant`. |
| `intune.lastSyncAgeDays`, `intune.osBuild` | Days since last sync, and the Windows build. |
| `entra.enabled`, `entra.isCompliant`, `entra.isManaged` | Booleans from the directory object. |
| `entra.operatingSystem`, `entra.trustType`, `entra.osBuild` | Normalized directory fields. |
| `device.class` | Device class from all sources: `windows`, `windows-server`, `macos`, `ios`, `android`, `linux`, or `unknown`. |
| `entra.lastSignInAgeDays` | Days since `approximateLastSignInDateTime`. Missing when Entra has no timestamp. |
| `defender.healthStatus`, `defender.riskScore`, `defender.exposureLevel`, `defender.onboardingStatus` | Lower-case Defender values. |
| `defender.lastSeenAgeDays`, `defender.osBuild` | Days since `lastSeen`, and the build. |
| `os.buildMismatch`, `os.builds` | True when two sources disagree on the build number. Revisions inside one build are ignored. |
| `compliance.disagrees` | Intune and Entra compliance flags point in opposite directions. |
| `hostname.key`, `hostname.duplicate`, `hostname.duplicateCount` | Normalized name, and whether another device shares it. |
| `match.method`, `match.confidence`, `match.score` | How this device was joined. |
| `sources.count` | How many of the three sources are present. |

Facts for `subject: directoryObject` rules:

| Fact | Meaning |
| --- | --- |
| `directory.kind` | `group` or `administrativeUnit`. |
| `directory.displayName`, `directory.membershipRule` | Name and membership rule as exported. |
| `directory.dynamic` | Group with `DynamicMembership` in `groupTypes`, or AU with `membershipType` `Dynamic`. |
| `directory.processingState` | Lower-case `membershipRuleProcessingState`, such as `on` or `paused`. |
| `directory.usesMemberOf` | Dynamic, and the rule uses `user.memberof` or `device.memberof`. |

Facts for `subject: conditionalAccessPlan` rules (from a plans export):

| Fact | Meaning |
| --- | --- |
| `plan.displayName`, `plan.description`, `plan.version`, `plan.templateId` | Plan metadata as exported. |
| `plan.ownerCount`, `plan.hasOwners` | Owners are a string collection of user or group ids. Null when `owners` was not exported. |
| `plan.ruleCount` | Length of the inlined `rules` array, or `rules@odata.count` when rules were not expanded. |
| `plan.enforcingRuleCount`, `plan.reportOnlyRuleCount`, `plan.disabledRuleCount` | Counts by rule `state`. Null when rules were not inlined. |
| `plan.hasEnforcingRule` | True when at least one inlined rule has `state` `enabled`. False when rules are inlined and none are enabled, or when `ruleCount` is 0. Null when only `rules@odata.count` is present and is greater than 0. |
| `plan.hasSharedConditions` | The plan has a non-empty `sharedConditions` object. |
| `plan.rulesExpanded` | The `rules` array was present on the plan. |
| `plan.tagCount` | Number of tags, when `tags` was exported. |

Facts for `subject: conditionalAccessPolicySet` rules (from a standalone policies export):

| Fact | Meaning |
| --- | --- |
| `caPolicySet.enforcingDeviceCodeBlockCount` | Enabled unrestricted device-code-flow blocks. |
| `caPolicySet.reportOnlyDeviceCodeBlockCount` | Matching policies in report-only state. |
| `caPolicySet.reportOnlyPolicies` | Matching report-only policy ids and display names, sorted by id. |

Facts for `subject: lifecyclePolicy` and `subject: lifecyclePolicySet` rules (from a lifecycle policies export):

| Fact | Meaning |
| --- | --- |
| `lifecyclePolicy.isAgentIdentity` | `@odata.type` contains `agentIdentityLifecyclePolicy`. Guest policies are false. |
| `lifecyclePolicy.isEnabled`, `lifecyclePolicy.isSystemDefault`, `lifecyclePolicy.policySource` | Policy flags. `systemDefault` is the Microsoft-managed default. |
| `lifecyclePolicy.enforcementKind` | `disable`, `delete`, or `disableThenDelete`, from the enforcement action `@odata.type`. |
| `lifecyclePolicy.ruleCount`, `lifecyclePolicy.enabledRuleCount`, `lifecyclePolicy.gracePeriodInDays`, `lifecyclePolicy.versionNumber`, `lifecyclePolicy.displayName` | Policy fields as exported. |
| `lifecyclePolicySet.agentPolicyCount`, `lifecyclePolicySet.enabledAgentPolicyCount` | Counts of agent (not guest) policies in the export. |
| `lifecyclePolicySet.defaultPresent`, `lifecyclePolicySet.defaultEnabled` | Whether a `systemDefault` agent policy is in the export, and whether it is enabled. |

Facts for `subject: agentIdentity` rules (from an agent identity export):

| Fact | Meaning |
| --- | --- |
| `agent.displayName`, `agent.accountEnabled`, `agent.blueprintId`, `agent.disabledByMicrosoft` | Identity fields as exported. |
| `agent.sponsorCount`, `agent.hasSponsors`, `agent.ownerCount`, `agent.hasOwners` | Null when that collection was not exported. An empty array counts as zero. |
| `agent.lifecyclePresent` | A `lifecycle` object was present. |
| `agent.hasEffectiveGoverningPolicy` | `lifecycle.effectiveGoverningPolicy` was present and non-null. Null when `lifecycle` is missing or the navigation was not expanded. |
| `agent.complianceIssueCount`, `agent.lastAttestationAgeDays` | From `lifecycle`, when those properties were exported. |

Ages are whole days before the collection time. In `-Demo`, that time is the `asOf` field in the inventory file.

### Starter rules

| Id | Severity | What it catches |
| --- | --- | --- |
| Q001 | high | Intune says compliant, and Defender has not reported for more than 14 days. |
| Q002 | medium | Entra device is enabled, is a Windows client, and Intune has no record. Windows Server is a separate class and does not match. |
| Q003 | high | Intune has the device, and Defender has no record or it is not `onboarded`. |
| Q004 | medium | Two sources report different OS build numbers. |
| Q005 | medium | Entra device is still enabled and has no sign-in, or the sign-in is older than 90 days. |
| Q006 | medium | More than one device object shares a hostname. One finding per hostname. |
| Q007 | high | Defender risk is `high` while Intune says compliant. |
| Q008 | medium | Intune still says compliant, but the last sync is older than 30 days. |
| Q009 | high | Entra device is disabled while Intune says compliant. |
| Q010 | medium | Intune and Entra disagree on compliance. |
| Q011 | medium | Defender reported within 14 days with an inactive, impaired, or no-sensor health state, and Intune says compliant. |
| Q012 | high | Entra device is disabled, and Defender still has an onboarded machine that reported within 14 days. |
| Q013 | high | A dynamic group or dynamic administrative unit uses the `memberOf` operator, which stopped updating on 3 November 2026. Needs a groups or AU export. |
| Q014 | medium | A Conditional Access policy plan has no rule in the `enabled` state (all missing, disabled, or report-only). Needs a plans export with inlined rules. Graph beta; preview. |
| Q015 | low | A Conditional Access policy plan has no owners. Owners are metadata only. Needs a plans export. Graph beta; preview. |
| Q016 | high | The lifecycle policies export has no enabled Agent ID lifecycle policy (guest policies are ignored). Graph v1.0. |
| Q017 | high | An enabled agent identity has a `lifecycle` object, and `effectiveGoverningPolicy` is null. Needs an agent identity export with lifecycle expanded. Graph v1.0. |
| Q018 | medium | An enabled agent identity has an empty `sponsors` collection. Needs an agent identity export with sponsors expanded. Graph v1.0. |
| Q019 | high | No enabled, unrestricted policy in the supplied standalone Conditional Access export blocks device-code flow for all users and resources. |

Thresholds live in each file under `parameters`. Change the number there; you do not have to edit the engine.

### Add a rule

Copy `rules/Q001-intune-compliant-defender-stale.yaml`, pick a free id, and keep the condition to facts in the table. Then:

```powershell
Test-QuorumRule -Path .\rules\Q019-your-rule.yaml | Select-Object Id, Valid, Warnings
Invoke-Quorum -Demo -RulesPath .\rules\Q019-your-rule.yaml
Invoke-Pester ./tests
```

`Test-QuorumRule` lints rule files without touching devices: required fields, severity, duplicate ids, unknown facts (a typo would otherwise never match), unknown operators, missing values, and `valueFrom` names that are not in `parameters`. A `remediation` needs at least four whitespace-separated words and a `.`, `?`, or `!` anywhere in the text. If that minimum is met but fewer than two complete sentences are found, `Warnings` contains a non-blocking hint. A complete sentence ends with one or more of those punctuation marks before whitespace or the end of the text; dotted abbreviations such as `e.g.` are not counted as sentence endings. `-Quiet` returns one boolean based only on validity, so warnings do not make it false.

See [CONTRIBUTING.md](CONTRIBUTING.md) for the test and review expectations. A rule should describe a contradiction an admin can check. It should not hide a write action or a remediation script.

## Tests

```powershell
Install-Module Pester -RequiredVersion 5.9.1 -Scope CurrentUser -Force -SkipPublisherCheck
Import-Module Pester -RequiredVersion 5.9.1
Invoke-Pester ./tests
```

The suite has 167 Pester tests. They cover matching, relative paths, the rule files, collector normalization, device classification, policy exports, report headers, and redaction. They use the demo inventory and small in-memory records. They do not sign in.

GitHub Actions (`.github/workflows/ci.yml`) runs that suite on `ubuntu-latest` with PowerShell 7.6 LTS and 7.7, and on `windows-latest` with PowerShell 7.6 LTS, 7.7, and Windows PowerShell 5.1.

## Security and privacy

- Collection is read-only. A failed token or a missing permission stops that source; it does not fall back to a broader scope.
- Reports are files on the machine that ran `Invoke-Quorum`. Quorum does not phone home.
- `-Demo` is offline and the names in it are fictional (`lab.example`, documentation IP ranges).
- `-Redact` is for sharing. The reversal map is not.
- Do not put certificates, tokens, or a live export in this repository.

Details and how to report a vulnerability: [SECURITY.md](SECURITY.md).

## Roadmap

Detailed plan and good first issues: [ROADMAP.md](ROADMAP.md).

Not built yet. Listed so the boundary of 0.1 stays obvious.

- **0.2** — MECM as a fourth read-only source, through the AdminService.
- **0.3** — An interactive graph of the same matched devices, still from the local report.
- **0.4** — A CVE briefing built from the OS builds already collected. No new write permission.

Out of scope on purpose: configuration drift, policy-as-code, Conditional Access what-if, and turning a finding into a change in the tenant.

## Status

Version 0.2.0, early but usable. PowerShell module `Quorum` (commands `Invoke-Quorum` and `Test-QuorumRule`); the repository is named endpoint-quorum. MIT licensed. Every push runs the test suite in GitHub Actions (`.github/workflows/ci.yml`).

## Install

```sh
Import-Module ./Quorum.psd1
```

## License

[MIT](LICENSE). Copyright (c) 2026 Wasaf Abbasi.

## Kurzfassung

Quorum liest den Gerätezustand aus Intune, Entra ID und Microsoft Defender for Endpoint nur lesend ein. Es ordnet die Datensätze über die Entra-Geräte-ID einander zu, sonst über den Hostnamen, und bewertet die Sicherheit des Treffers. Widersprüche zwischen den Quellen werden als Befunde gemeldet: zum Beispiel ein Gerät, das in Intune konform ist, obwohl Defender es seit vielen Tagen nicht gesehen hat, oder ein aktiviertes Entra-Objekt ohne Intune-Eintrag.

Der Einstieg braucht kein Netzwerk: `Import-Module ./Quorum.psd1` und `Invoke-Quorum -Demo`. Dabei entsteht ein HTML-Bericht, eine Markdown-Zusammenfassung sowie CSV und JSON. Mit `-Redact` werden Hostnamen, Namen, UPNs und IP-Adressen innerhalb eines Laufs gleichbleibend pseudonymisiert. Berichte bleiben lokal. Quorum sendet keine Telemetrie und fordert keine Schreibrechte an. Zusätzlich zu den Geräteregeln werten Q013 bis Q018 optionale Exporte aus: dynamische Gruppen und administrative Einheiten, Conditional-Access-Policy-Plans (Vorschau, Microsoft Graph beta) sowie Agent-ID-Identitäten und deren Lifecycle-Richtlinien (Microsoft Graph v1.0). Die Live-Sammlung liest diese Objekte nicht. Nicht enthalten: MECM, Konfigurationsdrift, Richtlinien als Code und eine Simulation des bedingten Zugriffs.

`Invoke-QuorumIdentityCheck` prüft gespeicherte Graph-Exporte ebenfalls offline. Es meldet MFA-Registrierungen, die nur SMS oder Sprache verwenden und ab dem 1. Februar 2027 betroffen sind, sowie dynamische Gruppen und administrative Einheiten mit `memberOf`, die nach dem 3. November 2026 nicht mehr aktualisiert werden. Außerdem meldet es Intune-Sicherheitsbaselines für Windows, deren Version älter als 26H2 ist (einstellbar mit `-ExpectedWindowsBaseline`). Die Funktion schreibt JSON, CSV und Markdown; `-Demo` nutzt nur fiktive Daten.
