# Contributing to UTCM.Tools

Thanks for your interest in contributing! This project provides a PowerShell 7+ module to work with Microsoft Graph’s Unified Tenant Configuration Management (UTCM) APIs. The goal is reliable **snapshot**, **compare**, and **report** workflows with strong engineering practices.

---

## Table of Contents
- #code-of-conduct
- #getting-started
- #development-environment
- #branching--workflow
- #coding-standards
- #tests
- #commit-messages
- #versioning
- #pull-request-checklist
- #security
- #license

---

## Code of Conduct
By participating in this project, you agree to uphold a professional, inclusive, and respectful environment. Be kind, assume good intent, and collaborate constructively.

---

## Getting Started
1. **Fork** the repository and create a feature branch from `main`.
2. Ensure you have **PowerShell 7+** installed.
3. Clone your fork and open it in **VS Code** (recommended).
4. Install required modules (see below).

---

## Development Environment

### PowerShell
- PowerShell **7.0 or later** (`pwsh`)
- Recommended extensions: **PowerShell** (VS Code)

### Required PowerShell Modules
\`\`\`powershell
# For tests
Install-Module Pester -Scope CurrentUser

# For static analysis
Install-Module PSScriptAnalyzer -Scope CurrentUser

# Required for importing the module; individual setup commands also use Graph SDK submodules.
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
\`\`\`

### Local Module Import
From the repository root:
\`\`\`powershell
Import-Module .\UTCM.Tools\UTCM.Tools.psd1 -Force
Get-Command -Module UTCM.Tools
\`\`\`

If you’re iterating often:
\`\`\`powershell
Remove-Module UTCM.Tools -Force -ErrorAction SilentlyContinue
Import-Module .\UTCM.Tools\UTCM.Tools.psd1 -Force
\`\`\`

---

## Branching & Workflow
- Create feature branches as `feat/<short-description>` (e.g., `feat/add-drift-filters`)
- Bugfix branches as `fix/<short-description>`
- Keep PRs **small** and **focused**
- Target `main` for PRs
- Rebase or merge `main` regularly to minimize conflicts

---

## Coding Standards
- **PowerShell 7+**, **approved verbs** (`Get-`, `New-`, `Compare-`, `Export-`, etc.)
- Public vs Private separation:
  - `UTCM.Tools\Public\*.ps1` → exported cmdlets
  - `UTCM.Tools\Private\*.ps1` → internal helpers
- Use **Set-StrictMode -Version Latest** (already in `.psm1`)
- Validate inputs at **bind time** (e.g., `ValidateScript` for GUIDs, `ValidateRange` for numbers)
- Prefer **pure functions**, minimal side effects
- Provide **comment-based help** for new public commands
- Keep **retry logic** centralized (use `Invoke-GraphRequestWithRetry`)
- For file IO, use `-LiteralPath` and verify directories
- Avoid breaking changes to the public surface without a major version bump

---

## Tests
- The project uses **Pester 5** with **module-scoped mocks**.
- Tests live under `.\UTCM.Tools\Tests\*.Tests.ps1`.
- Run **PSScriptAnalyzer** locally for lint and **Pester** for mocked unit tests.

### Run Tests Locally
\`\`\`powershell
Import-Module .\UTCM.Tools\UTCM.Tools.psd1 -Force
Invoke-Pester -Path .\UTCM.Tools\Tests -CI
Invoke-ScriptAnalyzer -Path .\UTCM.Tools -Recurse
\`\`\`

> Tests must **not** require real Graph connectivity. Mock `Invoke-GraphRequestWithRetry`, `Ensure-GraphConnection`, etc.

For TCM changes, keep the selected API version through nested requests while
leaving service-issued continuation and download URLs intact. Validate preset
membership and permission changes offline; use the [snapshot coverage record](UNSUPPORTED-RESOURCE-TYPES.md#maintaining-the-catalogue)
to distinguish documentation, request acceptance, and successful extraction.

---

## Commit Messages
Use concise, descriptive messages:
- `feat: add dashboard sorting for ID column`
- `fix: guard against null configurationItems`
- `test: add Pester for Compare-UTCMConfiguration failures`
- `docs: update README examples`

---

## Versioning
- **Semantic Versioning (SemVer)**: `MAJOR.MINOR.PATCH`
- Update `ModuleVersion` in `UTCM.Tools.psd1` when:
  - **PATCH**: bug fixes, internal refactors, doc-only
  - **MINOR**: new non-breaking features
  - **MAJOR**: breaking changes (parameters/behavior)
- For every release, update the matching manifest release notes (the source for
  `Get-UTCMReleaseInfo`), README and affected command help with new capabilities.
- Record compatibility impacts, safe mitigations and stable PR/commit links in
  `BREAKING-CHANGES.md`; update relevant existing documentation and future GitHub
  release notes. Do not label safety workarounds as safe when they are not.
- Add condition-specific migration guidance to relevant errors or warnings when
  the affected situation can be detected; test unaffected paths and preserve
  error contracts. Review existing release notes against their tag before edits.

---

## Pull Request Checklist
- [ ] Public/Private function split correctly
- [ ] Command uses approved verbs & comment-based help
- [ ] Parameter validation at bind-time (where applicable)
- [ ] Tests added/updated (Pester 5, module-scoped mocks)
- [ ] Lint clean (PSScriptAnalyzer or CI step)
- [ ] README/Docs updated (if new user-facing functionality)

---

## Security
Do **not** include secrets in code or tests. If you find a security issue, please report it privately to the maintainers.

---

## License
By contributing, you agree your code will be released under the project’s **BSD 3‑Clause License**.