# Snapshot coverage and historically rejected resource types

Historical broad-snapshot validation: **2026-10-21 (UTC)**.

This document describes the evidence behind the module's opt-in full snapshot presets
and the resource identifiers excluded from them. The historical observations apply to the Microsoft Graph
**v1.0 Global-cloud snapshot action**:

```http
POST https://graph.microsoft.com/v1.0/admin/configurationManagement/configurationSnapshots/createSnapshot
```

They are not a Microsoft-published universal deny-list, a statement about every tenant
or cloud, or a list of unsupported monitor/baseline resource types.

## What the full presets include

The [shipped presets](UTCM.Tools/Presets/resource-presets.json) include `AllSupported`,
and `Full`, containing the same **244 unique resource types**. The
[warn-only allow-list](UTCM.Tools/Presets/supported-resource-types.json) contains the
same identifiers. Existing presets and the `TenantCore` default are unchanged.
`FullWithBeta` combines this stable set with `AgentAndCopilotPreview` (3 Agent and
19 active Copilot types) for **266 unique resource types**. It requires explicit
`-ApiVersion beta`. In one beta `FullWithBeta` job, all 22 preview types returned
an item, although the job was partially successful overall. Deprecated
`microsoft.copilot.videogeneration`, the 27
historical rejections below, and other unverified candidates are not in the full
presets. See [preview guidance](README.md#beta-agent-copilot-and-templates).

| Workload namespace | Source catalogue | Excluded | AllSupported |
|---|---:|---:|---:|
| Microsoft Entra | 39 | 3 | 36 |
| Exchange Online | 76 | 10 | 66 |
| Intune | 70 | 3 | 67 |
| Security and Compliance (Defender/Purview) | 28 | 4 | 24 |
| Teams | 58 | 7 | 51 |
| **Total** | **271** | **27** | **244** |

The source was the [TCM schema store](https://json.schemastore.org/utcm-monitor.json)
linked from the Microsoft Learn workload references below. Its monitor schema contained
271 canonical identifiers in the historical review. A v1.0 snapshot request explicitly rejected
the 27 identifiers listed below as unsupported. After excluding exactly those
identifiers, the service accepted a request containing the remaining 244.

**Acceptance is not extraction success.** The accepted request completed with
`partiallySuccessful`, so the observation does not prove that every included type was
successfully extracted. A requested type absent from an export can also have no
instances; absence alone is not evidence that a type is unsupported. No specific
partial-extraction cause is inferred here.

The current monitor schema omits `microsoft.intune.settingcatalogcustompolicywindows10`.
Microsoft documents it, and it remains in the historical 244-type set. Schema presence
or absence alone does not establish snapshot extraction support.

These are **reviewed static catalogues**, not a wildcard or a live discovery
operation. Microsoft can change its catalogue, endpoint capabilities, and availability.
Selecting the preset neither enables workloads nor assigns any permissions.

## Known extraction gaps

A `FullWithBeta` snapshot in a Microsoft 365 Business Premium test tenant returned
`partiallySuccessful`. The following are observed gaps in that test, not a universal
unsupported-resource list. These types remain in their presets; requesting them does
not guarantee extraction. Do not treat a partial snapshot as a complete baseline or
interpret missing resources as drift.

| Resources | Observation and least-privilege consideration | Tracking |
|---|---|---|
| `microsoft.entra.socialidentityprovider` | The TCM principal lacked `IdentityProvider.Read.All` and Entra Security Reader. The latter provides broad security visibility. Neither is granted automatically for this gap; a known provider fixture was not verified. | [#13](https://github.com/therealtadda/M365UTCMPowershell/issues/13) |
| `microsoft.securityandcompliance.compliancecase`, `caseholdpolicy`, `caseholdrule`, `compliancesearch`, `compliancesearchaction` | The exporter reported unrecognized cmdlets. Microsoft documents app-only eDiscovery PowerShell limitations, and broad roles would not establish exporter support. Documented with a bias toward won't fix; feedback on supported, narrower approaches is welcome. | [#10](https://github.com/therealtadda/M365UTCMPowershell/issues/10) |
| `microsoft.securityandcompliance.securityfilter` | The exporter reported `Get-ComplianceSecurityFilter` unrecognized. Documented administration prerequisites are broad, and a narrow equivalent read API has not been verified. | [#9](https://github.com/therealtadda/M365UTCMPowershell/issues/9) |
| `microsoft.securityandcompliance.autosensitivitylabelpolicy` | The exporter reported `Get-AutoSensitivityLabelPolicy` unrecognized. License eligibility, a known fixture and a narrower supported TCM read path remain unverified. | [#11](https://github.com/therealtadda/M365UTCMPowershell/issues/11) |
| `microsoft.securityandcompliance.supervisoryreviewpolicy`, `supervisoryreviewrule` | The exporter reported unrecognized cmdlets. TCM's documented Compliance Administrator prerequisite is broad; narrower access and native command availability remain unverified. | [#12](https://github.com/therealtadda/M365UTCMPowershell/issues/12) |

In the Security and Compliance rows, subsequent short names have the same
`microsoft.securityandcompliance.` prefix. Missing cmdlets are not themselves proof
of a permission error; the native session and TCM exporter execution environment
were not verified. No broad roles should be granted solely to clear these diagnostics.
The same job returned nine `microsoft.exchange.place` items with identity-resolution
errors, so [Places extraction is incomplete](https://github.com/therealtadda/M365UTCMPowershell/issues/14);
a permission grant has not been shown to fix it.
A subsequent delegated Graph `Place.Read.All` listing returned zero rooms, room lists,
workspaces, buildings, floors, sections and desks. The tenant match and Places
visibility settings were not independently verified, so those empty lists do not
establish that the failed identities are absent. Microsoft documents
[Places visibility prerequisites](https://learn.microsoft.com/en-us/graph/api/resources/places-api-overview?view=graph-rest-1.0#prerequisites-for-places-list-and-descendant-apis);
no settings were changed. Another 91 requested types returned neither items nor
errors and need known-fixture testing before their extraction can be assessed.

## Resource types explicitly rejected by the snapshot service

All 27 identifiers below were named in service-side unsupported-resource validation.
The workload links provide Microsoft's schema and permission context; they do **not**
independently confirm these snapshot-specific exclusions.

### Microsoft Entra (3)

Microsoft Learn: [Supported Microsoft Entra resources for TCM](https://learn.microsoft.com/en-us/graph/utcm-entra-resources).

- `microsoft.entra.attributeset`
- `microsoft.entra.groupsnamingpolicy`
- `microsoft.entra.groupssettings`

### Exchange Online (10)

Microsoft Learn: [Supported Microsoft Exchange resources for TCM](https://learn.microsoft.com/en-us/graph/utcm-exchange-resources).

- `microsoft.exchange.addressbookpolicy`
- `microsoft.exchange.addresslist`
- `microsoft.exchange.applicationaccesspolicy`
- `microsoft.exchange.clientaccessrule`
- `microsoft.exchange.eopprotectionpolicyrule`
- `microsoft.exchange.externalinoutlook`
- `microsoft.exchange.globaladdresslist`
- `microsoft.exchange.managementroleentry`
- `microsoft.exchange.offlineaddressbook`
- `microsoft.exchange.sweeprule`

### Intune (3)

Microsoft Learn: [Supported Microsoft Intune resources for TCM](https://learn.microsoft.com/en-us/graph/utcm-intune-resources).

- `microsoft.intune.accountprotectionlocaladministratorpasswordsolutionpolicy`
- `microsoft.intune.asrrulespolicywindows10`
- `microsoft.intune.devicecleanuprule`

An individual v1.0 request for `microsoft.intune.devicecleanuprule` was explicitly
rejected as unsupported again on 2026-12-15 (UTC), after verifying its documented TCM
read permission. This observation applies to that request and tenant; it does not
revalidate the other exclusions or prove behavior in other tenants.

### Security and Compliance (4)

Microsoft Learn: [Supported Microsoft Security and Compliance resources for TCM](https://learn.microsoft.com/en-us/graph/utcm-securityandcompliance-resources).

- `microsoft.securityandcompliance.auditconfigurationpolicy`
- `microsoft.securityandcompliance.autosensitivitylabelrule`
- `microsoft.securityandcompliance.dlpcompliancerule`
- `microsoft.securityandcompliance.sensitivitylabel`

### Teams (7)

Microsoft Learn: [Supported Microsoft Teams resources for TCM](https://learn.microsoft.com/en-us/graph/utcm-teams-resources).

- `microsoft.teams.channel`
- `microsoft.teams.channeltab`
- `microsoft.teams.onlinevoicemailusersettings`
- `microsoft.teams.orgwideappsettings`
- `microsoft.teams.team`
- `microsoft.teams.usercallingsettings`
- `microsoft.teams.userpolicyassignment`

## Usage and operational limits

Inspecting a preset is local and does not authenticate or contact Graph:

```powershell
Get-UTCMPreset -Name Full
Get-UTCMPreset -Name FullWithBeta
Get-UTCMPreset -Name EntraFull,TeamsCore+Voice -Raw
```

Creating a snapshot is a separate, explicitly authorized operation:

```powershell
# Alternatives: choose one scope and endpoint for your snapshot.
New-UTCMSnapshot -Preset Full -DisplayName "Full Baseline"
New-UTCMSnapshot -Preset FullWithBeta -ApiVersion beta -DisplayName "Full Preview Baseline"
```

- The [createSnapshot API reference](https://learn.microsoft.com/en-us/graph/api/configurationbaseline-createsnapshot?view=graph-rest-1.0)
  requires `ConfigurationMonitoring.ReadWrite.All`. Successful job creation starts
  asynchronous extraction; it does not establish that extraction has succeeded.
- The [Tenant Governance configuration management overview](https://learn.microsoft.com/en-us/entra/id-governance/tenant-governance/configuration-management)
  states that the TCM service principal needs read access to the requested resources
  for both snapshots and monitors. Review each workload's resource permissions and the
  [TCM authentication setup guidance](https://learn.microsoft.com/en-us/graph/utcm-authentication-setup).
  The module's setup defaults are not a guarantee of access to every catalogue type.
- Broad snapshots can consume substantial extraction quota. Counts in the table are
  **resource types**, not the number of resource instances that will be extracted.
  The base allowance documents 20,000 extracted instances per month, 12 visible
  jobs and seven-day artifact retention. License add-ons can increase capacity.
  Export before expiry; the module does not delete jobs automatically.
  See [capacity estimation](README.md#get-utcmcapacityestimate).
- For `partiallySuccessful` jobs, inspect the existing job rather than automatically
  creating a replacement:

  ```powershell
  Get-UTCMSnapshot -SnapshotId <GUID> -IncludeDetails
  ```

  The [snapshot job reference](https://learn.microsoft.com/en-us/graph/api/resources/configurationsnapshotjob?view=graph-rest-1.0)
  documents the partial status and that `errorDetails` requires explicit selection.
- Machine/user preset overrides retain their existing precedence and warning behavior.
  Inspect the effective list before creating a snapshot. Direct overrides replace the
  named preset, not the shipped aggregates that use its original membership. Preview
  names still require beta when overridden. See [preset configuration](README.md#get-utcmpreset).

The [TCM API overview](https://learn.microsoft.com/en-us/graph/unified-tenant-configuration-management-concept-overview)
establishes the supported workload scope and snapshot/monitor capabilities. Together
with the references above, it supports the catalogue's purpose and operational
requirements, but it does not publish or verify the exact 27 observed exclusions.

## Maintaining the catalogue

1. Review the Microsoft Learn workload references and their linked schema for changes.
   A type's presence in the monitor schema alone is not proof of snapshot support.
2. Reassess exclusions using current documentation and an explicitly authorized
   snapshot validation. Do not remove a type solely because an export has no instances
   or because a job is partially successful.
3. Keep `AllSupported`, `Full`, and the v1.0 warn-only allow-list in sync. The beta
   validator additionally recognizes the shipped Agent and Copilot lists. Preserve
   existing presets unless separately reviewed and update counts and evidence limits.
4. Run the offline preset and snapshot tests. Verify exact membership, duplicate-free
   counts, every exclusion, override behavior, and the unchanged default.
5. Keep tenant identifiers, account details, request identifiers, and configuration
   exports out of source control. This document records only public resource type
   identifiers and non-identifying service observations.
