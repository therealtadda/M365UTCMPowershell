<#
.SYNOPSIS
    Validate, stage, and publish the UTCM.Tools module to the PowerShell Gallery.

.DESCRIPTION
    Runs the full pre-publish pipeline:
      1. Validates the module manifest with Test-ModuleManifest.
      2. Optionally runs Pester tests and PSScriptAnalyzer.
      3. Stages only module entry points, top-level Public/Private scripts, and shipped preset JSON.
      4. Imports the staged copy to sanity-check loading and exported function count.
      5. Publishes to the PowerShell Gallery (or any configured repository).

    Use -WhatIf for a dry run, -SkipTests to skip Pester, -SkipAnalyzer to skip PSScriptAnalyzer.
    Dry runs do not install missing tools or require a key. Provide -ApiKey or set
    the PSGALLERY_API_KEY environment variable for an actual publish.

.PARAMETER ApiKey
    Gallery API key. Falls back to $env:PSGALLERY_API_KEY if omitted.

.PARAMETER Repository
    Target PowerShellGet repository name. Default: PSGallery.

.PARAMETER SkipTests
    Skip Pester test execution.

.PARAMETER SkipAnalyzer
    Skip PSScriptAnalyzer.

.PARAMETER AllowPrerelease
    Permit publishing a module whose version contains a prerelease tag.

.PARAMETER Force
    Pass -Force to Publish-Module (re-push same version — rarely valid on PSGallery).

.EXAMPLE
    .\Publish.ps1 -WhatIf

.EXAMPLE
    .\Publish.ps1 -ApiKey $env:PSGALLERY_API_KEY

.EXAMPLE
    .\Publish.ps1 -SkipTests -SkipAnalyzer -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [string]   $ApiKey         = $env:PSGALLERY_API_KEY,
    [string]   $Repository     = 'PSGallery',
    [switch]   $SkipTests,
    [switch]   $SkipAnalyzer,
    [switch]   $AllowPrerelease,
    [switch]   $Force
)

$ErrorActionPreference = 'Stop'

function Write-Step([string]$msg) {
    Write-Host ""
    Write-Host ("==> {0}" -f $msg) -ForegroundColor Cyan
}

$repoRoot  = $PSScriptRoot
$moduleDir = Join-Path $repoRoot 'UTCM.Tools'
$manifest  = Join-Path $moduleDir 'UTCM.Tools.psd1'

if (-not (Test-Path $manifest)) {
    throw "Manifest not found: $manifest"
}

# --- 1. Validate manifest ----------------------------------------------------
Write-Step "Validating manifest: $manifest"
$info = Test-ModuleManifest -Path $manifest
Write-Host ("Module: {0}  Version: {1}  Author: {2}" -f $info.Name, $info.Version, $info.Author) -ForegroundColor Gray

if (-not $info.PrivateData.PSData.LicenseUri) { throw "LicenseUri is required in PSData for the Gallery." }
if (-not $info.PrivateData.PSData.ProjectUri) { throw "ProjectUri is required in PSData for the Gallery." }

# --- 2. Optional: Pester -----------------------------------------------------
if (-not $SkipTests) {
    $testsDir = Join-Path $moduleDir 'Tests'
    if (Test-Path $testsDir) {
        Write-Step "Running Pester tests"
        $pesterAvailable = @(Get-Module -ListAvailable Pester | Where-Object { $_.Version -ge [version]'5.0.0' }).Count -gt 0
        if (-not $pesterAvailable -and $WhatIfPreference) {
            Write-Warning 'Pester is not installed; the dry run cannot execute the tests.'
        } else {
            if (-not $pesterAvailable) {
                Install-Module Pester -MinimumVersion 5.0.0 -Scope CurrentUser -Force -SkipPublisherCheck
            }
            Import-Module Pester -MinimumVersion 5.0.0 -Force
            $result = & {
                $WhatIfPreference = $false
                Invoke-Pester -Path $testsDir -PassThru
            }
            if ($result.Result -ne 'Passed') {
                throw ("Pester result was '{0}' with {1} failed test(s); aborting publish." -f
                    $result.Result, $result.FailedCount)
            }
        }
    } else {
        Write-Host "No Tests/ folder found; skipping Pester." -ForegroundColor Yellow
    }
} else {
    Write-Host "-SkipTests specified; skipping Pester." -ForegroundColor Yellow
}

# --- 3. Optional: PSScriptAnalyzer ------------------------------------------
if (-not $SkipAnalyzer) {
    Write-Step "Running PSScriptAnalyzer"
    $analyzerAvailable = @(Get-Module -ListAvailable PSScriptAnalyzer).Count -gt 0
    if (-not $analyzerAvailable -and $WhatIfPreference) {
        Write-Warning 'PSScriptAnalyzer is not installed; the dry run cannot perform static analysis.'
    } else {
        if (-not $analyzerAvailable) {
            Install-Module PSScriptAnalyzer -Scope CurrentUser -Force
        }
        Import-Module PSScriptAnalyzer -Force
        $diags = Invoke-ScriptAnalyzer -Path $moduleDir -Recurse -Severity @('Error','Warning') `
            -ExcludeRule @('PSAvoidUsingWriteHost') -WhatIf:$false
        if ($diags) {
            $diags | Format-Table Severity, RuleName, ScriptName, Line, Message -AutoSize | Out-Host
            $errors = @($diags | Where-Object Severity -eq 'Error')
            if ($errors.Count -gt 0) {
                throw ("PSScriptAnalyzer reported {0} error(s); aborting publish." -f $errors.Count)
            }
            Write-Host "PSScriptAnalyzer reported warnings only; continuing." -ForegroundColor Yellow
        } else {
            Write-Host "PSScriptAnalyzer: clean." -ForegroundColor Green
        }
    }
} else {
    Write-Host "-SkipAnalyzer specified; skipping PSScriptAnalyzer." -ForegroundColor Yellow
}

# --- 4. Stage a clean copy ---------------------------------------------------
Write-Step "Staging clean module copy"
$stageRoot   = Join-Path $env:TEMP ("utcm-publish-{0}" -f ([guid]::NewGuid().ToString('N').Substring(0,8)))
$stageModule = Join-Path $stageRoot 'UTCM.Tools'
New-Item -ItemType Directory -Path $stageModule -Force -WhatIf:$false | Out-Null

foreach ($entryPoint in @('UTCM.Tools.psd1','UTCM.Tools.psm1')) {
    Copy-Item -LiteralPath (Join-Path $moduleDir $entryPoint) -Destination $stageModule -Force -WhatIf:$false
}
foreach ($folder in @('Public','Private')) {
    $destination = Join-Path $stageModule $folder
    New-Item -ItemType Directory -Path $destination -Force -WhatIf:$false | Out-Null
    Get-ChildItem -LiteralPath (Join-Path $moduleDir $folder) -Filter '*.ps1' -File |
        Where-Object { $_.Name -notlike '*.Tests.ps1' } |
        ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $destination -Force -WhatIf:$false
        }
}
$presetDestination = Join-Path $stageModule 'Presets'
New-Item -ItemType Directory -Path $presetDestination -Force -WhatIf:$false | Out-Null
foreach ($presetFile in @('resource-presets.json','supported-resource-types.json')) {
    Copy-Item -LiteralPath (Join-Path $moduleDir "Presets\$presetFile") -Destination $presetDestination -Force -WhatIf:$false
}

Write-Host ("Staged to: {0}" -f $stageModule) -ForegroundColor Gray

# Re-validate manifest from the staged copy
$stagedManifest = Join-Path $stageModule 'UTCM.Tools.psd1'
$stagedInfo = Test-ModuleManifest -Path $stagedManifest

# Quick import smoke test in a clean runspace to avoid contaminating current session
Write-Step "Smoke-testing staged module load"
$importScript = @"
Remove-Module UTCM.Tools -ErrorAction SilentlyContinue
Import-Module '$stagedManifest' -Force -ErrorAction Stop
(Get-Command -Module UTCM.Tools).Count
"@
$count = pwsh -NoProfile -Command $importScript
if (-not $count -or [int]$count -lt 1) {
    throw "Staged module failed to import or exported 0 commands."
}
Write-Host ("Staged module exports {0} commands." -f $count) -ForegroundColor Green

# --- 5. Publish --------------------------------------------------------------
Write-Step ("Publishing to {0}" -f $Repository)

if ($PSCmdlet.ShouldProcess(("{0} {1}" -f $stagedInfo.Name, $stagedInfo.Version), "Publish to $Repository")) {
    if (-not $ApiKey) {
        throw "No API key provided. Pass -ApiKey or set `$env:PSGALLERY_API_KEY."
    }

    $useV3 = [bool](Get-Command -Name Publish-PSResource -ErrorAction SilentlyContinue)
    if (-not $useV3) {
        Write-Host "Microsoft.PowerShell.PSResourceGet not installed; attempting install for modern publishing..." -ForegroundColor Yellow
        try {
            Install-Module Microsoft.PowerShell.PSResourceGet -Scope CurrentUser -Force -AllowClobber
            Import-Module Microsoft.PowerShell.PSResourceGet -Force
            $useV3 = [bool](Get-Command -Name Publish-PSResource -ErrorAction SilentlyContinue)
        } catch {
            Write-Host ("Falling back to legacy Publish-Module: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
        }
    }
    if ($useV3) {
        $params = @{
            Path        = $stageModule
            ApiKey      = $ApiKey
            Repository  = $Repository
            Verbose     = $true
        }
        if ($Force) { $params.SkipModuleManifestValidate = $false } # no-op safety
        Publish-PSResource @params
    } else {
        $params = @{
            Path        = $stageModule
            NuGetApiKey = $ApiKey
            Repository  = $Repository
            Verbose     = $true
        }
        if ($Force)           { $params.Force = $true }
        if ($AllowPrerelease) { $params.AllowPrerelease = $true }
        Publish-Module @params
    }

    Write-Host ""
    Write-Host ("Published {0} {1} to {2} (via {3})." -f $stagedInfo.Name, $stagedInfo.Version, $Repository, ($(if ($useV3) { 'Publish-PSResource' } else { 'Publish-Module' }))) -ForegroundColor Green
    Write-Host "Verify with: Find-PSResource UTCM.Tools  (or: Find-Module UTCM.Tools)" -ForegroundColor Gray
} else {
    Write-Host "Dry run: publish skipped. Staged artifact: $stageModule" -ForegroundColor Yellow
}
