# Breaking changes and migration

This guide covers known compatibility changes in UTCM.Tools. Security and
correctness fixes may affect automation even when an earlier release used a
minor or patch version. It is based on the repository history and release
notes; early prerelease history may not identify every incompatible change.
Check the installed version and its notes with `Get-UTCMReleaseInfo`.

## 3.0.0: Graph writes and snapshot-derived baselines

- **Graph writes:** Before UTCM.Tools creates, updates, or deletes a resource,
  run `Set-MgRequestContext -MaxRetry 0` after connecting, in the same process.
  Without it the shared request helper fails before sending a write. This
  setting affects all Graph SDK calls in the process. Direct SDK setup calls
  are not protected by this guard. UTCM retries explicit HTTP 429 responses,
  but not ambiguous write failures; inspect service state before retrying.
  Reads do not require this setting. See [safe Graph writes](README.md#safe-graph-writes)
  and [the v3 changes](https://github.com/therealtadda/M365UTCMPowershell/pull/15).
- **Monitor and template baselines:** A snapshot with an unsuccessful status
  cannot be converted into a baseline. Resolve extraction errors and use a
  succeeded snapshot. A supplied aggregate without status warns that
  completeness cannot be verified; individual items cannot establish source
  completeness. See [snapshot conversion](README.md#convertto-utcmmonitorresource).
- **Comparison results:** Object keys are compared canonically and comparison
  is case-sensitive. Key-order-only differences no longer produce drift;
  meaningful case differences may now appear. Arrays remain ordered. Review
  any automation or baselines that depend on the older comparison results.
  See [comparison](README.md#compare-utcmconfiguration).

## 2.0.0: incomplete snapshots and comparison scope

- Comparisons reject incomplete snapshots by default, before creating a
  current-state job if the baseline is already partial. Resolve extraction
  errors and use succeeded snapshots. For investigation only, live
  `partiallySuccessful` snapshots may be compared with
  `-AllowPartialComparison`; missing data means neither differences nor an
  empty result establishes reliable drift. Failed, running, and unknown
  statuses remain rejected. Archive comparisons do not allow partial input.
- Current-state comparisons use the baseline's original requested resources,
  including types with no returned items. If the original scope is missing,
  recreate a baseline with its scope or use `Get-UTCMTenantDriftReport` with
  explicit `-CompareResources` or `-ComparePreset`; do not infer scope from
  returned items. See [comparison guidance](README.md#compare-utcmconfiguration)
  and [the v2 change](https://github.com/therealtadda/M365UTCMPowershell/pull/8).

## 1.4.1: export, connection, and trust hardening

- CSV exports and browser CSV downloads prefix formula-like and certain
  control-prefixed text cells with an apostrophe to protect spreadsheet users.
  Consumers expecting exact CSV cell text must account for the prefix; use
  JSON when exact original text is required. Do not remove protection from
  data opened in spreadsheets. See [spreadsheet safety](README.md#html-reports)
  and [the change](https://github.com/therealtadda/M365UTCMPowershell/commit/be7557e1efe2c585aedb432ab294e7c7966a920d).
- Graph request and snapshot download URLs must use the connected HTTPS Graph
  endpoint; external hosts are rejected. Use a supported Graph endpoint and
  appropriate connected cloud instead of bypassing validation.
- Existing delegated Graph sessions lacking required scopes now fail with
  reconnect guidance rather than silently switching sessions. Explicitly
  disconnect and reconnect to the intended tenant with the required scopes.
  Setup requires confirmation unless explicitly approved; use `-WhatIf` to
  inspect changes first. Machine-wide preset files must pass Windows
  ownership and ACL checks, and reparse points are rejected; correct their
  trust configuration or use a per-user override.

## 1.3.1: drift report counts

A changed resource is counted once as Changed instead of as Missing plus
Added. Update consumers or thresholds that rely on the returned summary
counts. CSV diff rows were not changed. See [the report changes](https://github.com/therealtadda/M365UTCMPowershell/commit/38f531c5a2e5f7d7660ba0d0e712a5801f14be68).

## 1.3.0: Graph v1.0 endpoint

UTCM service requests moved from Graph beta to v1.0. Validate resource and
tenant support when migrating older beta workflows. In current versions,
preview operations require an explicit `-ApiVersion beta` where supported;
do not assume that choosing a preset grants permissions or guarantees
extraction. See [beta guidance](README.md#beta-agent-copilot-and-templates)
and [the endpoint change](https://github.com/therealtadda/M365UTCMPowershell/commit/38f531c5a2e5f7d7660ba0d0e712a5801f14be68).

## 1.2.0: normalized snapshot and export data

`Get-UTCMSnapshot -IncludeItems` normalizes configuration payloads into
`id`, `displayName`, `type`, and `data` items and exposes the original artifact
as `rawConfiguration`. CSV/HTML exports and drift CSV `NormalizedData` include
full configuration data. Update consumers that assumed the older shapes or
abbreviated values; use the raw artifact when the original service payload is
needed. See [the v1.2 release history](https://github.com/therealtadda/M365UTCMPowershell/pull/5).
