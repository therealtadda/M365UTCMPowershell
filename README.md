# UTCM.Tools

**UTCM.Tools** is a PowerShell 7+ module for working with Microsoft Graph's
**Unified Tenant Configuration Management (UTCM)** APIs through Microsoft Graph.

It enables:

- Creating and retrieving **snapshots** of Microsoft 365 tenant configuration
- Comparing snapshots to **current** configuration or to other snapshots
- **Server-side drift monitoring** with automated periodic detection via configuration monitors
- **Property-level drift details** showing current vs. desired values from the API
- Self-contained, accessible **HTML drift reports** (search, filters, paging, baseline-vs-current property comparison) and **CSV** exports
- Exporting snapshots to **JSON**, **CSV**, and a searchable, filterable **HTML** report
- **Snapshot lifecycle management** including creation, listing, and deletion
- Explicitly opted-in **beta** Agent/Copilot resources and versioned configuration templates
- Automation-friendly behavior with **bind-time validation**, **retry logic**, and **Pester tests**

> Microsoft Graph also documents preview drift remediation and `applyOnce` monitors.
> This module does not implement those workload-changing capabilities.

> **Safety:** comparisons require `succeeded` snapshots by default. A
> `partiallySuccessful` baseline is rejected before creating a current-state job.
> `-AllowPartialComparison` is an explicit investigation-only override, not a safe
> unattended mode. Monitor and template baselines cannot use unsuccessful snapshots.
> Partial results retain warnings and extraction diagnostics.

> **BREAKING CHANGE in v3.0.0 — Graph writes now require an SDK retry setting.**
> Before any UTCM command creates, updates, or deletes a resource, run
> `Set-MgRequestContext -MaxRetry 0` in the same PowerShell process and Graph session.
> Without it, writes fail before being sent. This is required because the Graph SDK may
> replay a write after an ambiguous failure. UTCM still retries explicit HTTP 429
> throttling responses; it does not retry other write failures, whose outcome may be
> unknown. Inspect service state before deciding whether to retry. This process-wide
> setting also affects other Graph SDK calls in the process. Direct SDK setup calls are
> not guarded by UTCM.Tools. See [Safe Graph writes](#safe-graph-writes) for details.

## Breaking changes and migration

See the [versioned migration guide](BREAKING-CHANGES.md) for known breaking
changes, affected workflows, safe mitigations, and historical GitHub references.
The installed module also provides `Get-UTCMReleaseInfo` for its version and
new capabilities without connecting to Microsoft Graph.

An explicit interactive import displays a short what's-new notice once per
PowerShell session. To suppress it before importing, set
`$env:UTCM_HIDE_RELEASE_NOTICE = '1'`. The notice does not appear for
noninteractive imports or automatic command discovery and does not change
your tenant or connection. Remove the environment variable to re-enable it.
The notice is separate from warnings and errors about affected operations.

---

## Permissions

### Graph Connection (interactive user)

```powershell
# Full access (create snapshots, monitors, delete jobs)
Connect-MgGraph -Scopes "ConfigurationMonitoring.ReadWrite.All"

# Read-only access (list snapshots, view drifts, read monitors)
Connect-MgGraph -Scopes "ConfigurationMonitoring.Read.All"
```

> **New in v1.2.0:** `ConfigurationMonitoring.Read.All` is now supported as a least-privilege
> scope for read-only operations (listing snapshots, viewing drifts, reading monitors).
> Read-only cmdlets like `Get-UTCMDrift`, `Get-UTCMMonitor`, and `Get-UTCMMonitoringResult`
> automatically use this scope, as do snapshot listing/retrieval/export and comparisons of
> existing snapshots. Creating a current-state comparison snapshot still requires read/write access.

> **For setup / `Initialize-UTCM`:** `Application.ReadWrite.All` and
> `AppRoleAssignment.ReadWrite.All` are required. `RoleManagement.ReadWrite.Directory`
> is requested only when a selected workload needs an Entra directory role: `Teams` or
> `TeamsUser` (`Global Reader`), or `EntraAdministrativeUnits` or `EntraEntitlementManagement`
> (`Security Reader`). The signed-in operator also needs a supported role, such as
> Privileged Role Administrator, to assign those directory roles.
> `Directory.ReadWrite.All` is not requested. These are the operator's delegated scopes,
> not the workload application permissions assigned to the UTCM service principal.

Existing delegated connections are checked for sufficient scopes. A missing scope produces an error
with reconnect guidance; the module does not silently switch accounts, tenants, or environments.
An existing read/write scope satisfies the corresponding read scope. App-only and caller-supplied
token connections are retained; Microsoft Graph enforces their permissions. Reusing an existing
connection does not reduce its privileges: disconnect privileged setup sessions when finished.

### Session sign-in preferences

Set preferences once for this imported `UTCM.Tools` module instance:

```powershell
Set-UTCMAuthenticationPreference -TenantId $tenantId `
    -GraphAuthentication DeviceCode -ExchangeAuthentication DeviceCode
Get-UTCMAuthenticationPreference
Get-UTCMMonitor

# Reset only the Graph tenant, or restore all defaults:
Set-UTCMAuthenticationPreference -ClearTenantId
Set-UTCMAuthenticationPreference -Reset
```

Each Graph-backed command requests its own scopes. A preferred Graph tenant directs
new sign-ins and is checked against existing connections. A mismatch or missing
scope stops the command; the module never silently switches accounts or reconnects.
To change tenant or permissions, disconnect and reconnect explicitly. App-only and
caller-supplied-token sessions are retained and checked for the preferred tenant;
Graph enforces their permissions.

The separate Graph and Exchange method values are `Default` and `DeviceCode`.
`Default` keeps Graph interactive/WAM-capable sign-in and Exchange's interactive-first,
device-code fallback. `DeviceCode` explicitly selects that method for a new connection;
tenant policy or Conditional Access may block it. Explicit command options override
preferences for that call, including `-UseDeviceCode:$false` and
`-ExchangeUseDeviceCode:$false`; they do not change the stored preference.

Preferences do not sign in or change existing sessions. They reset when UTCM.Tools
is reloaded, including `Import-Module -Force`; the independently managed SDK
connection may remain active. Exchange's preference changes its sign-in method only:
it **does not verify that Exchange and Graph target the same tenant**.

### Safe Graph writes

**Migration required for v3.0.0:** after connecting to Graph and before running any UTCM
command that creates, updates, or deletes a resource, disable the Graph PowerShell SDK's
automatic retries in the current process:

```powershell
# Run once in each PowerShell process, after connecting to Graph.
Set-MgRequestContext -MaxRetry 0
```

This is a **breaking runtime behavior change**: without the setting, UTCM writes fail
before the request is sent. The module checks the SDK setting before each write; changing
it once in another terminal or process does not satisfy the check. Reads do not require
this migration and retain transient-error retries.

The shared helper retries explicit HTTP 429 responses, respecting `Retry-After` where
available. It does **not** retry other write failures, including timeouts and server
errors, because the service may already have applied the request. Check the monitor,
snapshot, or template state before retrying after such an error.

`Set-MgRequestContext` changes retry behavior for **all Microsoft Graph SDK traffic in
the current process**, not just UTCM. Keep it at zero while running UTCM writes; avoid
concurrent code changing the setting during a request. The check cannot eliminate that
process-wide race. Setup commands that call the SDK directly do not use the shared
helper and are not protected by this write guard.

### UTCM Service Principal Permissions

The UTCM service principal (`03b07b79-c5bc-4b5e-9bfa-13acf4a99998`) requires
workload-specific permissions. `Grant-UTCMWorkloadAccess` assigns the starter roles
below or the [explicit resource read grants](#grant-utcmworkloadaccess). Neither is
a guarantee of coverage for every type in a full preset. Consult the workload guides
for effective resource-specific requirements.

#### Graph App Roles

| Workload | Graph App Roles |
|---|---|
| **Entra** | `Policy.Read.All`, `Directory.Read.All` |
| **Exchange** | `Exchange.ManageAsApp` (on Office 365 Exchange Online resource) |
| **Intune** | `DeviceManagementConfiguration.Read.All`, `DeviceManagementRBAC.Read.All`, `DeviceManagementManagedDevices.Read.All`, `DeviceManagementApps.Read.All`, `DeviceManagementServiceConfig.Read.All`, `Group.Read.All` |
| **Security & Compliance** | `Exchange.ManageAsApp`, `InformationProtectionConfig.Read.All`, `Directory.Read.All` |
| **Teams** | `Organization.Read.All`, `TeamSettings.Read.All` |

#### Exchange Online RBAC Roles (scoped to the SP via `-App`)

| Workload | EXO Management Roles |
|---|---|
| **Exchange** | `View-Only Configuration`, `View-Only Recipients` |
| **Security & Compliance** | `View-Only Configuration`, `Security Reader` (EXO role, NOT the Entra directory role) |

> These are assigned via `New-ManagementRoleAssignment -App` and are scoped exclusively
> to the UTCM service principal -- no tenant-wide Entra directory roles are used for
> Exchange or S&C workloads.

#### Entra Directory Roles

| Workload | Directory Role | Why |
|---|---|---|
| **Teams** | `Global Reader` | Required by all UTCM Teams resources per [official docs](https://learn.microsoft.com/en-us/graph/utcm-teams-resources) |

> The existing default setup assigns `Global Reader` for Teams. The explicit
> Entra resource options below separately assign Entra `Security Reader`.

#### Required Modules

| Module | Required For |
|---|---|
| `Microsoft.Graph.Authentication` | All operations (Graph API calls) |
| `Microsoft.Graph.Applications` | Service-principal setup, workload app-role grants, setup inspection |
| `Microsoft.Graph.Identity.DirectoryManagement` | Teams directory-role setup |
| `ExchangeOnlineManagement` | `Grant-UTCMWorkloadAccess -Workloads Exchange` or `SecurityAndCompliance` (EXO RBAC setup) |

---

## Requirements

- PowerShell **7+**
- `Microsoft.Graph.Authentication` module:
  ```powershell
  Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
  ```
- `ExchangeOnlineManagement` (optional, for Exchange/S&C RBAC):
  ```powershell
  Install-Module ExchangeOnlineManagement -Scope CurrentUser
  ```

---

## Installation

### Per-User Installation (Recommended)

```powershell
$mod = Join-Path $HOME "Documents/PowerShell/Modules/UTCM.Tools"
New-Item -ItemType Directory -Path $mod -Force | Out-Null
Copy-Item -Path '.\UTCM.Tools\*' -Destination $mod -Recurse -Force
Import-Module UTCM.Tools -Force
```

### Verify Installation

```powershell
Import-Module UTCM.Tools -Force
Get-Command -Module UTCM.Tools
```

Expected: 28 exported functions.

The exported functions include comment-based help:

```powershell
Get-Help New-UTCMSnapshot -Full
Get-Help Get-UTCMTenantDriftReport -Examples
```

---

## Module Structure

```
UTCM.Tools/
+-- UTCM.Tools.psd1            # Module manifest
+-- UTCM.Tools.psm1            # Root module (strict mode + loader)
|
+-- Public/                    # Exported functions (31)
|   +-- Get-UTCMAuthenticationPreference.ps1
|   +-- Set-UTCMAuthenticationPreference.ps1
|   +-- Connect-UTCMGraph.ps1
|   +-- Enable-UTCM.ps1
|   +-- Grant-UTCMWorkloadAccess.ps1
|   +-- Initialize-UTCM.ps1
|   +-- Test-UTCMSetup.ps1
|   +-- Get-UTCMCapacityEstimate.ps1
|   +-- Get-UTCMTemplate.ps1
|   +-- Get-UTCMTemplateVersion.ps1
|   +-- New-UTCMTemplate.ps1
|   +-- New-UTCMTemplateVersion.ps1
|   +-- Update-UTCMTemplate.ps1
|   +-- Remove-UTCMTemplate.ps1
|   +-- Remove-UTCMTemplateVersion.ps1
|   +-- Get-UTCMAvailableSnapshot.ps1
|   +-- New-UTCMSnapshot.ps1
|   +-- Get-UTCMSnapshot.ps1
|   +-- Remove-UTCMSnapshot.ps1
|   +-- Get-UTCMPreset.ps1
|   +-- Compare-UTCMConfiguration.ps1
|   +-- Export-UTCMSnapshot.ps1
|   +-- New-UTCMDriftReport.ps1
|   +-- Get-UTCMTenantDriftReport.ps1
|   +-- Get-UTCMDrift.ps1
|   +-- New-UTCMMonitor.ps1
|   +-- Get-UTCMMonitor.ps1
|  +-- Update-UTCMMonitor.ps1
|  +-- Remove-UTCMMonitor.ps1
|   +-- Get-UTCMMonitoringResult.ps1
|   +-- ConvertTo-UTCMMonitorResource.ps1
|
+-- Private/                   # Internal helpers (not exported)
|   +-- Ensure-GraphConnection.ps1
|   +-- Invoke-GraphRequestWithRetry.ps1
|   +-- Get-UTCMCurrentStateSnapshot.ps1
|   +-- ConvertTo-NormalizedJson.ps1
|   +-- Presets.ps1
|   +-- Resolve-OutputPath.ps1
|   +-- Validate-Guid.ps1
|   +-- HtmlEncode.ps1
|   +-- Report.Model.ps1         # Report data shaping (pairing, property diff, items)
|   +-- Report.Html.ps1          # HTML builders, document shell, CSP hash
|   +-- Report.Assets.ps1        # Shared CSS and client script
|   +-- Write-Log.ps1
|
+-- Presets/                   # JSON-backed resource presets & allow-list
|   +-- resource-presets.json
|   +-- supported-resource-types.json
|
+-- Tests/                     # Pester 5 test suite
    +-- Compare-UTCMConfiguration.Tests.ps1
    +-- Export-UTCMSnapshot.Tests.ps1
    +-- Get-UTCMAvailableSnapshot.Tests.ps1
    +-- Get-UTCMDrift.Tests.ps1
    +-- Get-UTCMMonitor.Tests.ps1
    +-- Get-UTCMMonitoringResult.Tests.ps1
    +-- Get-UTCMSnapshot.Tests.ps1
    +-- Get-UTCMTenantDriftReport.Tests.ps1
    +-- New-UTCMDriftReport.Tests.ps1
    +-- New-UTCMMonitor.Tests.ps1
    +-- New-UTCMSnapshot.Tests.ps1
    +-- Remove-UTCMSnapshot.Tests.ps1
    +-- Report.Html.Tests.ps1
    +-- Report.Model.Tests.ps1
    +-- Report.Properties.Tests.ps1
    +-- Update-UTCMMonitor.Tests.ps1
```

---

## Quick Start

```powershell
# 1. Bootstrap UTCM (one-time)
Import-Module UTCM.Tools -Force
Initialize-UTCM -Workloads Entra,Exchange,Intune,SecurityAndCompliance,Teams

# 2. End the privileged setup session and connect for normal UTCM operations
Disconnect-MgGraph
Connect-MgGraph -Scopes "ConfigurationMonitoring.ReadWrite.All"
# Required by v3.0.0 before UTCM writes.
Set-MgRequestContext -MaxRetry 0

# 3. Create a baseline snapshot
$snap = New-UTCMSnapshot -DisplayName "Baseline March 2026"

# 4. Generate drift report against current tenant state
Get-UTCMTenantDriftReport -SnapshotId $snap.id -CompareToCurrent -Dashboard -OutputPath .\Reports -NoPrompt
```

---

## Command Reference

### `Get-UTCMReleaseInfo`

Returns the installed version, its release notes, and the migration guide link.
This command runs locally and requires no authentication.

```powershell
Get-UTCMReleaseInfo
```

### `Connect-UTCMGraph`

Connects explicitly for subsequent UTCM commands. New connections are process-scoped;
existing connections are reused and never silently replaced. Supply the minimum scopes
needed for the operations you intend to run:

```powershell
# Read snapshots, monitors, or drift
Connect-UTCMGraph -TenantId $tenantId -Scopes 'ConfigurationMonitoring.Read.All' -UseDeviceCode

# Create or change UTCM snapshots, monitors, or templates
Connect-UTCMGraph -TenantId $tenantId -Scopes 'ConfigurationMonitoring.ReadWrite.All' -UseDeviceCode

# Initialize Entra, Exchange, or Intune workload access
Connect-UTCMGraph -TenantId $tenantId -Scopes 'Application.ReadWrite.All','AppRoleAssignment.ReadWrite.All' -UseDeviceCode

# For Teams setup, also include RoleManagement.ReadWrite.Directory
```

Omit `-UseDeviceCode` for the default interactive sign-in, which uses WAM where
supported. A session created for `Test-UTCMSetup` may lack scopes needed by other
commands; reconnect explicitly with the necessary scopes instead of assuming they
will be added. Tenant policy and Conditional Access may block device-code sign-in.

---

### `Enable-UTCM`

Ensures the Microsoft-owned UTCM service principal exists in your tenant (idempotent).

```powershell
Enable-UTCM
```

---

### `Grant-UTCMWorkloadAccess`

Grants starter permissions or specific opt-in read permissions to the UTCM service
principal. The five starter options are the default; extra permissions are never
granted by selecting a snapshot preset.

**What it assigns per workload:**

| Workload | Graph App Roles | EXO RBAC | Entra Directory Role |
|---|---|---|---|
| Entra | `Policy.Read.All`, `Directory.Read.All` | -- | -- |
| Exchange | `Exchange.ManageAsApp` | `View-Only Configuration`, `View-Only Recipients` | -- |
| Intune | 6 Graph app roles (see Permissions section) | -- | -- |
| SecurityAndCompliance | `Exchange.ManageAsApp`, `InformationProtectionConfig.Read.All`, `Directory.Read.All` | `View-Only Configuration`, `Security Reader` | -- |
| Teams | `Organization.Read.All`, `TeamSettings.Read.All` | -- | `Global Reader` |

| Explicit opt-in (`-Workloads`) | TCM resource scope | Graph application permissions assigned | Entra role assigned |
|---|---|---|---|
| `EntraAuthenticationMethods` | [Authentication method and strength policies](https://learn.microsoft.com/en-us/graph/utcm-entra-resources#authenticationstrengthpolicy-resource-type) | `Policy.Read.AuthenticationMethod` | None |
| `EntraAdministrativeUnits` | [Administrative units](https://learn.microsoft.com/en-us/graph/utcm-entra-resources#administrativeunit-resource-type) | `AdministrativeUnit.Read.All`, `RoleManagement.Read.Directory` | `Security Reader` |
| `EntraEntitlementManagement` | [Access packages, assignment policies, catalogs, catalog resources, and connected organizations](https://learn.microsoft.com/en-us/graph/utcm-entra-resources#entitlementmanagementaccesspackage-resource-type) | `EntitlementManagement.Read.All` | `Security Reader` |
| `IntuneWindowsCompliance` | [Windows 10 compliance policies and compliance scripts](https://learn.microsoft.com/en-us/graph/utcm-intune-resources#devicecompliancepolicywindows10-resource-type) | `Group.Read.All`, `DeviceManagementConfiguration.Read.All`, `DeviceManagementScripts.Read.All` | None |
| `TeamsUser` | [Teams user settings](https://learn.microsoft.com/en-us/graph/utcm-teams-resources#user-resource-type) | `Organization.Read.All`, `Team.ReadBasic.All` | `Global Reader` |
| `AgentAndCopilot` | [Agent and Copilot preview](#beta-agent-copilot-and-templates) | `CopilotPolicySettings.Read` | None |

Several authentication method resources also require `Group.Read.All`, which the
existing `EntraAuthenticationMethods` option does not assign. Check the specific
resource's read row before expanding permissions. The opt-ins above do not assign
workload write grants or consent to delegated workload permissions.

```powershell
# Existing starter defaults (excludes all opt-ins)
Grant-UTCMWorkloadAccess

# Explicitly opt in to authentication strength and method policy read access
Grant-UTCMWorkloadAccess -Workloads EntraAuthenticationMethods

# Preview narrowly scoped additions; no authentication or tenant changes
Grant-UTCMWorkloadAccess -Workloads EntraAdministrativeUnits,IntuneWindowsCompliance -WhatIf

# Subset
Grant-UTCMWorkloadAccess -Workloads Entra,Exchange

# Exchange requires ExchangeOnlineManagement -- will prompt for EXO auth
Grant-UTCMWorkloadAccess -Workloads Exchange

# Explicitly select device code for a new Exchange connection
Grant-UTCMWorkloadAccess -Workloads Exchange -ExchangeUseDeviceCode
```

> **Note:** Exchange and S&C workloads require `ExchangeOnlineManagement` module.
> The function connects to EXO automatically (WAM first, device-code fallback).
> `-ExchangeUseDeviceCode` requires `Get-ConnectionInformation` (ExchangeOnlineManagement
> 3.0.0 or later) and PowerShell 7.0.3 or later for a new device-code sign-in. It
> reuses a single existing unprefixed Exchange session without checking its tenant.
> Neither path verifies that Graph and Exchange target the same tenant. Confirm
> the intended sessions yourself: setup may make Graph changes before Exchange
> authentication or role assignment fails.

---

### `Initialize-UTCM`

One-shot wrapper: runs `Enable-UTCM` then `Grant-UTCMWorkloadAccess`.

```powershell
Initialize-UTCM -Workloads Entra,Exchange,Intune,SecurityAndCompliance,Teams

# Offline preview: no Graph/Exchange connection or tenant changes
Initialize-UTCM -Workloads Entra,Teams -WhatIf

# Explicit Exchange device-code sign-in
Initialize-UTCM -Workloads Exchange -ExchangeUseDeviceCode

# Explicitly approved unattended setup
Initialize-UTCM -Workloads Entra -Confirm:$false
```

`Initialize-UTCM`, `Enable-UTCM`, and `Grant-UTCMWorkloadAccess` use high-impact confirmation.
Initialization obtains all selected setup scopes before making changes and confirms the overall
operation once. It accepts the same explicit read options as `Grant-UTCMWorkloadAccess`.
The default workload set remains all five starter workloads; select a subset to limit grants.

---

### `Test-UTCMSetup`

Inspects the UTCM service principal's app-role assignments and directory roles, and
checks the documented M365 Admin Services service principal prerequisite. It does not
provision either principal.

```powershell
Test-UTCMSetup
Test-UTCMSetup -IncludePreview  # also inspect the Agent/Copilot read application permission
# Optional tenant-directed interactive sign-in (WAM where supported)
Test-UTCMSetup -TenantId $tenantId
# Explicit alternative for accounts that cannot sign in through WAM
Test-UTCMSetup -TenantId $tenantId -UseDeviceCode
```

`-TenantId` accepts a nonempty directory tenant GUID and validates both existing and new
Graph contexts before diagnostic queries. `-UseDeviceCode` only selects how a **missing**
connection is established; it never replaces an existing connection or retries another
flow automatically. New connections created with either option are process-scoped.
Existing delegated connections must still have `Directory.Read.All` and `Application.Read.All`
(or permissions that imply them). Explicit options override session preferences for
this call; without options or preferences, sign-in behavior is unchanged.

---

### `Get-UTCMCapacityEstimate`

Estimates are based on **caller-supplied counts**, not queried tenant usage. Microsoft's
documented P1/P2 basic allowances include 30 monitors, 800 resource evaluations per day,
20,000 extracted resources per month, 12 visible snapshot jobs, and seven-day snapshot
retention. Entra ID Governance licenses can add daily evaluation and monthly extraction
capacity, so the basic resource limits are not universal tenant limits. Count resource
**instances**, not requested resource types.

```powershell
Get-UTCMCapacityEstimate -MonitorResourceCount 20,30 -ExistingSnapshotJobCount 11 `
  -ExtractedThisMonth 1000 -PlannedExtractionCount 200
```

Four daily evaluation cycles are assumed by default for the documented six-hour
schedule. No snapshot job is deleted automatically.

---

### `New-UTCMSnapshot`

Creates a new UTCM snapshot. Specify resources explicitly or select one or more presets.

| Parameter | Default | Description |
|---|---|---|
| `-Preset` | `TenantCore` | One or more effective preset names |
| `-Resources` | -- | Explicit resource identifiers, supplied instead of `-Preset` |
| `-DisplayName` | Auto-generated | Friendly name (alphanumeric + spaces only) |
| `-Description` | `"Baseline snapshot"` | Description |
| `-PollingIntervalSeconds` | `10` | Poll interval during job execution |
| `-NoWait` | off | Return the submitted job without polling |
| `-TimeoutSeconds` | no timeout | Maximum wait between polls |
| `-ApiVersion` | `v1.0` | Use `beta` only for an explicitly opted-in preview operation |

```powershell
New-UTCMSnapshot
New-UTCMSnapshot -Preset ExchangeCore
New-UTCMSnapshot -Resources 'microsoft.exchange.sharedmailbox','microsoft.exchange.transportrule'
New-UTCMSnapshot -DisplayName "Pre Change Audit 20260313"
$job = New-UTCMSnapshot -Preset ExchangeCore -NoWait
New-UTCMSnapshot -Preset ExchangeCore -TimeoutSeconds 300
```

Timeouts report the job ID and last observed status; they do not cancel the job or
interrupt an in-flight Graph request. Review existing jobs before retrying.

> **DisplayName constraint:** The UTCM API allows only letters, numbers, and spaces.
> Any special characters are automatically stripped before submission.

**Shipped preset coverage** (counts before local overrides):

| Preset | Resource types | API version | TCM service principal prerequisites |
|---|---|---|---|
| `TenantCore`, `EntraCore`, `ExchangeCore`, `IntuneCore`, `IntuneCore+Roles`, `TeamsCore`, `TeamsCore+Voice`, `SecCompCore`, `SecurityCore` | Existing curated subsets; `TenantCore` (15) is the default | `v1.0` by default | Selected workload read grants |
| `EntraFull` | 36 Entra types | `v1.0` by default | [Entra permissions and roles](https://learn.microsoft.com/en-us/graph/utcm-entra-resources) |
| `EntraAuthenticationMethods` | 10 authentication method and strength policy types | `v1.0` by default | `Policy.Read.AuthenticationMethod`; resource-specific group reads |
| `ExchangeFull` | 66 Exchange types | `v1.0` by default | [Exchange app permission and RBAC](https://learn.microsoft.com/en-us/graph/utcm-exchange-resources) |
| `IntuneFull` | 67 Intune types | `v1.0` by default | [Intune application permissions](https://learn.microsoft.com/en-us/graph/utcm-intune-resources) |
| `TeamsFull` | 51 Teams types | `v1.0` by default | [Teams permissions and Global Reader](https://learn.microsoft.com/en-us/graph/utcm-teams-resources) |
| `SecurityAndComplianceFull` | 24 Security and Compliance types | `v1.0` by default | [Security and Compliance permissions and roles](https://learn.microsoft.com/en-us/graph/utcm-securityandcompliance-resources) |
| `DefenderForOffice365` | 17 Exchange-backed threat-protection types | `v1.0` by default | Resource-specific Exchange permissions and RBAC |
| `Purview` | 21 compliance types: eDiscovery, classification, DLP, records/retention, and supervisory review | `v1.0` by default | Resource-specific Security and Compliance permissions and roles |
| `AllSupported`, `Full` | Same 244 reviewed stable resource types | `v1.0` by default | Read grants for all selected workloads |
| `AgentPreview`, `CopilotPreview`, `AgentAndCopilotPreview` | 3 Agent, 19 active Copilot, or all 22 | Explicit `beta` | `CopilotPolicySettings.Read` and applicable policy/licensing requirements |
| `FullWithBeta` | 266: `Full` plus `AgentAndCopilotPreview` | Explicit `beta` | All selected stable and preview workload read grants |

`DefenderForOffice365` and `Purview` are product-aligned subsets, not product-wide
inventories. Shared or ambiguous types remain in their parent workload presets.
Combine names with commas: `TeamsCore+Voice` is one literal name, not a combination
operator. Duplicate resource identifiers are removed case-insensitively in first-seen
order. A selection submits **one job on one endpoint**. The module does not split a
mixed request, switch versions, or silently remove incompatible types.

```powershell
# Inspect the effective list locally, including any configured preset overrides
Get-UTCMPreset -Name EntraFull,TeamsCore+Voice -Raw
Get-UTCMPreset -Name FullWithBeta

# Separate alternatives: create only the snapshot you intend to run
New-UTCMSnapshot -Preset EntraFull,TeamsCore+Voice
New-UTCMSnapshot -Preset Full
New-UTCMSnapshot -Preset FullWithBeta -ApiVersion beta
```

The catalogue is a shipped, reviewed list, **not runtime discovery**. It excludes 27
identifiers explicitly rejected by the v1.0 snapshot service during validation on
2026-10-21 (UTC). Request acceptance does not guarantee successful extraction of every
type; workload permissions and available resource instances still matter. A broad
snapshot can consume substantial extraction quota and does not grant workload access.
See [coverage evidence](UNSUPPORTED-RESOURCE-TYPES.md) and
[licensing and capacity](#get-utcmcapacityestimate).

`AllSupported` includes `microsoft.entra.authenticationstrengthpolicy`. Microsoft
documents `Policy.Read.AuthenticationMethod` as its TCM service principal read
permission; select `EntraAuthenticationMethods` explicitly when granting that access.
One v1.0 test-tenant snapshot extracted authentication strength policies successfully;
this does not establish support or permissions for other resources or tenants.

See [Unsupported snapshot resource types and coverage notes](UNSUPPORTED-RESOURCE-TYPES.md)
for every exclusion, the evidence boundaries, maintenance guidance, and Microsoft Learn
references. The local warn-only allow-list now covers the same 244 types; it does not
override service-side validation.

---

### `Get-UTCMAvailableSnapshot`

Lists all available UTCM snapshot jobs. Now returns enriched metadata including
`createdBy` (who created the snapshot), `resources` (which resource types were included),
and `tenantId`.

```powershell
Get-UTCMAvailableSnapshot
Get-UTCMAvailableSnapshot -DownloadableOnly
Get-UTCMAvailableSnapshot -AsJson
```

---

### `Get-UTCMSnapshot`

Retrieves a snapshot job by ID. Use `-IncludeItems` to download the full configuration payload.

```powershell
Get-UTCMSnapshot -SnapshotId <GUID>
Get-UTCMSnapshot -SnapshotId <GUID> -IncludeDetails    # includes errorDetails, resourceLocation
Get-UTCMSnapshot -SnapshotId <GUID> -IncludeItems       # downloads and attaches configurationItems
Get-UTCMSnapshot -SnapshotId <GUID> -IncludeItems -AsJson
```

> Use `-IncludeDetails` on `partiallySuccessful` snapshots to see the service's extraction
> error messages. `New-UTCMSnapshot` now returns this rich terminal metadata and warns on
> partial completion; retrieving or exporting a partial artifact remains supported.
> Microsoft documents that `resources`, `resourceLocation`, and `errorDetails`
> [require explicit `$select`](https://learn.microsoft.com/en-us/graph/api/resources/configurationsnapshotjob?view=graph-rest-1.0).
> Job reads select these fields when needed and request evolvable enum members so
> `partiallySuccessful` is not hidden behind `unknownFutureValue`.

**Item normalization:** `-IncludeItems` handles both UTCM payload shapes and returns a
consistent `configurationItems` array where each item has `id`, `displayName`, `type`, and
`data`. The original payload is also attached as `rawConfiguration` for power users.
When present, `resourceVersion` is preserved on the normalized item.

| Raw payload field | Normalized to |
|---|---|
| `resources[].resourceType` / `type` | `type` |
| `resources[].properties` / `data` | `data` |
| `id` / `resourceInstanceIdentifier` / `properties.Id\|Identity\|Guid\|ObjectId` | `id` |
| `displayName` | `displayName` |

---

### `Get-UTCMPreset`

Lists preset names or inspects the combined effective resource list. This command
does not authenticate, even for preview presets.

```powershell
Get-UTCMPreset                          # list all preset names
Get-UTCMPreset -Name ExchangeCore       # show resources in preset
Get-UTCMPreset -Name TenantCore -Raw    # raw string array
Get-UTCMPreset -Name EntraFull,TeamsCore+Voice -Raw
Get-UTCMPreset -Name FullWithBeta -Raw
```

Preset precedence remains **built-in defaults → shipped JSON → machine override → user override**.
On Windows the override locations are `%ProgramData%\UTCM.Tools\resource-presets.json` and
`%AppData%\UTCM.Tools\resource-presets.json`.

Machine-wide overrides are loaded only after ownership and ACL validation. The file and its containing
directory must be owned by Administrators, SYSTEM, or TrustedInstaller, with no write grants to other
principals. Ancestors must also have trusted ownership and must not permit untrusted replacement or
permission changes. Reparse points are rejected. An administrator must provision this location securely;
the module never changes filesystem permissions automatically. Validation is conservative (an untrusted
write allow-rule is rejected even if another rule denies it), and inability to establish trust stops
preset loading with an error rather than silently falling back.

Per-user overrides retain their existing behavior. Overrides that replace an existing preset emit a
warning; inspect the effective resources before taking a snapshot. Shipped groups
are derived from shipped data, so overriding a component does not change a dependent
shipped group. For example, overriding `AllSupported` alone does not change `Full`;
override `Full` directly or explicitly compose the effective workload presets.
An override cannot remove a shipped preview name's beta requirement. A custom preset
or explicit resource list with Agent or Copilot types also requires `-ApiVersion beta`.
Absent Windows environment paths
are omitted rather than passed to `Join-Path`; no new non-Windows override locations are introduced.

---

### `Compare-UTCMConfiguration`

Compares two snapshots or a baseline against current tenant state.

```powershell
# Compare two snapshots
Compare-UTCMConfiguration -BaselineSnapshotId <GUID> -CompareSnapshotId <GUID>

# Compare baseline to current tenant state
Compare-UTCMConfiguration -BaselineSnapshotId <GUID>

# Investigation only: explicitly accept incomplete extraction, with warnings
Compare-UTCMConfiguration -BaselineSnapshotId <GUID> -CompareSnapshotId <GUID> `
  -AllowPartialComparison

# Compare durable metadata bundles, including after service jobs expire
Compare-UTCMConfiguration -BaselinePath .\exports\Snapshot-<GUID>.bundle.json `
  -ComparePath .\exports\Snapshot-<OTHER_GUID>.bundle.json
```

Archive comparisons require succeeded jobs, known matching tenant IDs, and identical
original requested resource scopes. `-AllowPartialComparison` cannot override those
requirements. An archive compared to current state must match the connected tenant
before a new job is created. JSON object keys are normalized recursively; array order,
scalar values and case-sensitive differences remain significant.

Default current-state scope comes from the baseline job's original **`resources` request
list**, not just the types that returned instances. Previously empty types are included,
and a successful snapshot with no items can still be compared. If requested-scope metadata
is unavailable, the command fails instead of silently narrowing coverage; use
`Get-UTCMTenantDriftReport -CompareResources ...` or `-ComparePreset ...` to choose an
explicit scope.

Both comparison entry points reject partial snapshots by default, including when comparing
two existing IDs. The override admits only `partiallySuccessful`, never failed, running,
or unknown statuses. Its warning is emitted even for an empty diff: missing/added rows can
be extraction failures, and **no differences observed does not prove absence of drift**.
`-NoPrompt` does not bypass these checks. Original scope is not proof of extraction success;
a requested type with no instances is not automatically a failed type.

---

### `Export-UTCMSnapshot`

Downloads and exports a snapshot to JSON, CSV, and/or HTML (all three by default).

`-Path` is always a **directory** (created if missing). Files are named `Snapshot-{jobId}.{ext}`.

| Parameter | Default | Description |
|---|---|---|
| `-Snapshot` | *(mandatory)* | Snapshot job object or GUID |
| `-Path` | *(mandatory)* | Output directory |
| `-Format` | `JSON,CSV,HTML` | Which formats to write |
| `-Raw` | — | Write full JSON payload instead of just `configurationItems` |
| `-IncludeMetadata` | — | Also write a durable snapshot bundle containing job metadata and normalized items |
| `-TimeoutSeconds` | no timeout | Maximum wait between polls for a pending job |
| `-ApiVersion` | `v1.0` | Route job reads through `beta` when explicitly requested |
| `-SplitByResourceType` | — | One JSON file per resource under `{workload}/{type}/` (ignores `-Format`) |
| `-Overwrite` | — | Overwrite existing files |

```powershell
# All three formats (default)
Export-UTCMSnapshot -Snapshot $snap -Path .\exports

# JSON only
Export-UTCMSnapshot -Snapshot $snap -Path .\exports -Format JSON

# Include the original requested scope and tenant for later archive comparisons
Export-UTCMSnapshot -Snapshot $snap -Path .\exports -Format JSON -IncludeMetadata

# CSV + HTML
Export-UTCMSnapshot -Snapshot $snap -Path .\exports -Format CSV,HTML

# By snapshot ID
Export-UTCMSnapshot -Snapshot 99452b34-8a9f-49fb-bdc2-744cbdea7654 -Path .\exports

# Split into per-resource JSON files
Export-UTCMSnapshot -Snapshot $snap -Path .\exports -SplitByResourceType
```

**Output formats:**
- **JSON** — `configurationItems` array (or full payload with `-Raw`)
- **CSV** — One row per resource with `Id`, `DisplayName`, `Type`, `Workload`, and `Data` (full
  configuration JSON, compact). Formula-like text cells are protected as described below; use JSON
  when exact original text values are required.
- **HTML** — Self-contained report (see [HTML reports](#html-reports)): summary cards and workload distribution,
  search across ID, name, type, workload **and property values**, workload tabs and type filters, items grouped by
  workload (or a flat paged view), column chooser, and expandable configuration property tables with raw JSON. Empty snapshots
  (for example a `partiallySuccessful` job with no data) show an explicit message.

**Partial exports:** every format (including split JSON and raw artifacts) retains the job's
status, original requested `resources`, and complete `errorDetails` in
`Snapshot-{jobId}.diagnostics.json` beside the export. Partial HTML also shows an encoded
extraction-warning panel. The sidecar is separate from the existing JSON/CSV data shapes
and is not added to the returned snapshot-file path list. Use `-Overwrite` to replace an
existing diagnostics file. Treat diagnostics as confidential tenant data too.
Empty snapshots write valid `[]` JSON and a header-only CSV, rather than empty/invalid data
files; `-Raw` preserves top-level array shape, including zero or one resource.
The additional `Snapshot-{jobId}.bundle.json` contains sensitive tenant configuration
and metadata; protect it like the original export. A bundle from a partial job can be
retained for investigation but cannot be used for archive comparison.

---

### `New-UTCMDriftReport`

Generates a self-contained HTML report and a CSV from a diff result.

| Parameter | Default | Description |
|---|---|---|
| `-Diff` | *(mandatory)* | Output from `Compare-UTCMConfiguration` (may be empty) |
| `-SnapshotId` | *(mandatory)* | Baseline snapshot GUID (used in report title) |
| `-OutputPath` | `.\` | Output directory |
| `-CurrentItems` | — | Array of current-state `configurationItems` for the full-state section |
| `-SnapshotDiagnostics` | — | Baseline and comparison job metadata; supplied automatically by the end-to-end workflow |
| `-Open` | — | Open the HTML report in the default browser |

**What the HTML report contains:**
1. **Drift summary** — cards for *Resources with drift*, *Changed*, *Missing in current* and *Added in current*,
   a workload and resource-type distribution, and a searchable, filterable, sortable, paged table.
   A resource that was **modified** is reported **once as Changed**, with a **Property / Baseline / Current**
   comparison; the full JSON is a secondary *Raw JSON* detail. If nothing drifted, the report says
   **"No drift detected"** for a complete comparison. Known-incomplete comparisons instead
   show a prominent warning and **"No differences observed in the extracted data"**.
2. **Full current state** — every item from the current snapshot (shown when `-CurrentItems` is supplied).

> **Counts:** `Compare-UTCMConfiguration` represents a modified resource as two rows (baseline and current).
> The report pairs them, so `Added`, `Missing` and `Changed` count *resources*. The companion CSV
> still has one row per diff row (`Id`, `DisplayName`, `Type`, `DriftType`, `NormalizedData`);
> formula-like text cells are protected for spreadsheet safety.

```powershell
$diff = Compare-UTCMConfiguration -BaselineSnapshotId <GUID>
New-UTCMDriftReport -Diff $diff -SnapshotId <GUID> -OutputPath .\Reports

# Include full current state
$current = Get-UTCMSnapshot -SnapshotId <CURRENT_GUID> -IncludeItems
New-UTCMDriftReport -Diff $diff -SnapshotId <GUID> -OutputPath .\Reports `
  -CurrentItems $current.configurationItems
```

Returns a `PSCustomObject` with `HtmlPath`, `CsvPath`, `Added`, `Missing`, `Changed`, and `Opened` properties.
Available job metadata is also written to `UTCM-Drift-Report-{baselineId}.diagnostics.json`.
The end-to-end workflow supplies both jobs; when manually rendering an explicitly allowed
partial diff, pass both detailed jobs with `-SnapshotDiagnostics @($baseline, $current)`.
This preserves both statuses, original scopes, and service errors without changing CSV
columns or the return object. The sidecar is refreshed with each report so an older partial
run cannot leave stale diagnostics beside a newer complete report.

---

## HTML reports

Both HTML outputs (`New-UTCMDriftReport`, `Export-UTCMSnapshot -Format HTML`) share one design.

| Area | Behavior |
|---|---|
| **Self-contained** | One file. No libraries, CDN, fonts or network calls. A Content-Security-Policy pins the report's own script and style by hash and blocks everything else. |
| **Find things** | Workload tabs, resource-type filters scoped to the selected workload, search (ID, name, type, workload and property values), status chips, sorting, paging (25/50/100/250 rows), expand/collapse. |
| **Read things** | Snapshot and current-state configuration details use property/value tables for nested values, with full raw JSON available separately. Drift details retain baseline/current comparisons. Status is shown by icon **and** text **and** border style, never color alone. |
| **Theme** | Choose **System** (default), **Light**, **Dark**, or **Custom**. Reports use blue accents by default; Custom lets you pair a light or dark background with Blue or Monochrome. The choice is kept in the report URL so it survives a reload and is included in **Copy link**. |
| **Tools** | Column chooser, **Download** CSV/JSON (filtered or all), **Copy** buttons, **Copy link** (filters, sort and columns are kept in the URL after `#`). |
| **Accessible** | Semantic tables, labelled controls, visible focus, keyboard operable, screen-reader result announcements, responsive down to 320 px, forced-colors support. |
| **Print / PDF** | Toolbar and raw JSON are hidden; the current filter is printed; changed rows print a compact "property: old → new" summary. |
| **Without JavaScript** | All rows and details are readable; search, filters and paging need JavaScript. |

**Downloads from the report:** the drift CSV matches the CSV file the cmdlet writes. Snapshot CSV uses the same
columns as the CSV export (`Id`, `DisplayName`, `Type`, `Workload`, `Data`); the JSON download contains the
normalized `{ id, displayName, type, workload, data }` items.

**Spreadsheet safety (v1.4.1):** both cmdlet CSV exports and browser CSV downloads prefix text cells
starting with `=`, `+`, `-`, or `@` (including after leading ASCII spaces, tabs, or line breaks), or
starting with a tab/CR/LF, with an apostrophe. CSV quoting alone does not prevent formula interpretation.
Column names, row counts, and ordinary cell values are unchanged, but potentially dangerous cells
intentionally differ from their source text. JSON downloads/exports, displayed values, and copy buttons
retain original data. Existing HTML files must be regenerated to receive this protection.
Report metadata attributes encode carriage returns, line feeds, and tabs as character references,
so HTML parsing does not change their values in browser CSV/JSON downloads.

**Large snapshots:** HTML size and generation time depend on the number and complexity of resource
properties. Groups start collapsed above 500 items and rows are paged. Each property table shows
at most 500 entries; use the raw JSON detail or JSON export for the complete configuration.
For analysis at scale, prefer the CSV or JSON export.

**Browser support:** current versions of Edge, Chrome and Firefox. Safari is supported on a best-effort basis
(verified only with Playwright's WebKit build, not on macOS/iOS). Safari may log harmless Content-Security-Policy
console messages for its native drop-down lists.

**Privacy:** reports contain full tenant configuration. Treat them as confidential; the report header says so.

---

### `Get-UTCMTenantDriftReport`

End-to-end drift pipeline: select baseline -> compare to current -> generate report.

When `-CompareToCurrent` is used, the function creates a fresh "current state" snapshot
and compares it to the baseline. By default it uses the **same resource types** as the
baseline's original request, **including types with no captured instances**. You can override
this with `-ComparePreset` or `-CompareResources`; explicit resources take precedence.
If original scope is unavailable, supply one of these selectors explicitly.

Both baseline and current extraction must succeed. A partial baseline prevents the second
job from being created. `-AllowPartialComparison` permits investigative comparisons only:
warnings, an incomplete-report banner, and diagnostics remain visible even when no
differences are found. Downloading/exporting the baseline alone does not require this override.

In interactive mode (no `-NoPrompt`), a numbered menu of available presets is shown so
you can pick a different resource scope for the comparison.

| Parameter | Default | Description |
|---|---|---|
| `-SnapshotId` | *(interactive)* | Baseline snapshot GUID (prompted if omitted) |
| `-CompareToCurrent` | — | Create a current-state snapshot and compare |
| `-CreateSnapshot` | off | Create a fresh baseline rather than selecting an existing snapshot |
| `-SnapshotPreset` | `TenantCore` | One or more baseline presets, only with `-CreateSnapshot` |
| `-ComparePreset` | — | One or more presets for the comparison snapshot; explicit resources take precedence |
| `-CompareResources` | — | Explicit resource identifiers for comparison |
| `-AllowPartialComparison` | off | Investigation-only override for partial extraction; results remain conspicuously incomplete |
| `-Dashboard` | — | Generate HTML drift report |
| `-ExportJson` | — | Export baseline snapshot to JSON |
| `-OutputPath` | `.\` | Output directory |
| `-NoPrompt` | — | Non-interactive (CI-friendly) |
| `-TimeoutSeconds` | no timeout | Maximum wait for each newly created or exported job |
| `-ApiVersion` | `v1.0` | Explicitly use `beta` for every service operation in the workflow |

```powershell
# Interactive: select baseline, choose preset for comparison
Get-UTCMTenantDriftReport -CompareToCurrent -Dashboard

# Same resources as baseline, no prompts
Get-UTCMTenantDriftReport `
  -SnapshotId <GUID> `
  -CompareToCurrent `
  -Dashboard `
  -OutputPath .\Reports `
  -NoPrompt

# Compare using a specific preset
Get-UTCMTenantDriftReport `
  -SnapshotId <GUID> `
  -CompareToCurrent `
  -ComparePreset ExchangeCore `
  -Dashboard

# Create a scoped baseline, then compare the same requested types in a second job
Get-UTCMTenantDriftReport `
  -CreateSnapshot `
  -SnapshotPreset EntraFull,TeamsCore+Voice `
  -CompareToCurrent `
  -ExportJson `
  -Dashboard `
  -OutputPath .\Reports `
  -NoPrompt
```

For an intentionally partial investigation, add `-AllowPartialComparison` to the command.
Do not use the resulting counts, missing rows, or empty diff as definitive unattended
drift conclusions. Review the diagnostics and obtain successful snapshots before doing so.

---

### `Remove-UTCMSnapshot`

Deletes a snapshot job and its associated artifact.

```powershell
Remove-UTCMSnapshot -SnapshotId <GUID>

# Review failed jobs, then preview deletion of an explicitly selected job
Get-UTCMAvailableSnapshot -Status failed
Remove-UTCMSnapshot -SnapshotId <GUID> -WhatIf
```

> Requires `ConfigurationMonitoring.ReadWrite.All`. Has `ConfirmImpact = 'High'`; use `-Confirm:$false` to suppress.

---

### `Get-UTCMDrift`

Queries the UTCM API for **server-side property-level drift data**. Returns granular information
about which properties drifted from their desired baseline values, including `currentValue` and
`desiredValue` for each property.

| Parameter | Default | Description |
|---|---|---|
| `-MonitorId` | — | Filter drifts to a specific monitor GUID |
| `-DriftId` | — | Retrieve one drift by ID instead of listing |
| `-Status` | — | `active` or `fixed` |
| `-ResourceType` | — | Filter by resource type (e.g., `microsoft.exchange.accepteddomain`) |
| `-Top` | — | Limit to N most recent drifts |
| `-IncludeDetails` | — | Include `driftedProperties` and `resourceInstanceIdentifier` |
| `-IncludeTenant` | — | Include `tenantId` in the default output |
| `-AsJson` | — | Return as JSON string |

```powershell
# List all active drifts
Get-UTCMDrift -Status active

# Get full drift details with property-level changes
Get-UTCMDrift -IncludeDetails

# Drifts for a specific monitor
Get-UTCMDrift -MonitorId <GUID> -IncludeDetails -AsJson

# Filter by resource type
Get-UTCMDrift -ResourceType 'microsoft.exchange.accepteddomain' -IncludeDetails
```

> Uses `ConfigurationMonitoring.Read.All` (least privilege). The `-IncludeDetails` switch
> exposes `driftedProperties` (array of `propertyName`, `currentValue`, `desiredValue`)
> and `resourceInstanceIdentifier` (helps identify exact resource instances).

---

### `New-UTCMMonitor`

Creates a **configuration monitor** that runs automatically every 6 hours to detect drift
from a defined baseline. Monitors are triggered at fixed GMT times: 6 AM, 12 PM, 6 PM, 12 AM.

The baseline can be supplied three ways:

- **`-BaselineResources`** — explicit hashtables (`FromResources` parameter set).
- **`-SnapshotId`** — reuse an existing UTCM snapshot as the desired state
  (`FromSnapshot` parameter set). Internally calls `Get-UTCMSnapshot -IncludeItems`
  and pipes the items through `ConvertTo-UTCMMonitorResource`. The job must have succeeded.
- **`-TemplateId` and `-TemplateVersion`** — use a pinned preview template version
  with `-ApiVersion beta`, instead of an inline baseline.

| Parameter | Default | Description |
|---|---|---|
| `-DisplayName` | *(mandatory)* | Friendly name for the monitor |
| `-Description` | — | Optional description |
| `-BaselineDisplayName` | `"{DisplayName} Baseline"` | Name for the baseline |
| `-BaselineDescription` | — | Optional description for the baseline |
| `-BaselineResources` | *(mandatory in `FromResources`)* | Array of hashtables with `displayName`, `resourceType`, `properties` |
| `-SnapshotId` | *(mandatory in `FromSnapshot`)* | GUID of a snapshot to convert into the baseline |
| `-ResourceType` | — | (`FromSnapshot`) Resource-type allow-list |
| `-Identity` | — | (`FromSnapshot`) Item-id allow-list |
| `-IncludeProperty` | — | (`FromSnapshot`) Property allow-list per resource |
| `-ExcludeProperty` | — | (`FromSnapshot`) Property deny-list per resource |
| `-Parameters` | — | Optional key-value pairs for baseline parameters |

```powershell
# Explicit baseline
$resources = @(
    @{
        displayName  = 'Accepted Domain'
        resourceType = 'microsoft.exchange.accepteddomain'
        properties   = @{
            Identity   = 'contoso.onmicrosoft.com'
            DomainType = 'InternalRelay'
            Ensure     = 'Present'
        }
    },
    @{
        displayName  = 'TestSharedMailbox'
        resourceType = 'microsoft.exchange.sharedmailbox'
        properties   = @{
            DisplayName = 'TestSharedMailbox'
            Alias       = 'testSharedMailbox'
            Ensure      = 'Present'
        }
    }
)
New-UTCMMonitor -DisplayName 'Exchange Monitor' -Description 'Monitor Exchange config' -BaselineResources $resources

# Baseline sourced from an existing snapshot, filtered to one resource type
New-UTCMMonitor -DisplayName 'Shared Mailbox Monitor' `
    -SnapshotId <GUID> `
    -ResourceType microsoft.exchange.sharedmailbox

# Baseline from a snapshot, keeping only specific properties
New-UTCMMonitor -DisplayName 'Domain Monitor' `
    -SnapshotId <GUID> `
    -ResourceType microsoft.exchange.accepteddomain `
    -IncludeProperty Identity,DomainType,Ensure
```

> The monitor's baseline defines the **desired state** for each property. When the API
> detects a property has a different value, it records a drift. Use `Get-UTCMDrift` to view.
> Updating a monitor's baseline deletes its previously generated monitoring results and
> detected drifts; export any needed history before updating.

---

### `ConvertTo-UTCMMonitorResource`

Converts UTCM snapshot items into the `BaselineResources` hashtables consumed by
`New-UTCMMonitor`. Useful when you want to inspect or edit the converted resources
before creating a monitor, or build a monitor directly from a snapshot in one pipeline.

| Parameter | Default | Description |
|---|---|---|
| `-InputObject` | *(pipeline)* | A snapshot object (with `configurationItems`) or individual normalized items |
| `-SnapshotId` | — | GUID to fetch a snapshot inline via `Get-UTCMSnapshot -IncludeItems` |
| `-ResourceType` | — | Resource-type allow-list |
| `-Identity` | — | Item-id allow-list |
| `-IncludeProperty` | — | Property allow-list per resource |
| `-ExcludeProperty` | — | Property deny-list (applied after `-IncludeProperty`) |
| `-DisplayNameTemplate` | — | Template with `{displayName}`, `{id}`, `{type}` tokens |

```powershell
# Pipeline: snapshot -> resources -> monitor
$resources = Get-UTCMSnapshot -SnapshotId <GUID> -IncludeItems |
             ConvertTo-UTCMMonitorResource -ResourceType microsoft.exchange.sharedmailbox
New-UTCMMonitor -DisplayName 'Shared Mailbox Monitor' -BaselineResources $resources

# Direct: fetch + convert via SnapshotId
ConvertTo-UTCMMonitorResource -SnapshotId <GUID> `
    -ResourceType microsoft.exchange.accepteddomain `
    -IncludeProperty Identity,DomainType,Ensure
```

Each emitted hashtable has the exact shape `New-UTCMMonitor -BaselineResources` expects:

```powershell
@{
    displayName  = '<resource display name>'
    resourceType = '<utcm resource type>'
    properties   = @{ <key> = <value>; ... }
}
```

`resourceVersion` is also retained when supplied. For the reviewed beta Agent/Copilot
types, missing versions are filled as `1`; future unreviewed types are not assigned an
assumed version. Individual items and statusless aggregate snapshots cannot establish
source completeness; statusless aggregates produce a warning.

---

### `Get-UTCMMonitor`

Lists or retrieves configuration monitors.

```powershell
# List all monitors
Get-UTCMMonitor

# Get a specific monitor with its baseline
Get-UTCMMonitor -MonitorId <GUID> -IncludeBaseline
Get-UTCMMonitor -MonitorId <GUID> -IncludeTemplate -ApiVersion beta

# Active monitors as JSON
Get-UTCMMonitor -Status active -AsJson
```

---

### `Get-UTCMMonitoringResult`

Retrieves the history of monitor runs, including drift counts, run status, and errors.

| Parameter | Default | Description |
|---|---|---|
| `-MonitorId` | — | Filter to a specific monitor GUID |
| `-ResultId` | — | Retrieve one monitoring result by ID instead of listing |
| `-RunStatus` | — | `successful`, `partiallySuccessful`, or `failed` |
| `-Since` | — | Only results after this datetime (UTC) |
| `-Top` | — | Limit to N most recent results |
| `-IncludeDetails` | — | Include `errorDetails` |
| `-IncludeTenant` | — | Include `tenantId` in the default output |
| `-AsJson` | — | Return as JSON string |

```powershell
# All recent monitoring results
Get-UTCMMonitoringResult

# Failed runs in the last week with error details
Get-UTCMMonitoringResult -RunStatus failed -Since (Get-Date).AddDays(-7) -IncludeDetails

# Results for a specific monitor
Get-UTCMMonitoringResult -MonitorId <GUID> -Top 10
```

---

## Beta Agent, Copilot, and templates

Graph `v1.0` remains the default. Pass `-ApiVersion beta` on each preview operation;
the module does not change a global Graph endpoint. Beta APIs can change and are not
supported by Microsoft for production applications.

Microsoft currently documents 3 Agent and 20 Copilot beta resource types for
snapshots and monitoring. The exact shipped resource lists are in
[`resource-presets.json`](UTCM.Tools/Presets/resource-presets.json): `AgentPreview`
contains the 3 Agent types and `CopilotPreview` contains the 19 applicable Copilot
types. Microsoft documents `microsoft.copilot.videogeneration` as deprecated and
no longer applicable; it is deliberately excluded. Recheck the Microsoft references
below for changes to this inventory.

`AgentAndCopilotPreview` combines the two preview presets, and `FullWithBeta` adds
those resources to the 244-type stable catalogue. `Full` and `AllSupported` do not
include preview types. The TCM service principal needs the **Microsoft Graph `CopilotPolicySettings.Read` application
permission** for these snapshots and monitors. To grant it explicitly, use
`Grant-UTCMWorkloadAccess -Workloads AgentAndCopilot`; this workload is not included
in the default setup. Review [Microsoft's authentication guidance](https://learn.microsoft.com/en-us/graph/utcm-authentication-setup)
and verify with `Test-UTCMSetup -IncludePreview`. Copilot settings configured in
group-level Office Cloud Policy Service policies are incompatible with TCM for the
same Copilot setting; use tenant-level policies for those settings. This restriction
does not apply to Agent settings.

Copilot baseline `properties.value` values are strings, with allowed values varying by
setting. Agent resources instead use the documented nested `properties.valueObject`.
See Microsoft's [Copilot](https://learn.microsoft.com/en-us/graph/utcm-copilot-resources)
and [Agent](https://learn.microsoft.com/en-us/graph/utcm-agent-resources) resource guides
for the supported fields and values.

### API version and caller permissions

| Commands | Version selection | Graph caller permission |
|---|---|---|
| `New-UTCMSnapshot`, `Remove-UTCMSnapshot` | Default `v1.0`; explicit `beta` | `ConfigurationMonitoring.ReadWrite.All` |
| `Get-UTCMAvailableSnapshot`, `Get-UTCMSnapshot`, `Export-UTCMSnapshot` | Default `v1.0`; explicit `beta` for job reads, polling and metadata refresh. Download links are used as issued. | `ConfigurationMonitoring.Read.All` |
| `Compare-UTCMConfiguration`, `Get-UTCMTenantDriftReport`, `New-UTCMDriftReport`, `ConvertTo-UTCMMonitorResource` | Default `v1.0`; explicit `beta` for all nested TCM calls. Bundle-to-bundle comparison and conversion from local snapshot items do not call Graph. | `ConfigurationMonitoring.Read.All` for reads; `ConfigurationMonitoring.ReadWrite.All` if creating a baseline or current-state job |
| `Get-UTCMMonitor`, `Get-UTCMDrift`, `Get-UTCMMonitoringResult` | Default `v1.0`; explicit `beta`. Template expansion is beta only. | `ConfigurationMonitoring.Read.All` |
| `New-UTCMMonitor`, `Update-UTCMMonitor`, `Remove-UTCMMonitor` | Default `v1.0`; explicit `beta`. Beta creates `monitorOnly` monitors; updates require an existing `monitorOnly` monitor. Template-linked creation is beta only. | `ConfigurationMonitoring.ReadWrite.All` |
| `Get-UTCMTemplate`, `Get-UTCMTemplateVersion` | Explicit `beta` only | `ConfigurationMonitoring.Read.All` |
| `New-UTCMTemplate`, `Update-UTCMTemplate`, `Remove-UTCMTemplate`, `New-UTCMTemplateVersion`, `Remove-UTCMTemplateVersion` | Explicit `beta` only | `ConfigurationMonitoring.ReadWrite.All` |

These are **caller** permissions, separate from the privileges needed by the setup
operator and the TCM service principal's workload permissions. See the Graph API
references for [v1.0](https://learn.microsoft.com/en-us/graph/api/resources/unified-tenant-configuration-management-api-overview?view=graph-rest-1.0)
and [beta](https://learn.microsoft.com/en-us/graph/api/resources/unified-tenant-configuration-management-api-overview?view=graph-rest-beta).
The module does not implement remediation, `applyOnce`, or the snapshot-baseline
list operation. Templates are operations, not additional snapshot resource types.
Microsoft's beta remediation and monitor documentation imposes **delegated-only**
restrictions for remediation and `applyOnce` despite broader caller permission
tables. These operations also require separate **TCM workload delegated permissions
and signed-in user roles**, for example `CopilotPolicySettings.ReadWrite` and AI
Administrator for Agent/Copilot. See the
[resource-by-resource write permissions](https://learn.microsoft.com/en-us/graph/utcm-remediation-applyonce-resources).
Some beta method pages list US Government availability while the general overview
describes global-cloud-only availability. Verify each endpoint; the module does not
establish national-cloud support.

### Example beta snapshot and monitoring workflow

```powershell
# Preview the optional application permission grant before making changes.
Grant-UTCMWorkloadAccess -Workloads AgentAndCopilot -WhatIf

# After separately granting required access and signing in with TCM write access:
Set-MgRequestContext -MaxRetry 0
Get-UTCMPreset -Name FullWithBeta -Raw  # offline inspection; start with a smaller scope below
$snap = New-UTCMSnapshot -Preset AgentAndCopilotPreview -ApiVersion beta -NoWait
Get-UTCMAvailableSnapshot -ApiVersion beta
Get-UTCMSnapshot -SnapshotId $snap.id -IncludeDetails -ApiVersion beta
# Export waits for the existing job and follows its service-issued download link.
Export-UTCMSnapshot -Snapshot $snap.id -Path .\Reports -Format JSON -ApiVersion beta

# After confirming extraction succeeded, compare using the original requested types.
# This creates a second snapshot job; inspect capacity before running it.
Get-UTCMTenantDriftReport -SnapshotId $snap.id -CompareToCurrent -Dashboard `
  -OutputPath .\Reports -NoPrompt -ApiVersion beta
$resources = @(ConvertTo-UTCMMonitorResource -SnapshotId $snap.id -ApiVersion beta)

# Optional: create and inspect an immutable template version, then pin a monitor.
$template = New-UTCMTemplate -DisplayName 'Preview baseline' -BaselineResources $resources -ApiVersion beta
Get-UTCMTemplate -TemplateId $template.id -IncludeBaseline -ApiVersion beta
Get-UTCMTemplateVersion -TemplateId $template.id -ApiVersion beta
New-UTCMMonitor -DisplayName 'Preview monitor' -TemplateId $template.id -TemplateVersion 1 -ApiVersion beta

# Preview a new version or a specific version deletion.
New-UTCMTemplateVersion -TemplateId $template.id -BaselineDisplayName 'Revised' `
  -BaselineResources $resources -ApiVersion beta -WhatIf
Remove-UTCMTemplateVersion -TemplateId $template.id -Version 1 -ApiVersion beta -WhatIf
```

`Update-UTCMTemplate` renames a template; `Remove-UTCMTemplate` explicitly deletes
the template and its versions. The service rejects deletion of referenced versions.
Each template has at most three immutable versions. A monitor remains pinned when a
new version is created; an explicitly requested `latest` is resolved only at creation.
No versions are automatically deleted and no existing monitors are rolled forward.
Beta monitor updates reject `applyOnce` and unknown modes.

### Workload grouping and snapshot evidence

Microsoft groups TCM resources by workload; portal location does not necessarily
match the resource namespace. `TenantCore`, `SecurityCore` and the other `*Core`
presets are curated subsets, not complete workload inventories. In particular,
Defender for Office 365 threat policies appear under `microsoft.exchange`, while
Microsoft's Defender and Purview references share `microsoft.securityandcompliance`
resources. The broad presets are not live discovery operations and do not imply
successful collection for each resource.

For **Entra**, the resource tables include distinct Conditional Access, directory
RBAC/PIM, authentication, and identity governance permissions. Don't treat the
starter `Entra` grants as covering all of them. For **Exchange** and Exchange-backed
**Defender for Office 365**, check the documented role groups and management roles
in addition to `Exchange.ManageAsApp`. For **Purview** and other Security and
Compliance types, Microsoft lists `Exchange.ManageAsApp` and resource-specific
Entra `Compliance Administrator` or `Security Reader` roles. These are not the
module's existing Exchange `Security Reader` management-role grant. Additional
Exchange/Defender/Purview roles are not granted automatically.

For **Intune**, `Group.Read.All` accompanies many device, app and enrollment grants.
The [Windows custom settings catalog policy](https://learn.microsoft.com/en-us/graph/utcm-intune-resources#settingcatalogcustompolicywindows10-resource-type)
read row lists `DeviceManagementConfiguration.ReadWrite.All`; the module does
not grant that write permission as part of read setup. For **Teams**, Global Reader
and `Organization.Read.All` are documented, with `Team.ReadBasic.All` additionally
required for the Teams user type. Use the per-resource links in the
[preset coverage table](#new-utcmsnapshot) to scope permissions rather than granting
their union preemptively.

The [snapshot coverage record](UNSUPPORTED-RESOURCE-TYPES.md) documents
[observed extraction gaps](UNSUPPORTED-RESOURCE-TYPES.md#known-extraction-gaps)
for social identity providers, eDiscovery, compliance security filters, auto sensitivity
label policies, and supervisory review. These types remain in broad presets; a partial
snapshot must not be used as a complete baseline. Their tracking issues describe the
least-privilege and exporter limitations without automatically granting broader roles.

The record also lists 27 schema types previously rejected by the v1.0 snapshot
service. Microsoft currently documents resource-specific read permissions for five
of those types, but this does not overturn the snapshot rejection:

| Resource | TCM service principal read requirements from Microsoft |
|---|---|
| `microsoft.exchange.applicationaccesspolicy` | `Exchange.ManageAsApp`, Global Reader and the resource's documented Exchange roles |
| `microsoft.intune.devicecleanuprule` | `DeviceManagementManagedDevices.Read.All` |
| `microsoft.teams.onlinevoicemailusersettings`, `microsoft.teams.usercallingsettings`, `microsoft.teams.userpolicyassignment` | `Organization.Read.All` and Global Reader |

The remaining 22 have no resource-specific section in the current Microsoft workload
references; their precise workload permissions and current snapshot extraction support
remain unverified. The current linked monitor schema also omits
`microsoft.intune.settingcatalogcustompolicywindows10`, which remains in the unchanged
`AllSupported` and new full presets; absence from the schema alone does not establish snapshot failure.
Schema presence or an accepted job does not establish successful extraction. Review
each resource's current Microsoft documentation, job status and `errorDetails`, and
the [TCM authentication guidance](https://learn.microsoft.com/en-us/graph/utcm-authentication-setup).

---

## Configuration

Environment variables (optional):

```powershell
$env:UTCM_RETRY_TRIES = '5'
$env:UTCM_RETRY_DELAY_MS = '120'
Import-Module UTCM.Tools -Force
```

---

## Error Handling

- **4xx errors other than 429** fail immediately (no retry) with full response body extraction
- **GET** requests retry 429, 503, and transient errors; explicit 429 write responses are also retried
- **Other write failures** are not retried automatically: their outcome can be ambiguous, so inspect service state
- **Exhausted retries** throw a terminating error; the final attempt does not sleep again
- **Snapshot job failures** dump full job JSON as a warning for diagnosis
- **`partiallySuccessful`** snapshots return successfully -- use `-IncludeDetails` to inspect per-resource `errorDetails`
- Bind-time GUID validation on all snapshot ID parameters
- Pagination and snapshot download URLs must use HTTPS and the connected Graph environment's host/port;
  user-info, fragments, network-path URLs, and external hosts are rejected before requesting them
- All snapshot artifact downloads use Graph authentication and the shared retry helper; external
  storage URLs are deliberately unsupported pending verification of a service contract
- Resource-type filters escape OData string literals before URL encoding
- Directory-role assignment errors are not reported as successful duplicates unless the intended
  membership is verified after the failure

---

## Troubleshooting

### Snapshot returns `partiallySuccessful`

```powershell
$job = Get-UTCMSnapshot -SnapshotId <GUID> -IncludeDetails
$job.errorDetails | ForEach-Object { "---"; $_ }
```

Common per-resource failures:
- **"Access Denied"** -- missing Graph app role or Entra directory role for that workload
- **"cmdlet not recognized"** -- missing EXO RBAC roles (run `Grant-UTCMWorkloadAccess -Workloads SecurityAndCompliance`)
- **"DeviceManagementManagedDevices.Read.All"** -- run `Grant-UTCMWorkloadAccess -Workloads Intune`

### Graph WAM reports "account not found" after choosing "Other account"

`Test-UTCMSetup` uses Microsoft Graph authentication, not Exchange Online. Try
`Test-UTCMSetup -TenantId $tenantId` with the intended directory tenant GUID.
Tenant targeting can help direct sign-in, but is not a guaranteed fix for a broker
or identity-provider failure. The Graph SDK and Windows own the WAM picker;
`Connect-MgGraph` does not expose a username/login-hint parameter.

To explicitly bypass the picker for a new connection:

```powershell
# Only if intentionally ending an existing Graph connection:
# Disconnect-MgGraph
Test-UTCMSetup -TenantId $tenantId -UseDeviceCode
```

Follow the displayed device-code instructions and sign in with the intended work
account. Tenant policy and Conditional Access can block device-code sign-in; failures
are reported, not silently retried. A sufficient existing connection is reused even
with `-UseDeviceCode`. A tenant mismatch stops diagnostics and requires an explicit
disconnect/reconnect; this module never silently switches an existing account or tenant.
For other UTCM commands, establish a suitable session first using `Connect-UTCMGraph`
with the relevant `-Scopes`, tenant GUID, and `-UseDeviceCode`.

Do not change global WAM settings as a workaround: current Graph SDK documentation
notes that disabling WAM does not affect the default client, and the setting persists.
See [Microsoft Graph authentication guidance](https://learn.microsoft.com/en-us/powershell/microsoftgraph/authentication-commands)
and [Graph WAM configuration](https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.authentication/set-mggraphoption).

### EXO connection fails with WAM broker error

The module falls back to device-code flow automatically. To select device code
directly for a new Exchange session:

```powershell
Grant-UTCMWorkloadAccess -Workloads Exchange -ExchangeUseDeviceCode
```

Check the Graph and Exchange tenants explicitly before setup; the module does not
verify that the two connections match. Setup may already have made Graph changes
if Exchange authentication fails.

### DisplayName validation error

The UTCM API only allows letters, numbers, and spaces in `DisplayName`.
The module auto-sanitizes, but if using older code, avoid hyphens/special characters.

---

## Testing with Pester

```powershell
Install-Module Pester -Scope CurrentUser
Import-Module .\UTCM.Tools\UTCM.Tools.psd1 -Force
Invoke-Pester -Path .\UTCM.Tools\Tests -CI
```

Tests write only to Pester's `$TestDrive`. An opt-in report performance test runs when `$env:UTCM_PERF` is set.
When Node.js is available, the suite also checks the generated client script's syntax and browser/PowerShell
CSV protection parity using only Node's built-in modules; that check is skipped when Node is unavailable.
Generated `testResults.xml` and `TestResults/` are ignored. Publishing stages only the module manifest,
root module, top-level Public/Private `.ps1` files (excluding test scripts), and the two shipped preset
JSON files, rather than copying arbitrary files from the module directory.
`.\Publish.ps1 -WhatIf` stages and checks the package without an API key or installing
missing dependencies; it warns if an unavailable validation tool prevents a check.

---

## Read-only live-tenant smoke test

[Test-UTCMReadOnly.ps1](./Test-UTCMReadOnly.ps1) is a repository-side validation script,
not an exported module command or part of the Gallery package. Preparing or running its
Pester tests does not contact a tenant. Running the script itself makes authenticated
read requests, so run it only when authorized to access the target tenant.

Use an **existing Graph connection in the same PowerShell session** and supply the
expected directory tenant **GUID**, not a domain name. If a connection is needed,
establish it explicitly yourself; the script never signs in or reconnects:

```powershell
# Replace this example GUID with the intended tenant's directory (tenant) ID.
$tenantId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'

# Optional manual sign-in; omit if already connected to the intended tenant.
Connect-MgGraph -TenantId $tenantId -Scopes 'ConfigurationMonitoring.Read.All' -ContextScope Process -NoWelcome

$result = .\Test-UTCMReadOnly.ps1 -TenantId $tenantId
$result.Checks | Format-Table Name, Status, Count

# Optional: download one existing completed snapshot and count its configuration items.
.\Test-UTCMReadOnly.ps1 -TenantId $tenantId -SnapshotId $existingSnapshotId
```

The script imports this checkout's module with `-Force`, resetting any module-instance
sign-in preferences but not disconnecting the Graph session. It checks the tenant and environment before
each read. A missing connection, tenant/environment mismatch, missing delegated scope,
or API error terminates validation rather than changing the connection or returning a
successful summary. Existing app-only and caller-supplied-token sessions are retained;
Graph enforces their permissions. Reusing a privileged connection does not reduce its
privileges, although the script issues only read operations.

Default checks read snapshot jobs, monitors, monitoring results from the last seven days,
and drifts. Snapshot jobs, results, and drifts are limited to five returned rows **after**
the module follows all matching pages; this is not a network-request limit. Monitors
are counted without that client-side limit.

Output includes tenant/environment/authentication type, module version, UTC timestamp,
and per-check status/counts, not resource names, account details, tokens, or configuration
values. `Passed` means the read succeeded; zero rows are valid and do not prove that
workload setup or monitor runs are healthy. Artifact validation is explicitly `Skipped`
unless `-SnapshotId` is supplied. That opt-in uses authenticated Graph downloads and the
module's temporary-file cleanup; external artifact hosts are rejected. The script never
creates/deletes snapshots, changes monitors, grants permissions, or generates a current-state
snapshot. It does not save a report or perform Safari-device validation.

---

## Contributing

1. Fork
2. Create a `feat/*` or `fix/*` branch
3. Add tests
4. PR

---

## License

This project is licensed under the **BSD 3-Clause License**.
