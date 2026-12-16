@{
    # Core identity
    RootModule        = 'UTCM.Tools.psm1'
    ModuleVersion     = '3.3.0'
    GUID              = 'c8b6d337-2a88-4f7b-b7c0-3e5d21df310a'
    Author            = 'Tadd Axon'
    CompanyName       = 'tadda.org'
    Copyright         = '(c) 2026 Tadd Axon. All rights reserved.'
    Description       = 'Unified Tenant Configuration Management (UTCM) tooling for Microsoft 365: create and retrieve configuration snapshots, compare snapshots to current tenant state, manage server-side monitors, and export/report results as JSON, CSV, and HTML via the Microsoft Graph UTCM APIs.'

    # Runtime requirements
    PowerShellVersion    = '7.0'
    CompatiblePSEditions = @('Core')
    RequiredModules      = @(
        @{ ModuleName = 'Microsoft.Graph.Authentication'; ModuleVersion = '2.0.0' }
    )

    # Exports (explicit — no wildcards, per Gallery best practice)
    FunctionsToExport = @(
        'Get-UTCMReleaseInfo',
        'Get-UTCMAuthenticationPreference',
        'Set-UTCMAuthenticationPreference',
        'Connect-UTCMGraph',
        'Enable-UTCM',
        'Grant-UTCMWorkloadAccess',
        'Initialize-UTCM',
        'Test-UTCMSetup',
        'Get-UTCMCapacityEstimate',
        'Get-UTCMTemplate',
        'Get-UTCMTemplateVersion',
        'New-UTCMTemplate',
        'New-UTCMTemplateVersion',
        'Update-UTCMTemplate',
        'Remove-UTCMTemplate',
        'Remove-UTCMTemplateVersion',
        'Get-UTCMAvailableSnapshot',
        'New-UTCMSnapshot',
        'Get-UTCMSnapshot',
        'Remove-UTCMSnapshot',
        'Compare-UTCMConfiguration',
        'Export-UTCMSnapshot',
        'New-UTCMDriftReport',
        'Get-UTCMTenantDriftReport',
        'Get-UTCMPreset',
        'Get-UTCMDrift',
        'New-UTCMMonitor',
        'Get-UTCMMonitor',
        'Update-UTCMMonitor',
        'Remove-UTCMMonitor',
        'Get-UTCMMonitoringResult',
        'ConvertTo-UTCMMonitorResource'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    # Files shipped with the module (helps packaging tools and some installers)
    FileList = @(
        'UTCM.Tools.psd1',
        'UTCM.Tools.psm1',
        'Presets/resource-presets.json',
        'Presets/supported-resource-types.json'
    )

    # Gallery metadata
    PrivateData = @{
        PSData = @{
            Tags       = @(
                'UTCM','Microsoft365','M365','Graph','GraphAPI',
                'Drift','Snapshot','TenantConfig','ConfigurationMonitoring',
                'Entra','Exchange','Intune','Teams','SecurityAndCompliance',
                'Windows','Linux','MacOS','PSEdition_Core'
            )
            LicenseUri = 'https://github.com/therealtadda/M365UTCMPowershell/blob/main/LICENSE'
            ProjectUri = 'https://github.com/therealtadda/M365UTCMPowershell'
            # IconUri  = 'https://raw.githubusercontent.com/therealtadda/M365UTCMPowershell/main/icon.png'

            # Modern NuGet license metadata used by Publish-PSResource (PSResourceGet).
            # Avoids the "<licenseUrl> will be deprecated" NuGet warning.
            License    = 'BSD-3-Clause'

            ReleaseNotes = @'
3.3.0
- Discover the installed version's capabilities with Get-UTCMReleaseInfo; interactive explicit imports show a suppressible once-per-session notice.
- HTML reports have workload tabs, scoped resource-type filters, readable property tables, and System, Light, Dark and Custom themes with Blue or Monochrome accents.
- Breaking-change diagnostics link to migration guidance. See https://github.com/therealtadda/M365UTCMPowershell#breaking-changes-and-migration.

3.2.0
- Add reviewed workload and product presets, a combined Agent/Copilot preview preset, and Full and FullWithBeta. Existing presets and defaults are unchanged.
- Combine snapshot and report presets without duplicate resource types; require explicit beta opt-in for preview selection. Drift reports can set a fresh baseline preset.
- Add explicit read setup options for Entra administrative units and entitlement management, Intune Windows compliance, and Teams user settings. Snapshot selections never grant permissions.

3.1.0
- Add module-instance Graph tenant and separate Graph/Exchange sign-in preferences. Existing connections are not switched, and Exchange tenant alignment remains unverified.
- Add Connect-UTCMGraph for process-scoped, explicitly selected Graph sign-in and ExchangeUseDeviceCode for new Exchange connections; existing authentication defaults remain unchanged. Graph/Exchange tenant alignment is not verified.
- Add optional TenantId and explicit UseDeviceCode sign-in to Test-UTCMSetup while retaining default interactive/WAM authentication. Explicit new connections are process-scoped; requested tenant mismatches fail before diagnostic queries without replacing existing connections.

3.0.0
- BREAKING: before UTCM.Tools creates, updates, or deletes a resource, run Set-MgRequestContext -MaxRetry 0 in the same PowerShell process and Graph session. Writes fail before sending if SDK retries are not disabled. This process-wide setting also affects other Graph SDK requests; direct SDK setup calls are not guarded.
- Write safety: the shared helper retries explicit HTTP 429 throttling responses only. Other write failures are not retried because their outcome may be unknown; inspect service state before retrying. GET requests retain transient-error retries.
- Reject unsuccessful snapshot-derived monitor and template baselines; compare JSON object keys canonically while preserving array order and meaningful differences.
- Add optional snapshot NoWait/timeout behavior, durable metadata bundles and strict same-tenant/same-scope archive comparisons, single drift/result lookups and bounded server-ordered paging.
- Add opt-in per-operation beta routing, Agent/Copilot presets and resourceVersion preservation. Add immutable template/version management and explicitly pinned monitoring-only template monitors; remediation and applyOnce remain unsupported.
- Add read-only M365 Admin Services and preview permission diagnostics, caller-supplied capacity estimates, and explicit job cleanup guidance.
- Make publishing WhatIf independent of an API key and dependency installation; correct contributor paths.

2.0.0
- BREAKING safety change: comparisons now reject incomplete snapshots by default, before creating a current-state job when the baseline is already partial. Resolve extraction errors and use succeeded snapshots. Use -AllowPartialComparison only for investigation; warnings and incomplete report banners prevent clean drift conclusions.
- Default comparison scope uses the baseline's original requested resources, including empty types. Missing requested-scope metadata requires an explicit comparison preset/resource list rather than silently narrowing coverage.
- Current-state snapshots share creation, detailed job projection and artifact normalization with the public commands; job reads request evolvable enum members and select resourceLocation/resources/errorDetails.
- Partial creation/export emits warnings, preserves service errors, and writes diagnostics JSON beside exported snapshots and incomplete drift reports without changing snapshot JSON or CSV shapes.
- Empty successful snapshots compare correctly and export valid empty JSON/header-only CSV; raw top-level arrays retain their shape. Baseline-only Compare-UTCMConfiguration now selects its documented current-state parameter set.

1.5.0
- Added the opt-in AllSupported snapshot preset with 244 reviewed resource types across all five workload namespaces; existing presets and the TenantCore default are unchanged.
- Expanded the warn-only resource allow-list to match the comprehensive preset while retaining every previously recognized type.
- Documented 27 resource types explicitly rejected by the v1.0 snapshot service, with Microsoft Learn references and limits on what request acceptance proves.
- Fixed named Get-UTCMPreset inspection to use OrderedDictionary-compatible lookup; added offline preset, completion, override, and snapshot-request tests.

1.4.1
- Compatibility change: CSV text cells are spreadsheet-safe by default in snapshot/drift exports and HTML downloads; JSON and displayed values remain unchanged. Use JSON for exact original text.
- Report metadata preserves CR/LF/tab characters through HTML parsing so browser CSV/JSON downloads retain the original values.
- Graph requests validate HTTPS URLs against the connected environment, including pagination and snapshot downloads. External download hosts are rejected.
- Snapshot downloads consistently use Graph authentication and retry handling; exhausted retries now throw without a final unnecessary sleep.
- Privileged setup supports an offline -WhatIf preview and high-impact confirmation. Setup requests only the required scopes, adding role management for Teams.
- Existing delegated sessions are checked for required scopes without silently changing tenant/account; read-only workflows request read-only permissions.
- Directory-role assignment errors are reported unless concurrent membership is verified; resource-type OData literals are escaped.
- Machine-wide presets require trusted Windows ownership and ACLs, reject reparse points, and warn when replacing a shipped/built-in preset.
- Publishing stages only intended module content; generated test output is no longer tracked.

1.4.0
- Redesigned HTML reports (New-UTCMDriftReport and Export-UTCMSnapshot -Format HTML) on a shared, self-contained foundation:
  summary cards, workload/type distribution, search (including property values), status/workload/type filters, sorting, paging,
  column chooser, CSV/JSON downloads, copy buttons, shareable filter state in the URL hash, light/dark themes, responsive and print layouts.
- Drift report: property-level Baseline / Current comparison for changed resources (full JSON remains as "Raw JSON"); a "Show only changed properties" toggle; the Full current state section is searchable and paged.
- Snapshot report: items grouped by workload (collapsible) or a flat paged view; explicit empty state for snapshots with no items.
- Accessibility: semantic tables, labelled controls, keyboard support, visible focus, status shown by icon, text and border style (not color alone), forced-colors support.
- Security: every report ships a Content-Security-Policy that pins its own script and style by SHA-256 and blocks all network access; output is HTML-encoded in text and attribute contexts; only https links are emitted; no inline event handlers or style attributes.
- CSV and JSON outputs are unchanged. Browser support: current Edge, Chrome and Firefox; Safari is best-effort.

1.3.1
- Drift report: a modified resource is now reported once as "Changed" (baseline and current shown pretty-printed) instead of as one "Missing" plus one "Added" row. The Added/Missing/Changed counts returned by New-UTCMDriftReport reflect this. CSV output is unchanged.
- New-UTCMDriftReport accepts an empty -Diff, and Get-UTCMTenantDriftReport -Dashboard now writes a "No drift detected" report instead of warning when the comparison finds no differences.
- HTML reports: sorting by a column can now end in ascending order; statuses show an icon and text in addition to color; added doctype, lang and viewport.
- HtmlEncode no longer throws on null or empty input.
- Test output now goes to TestDrive; Tests/artifacts is no longer tracked.

1.3.0
- Updated UTCM REST operations to Microsoft Graph v1.0 endpoints.
- Added Update-UTCMMonitor and Remove-UTCMMonitor.
- Added support for active and inactive monitor status filtering.
- Updated UTCM documentation to distinguish GA configuration capabilities from module-supported workflows.

1.2.0
- Added server-side drift monitoring: New-UTCMMonitor, Get-UTCMMonitor, Get-UTCMMonitoringResult, Get-UTCMDrift.
- Get-UTCMSnapshot -IncludeItems normalizes both `configurationItems` and `resources`/`properties` payloads to a consistent id/displayName/type/data shape; original artifact exposed as `rawConfiguration`.
- Export-UTCMSnapshot CSV/HTML now include full per-resource configuration JSON (matches JSON export fidelity).
- New-UTCMDriftReport: full-fidelity expandable per-row details; CSV `NormalizedData` carries full normalized payload.
- Added `ConfigurationMonitoring.Read.All` least-privilege scope for read-only cmdlets.
- Hardened idempotency when assigning Entra directory roles (handles "already exists" 400).
- Test-UTCMSetup resilient to Microsoft.Graph SDK object-shape differences.
'@

            RequireLicenseAcceptance = $false
        }
    }

    # Help (optional — populate when a help site exists)
    # HelpInfoURI = 'https://github.com/therealtadda/M365UTCMPowershell/blob/main/README.md'
}