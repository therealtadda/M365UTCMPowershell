function Get-UTCMPreset {
    <#
    .SYNOPSIS
        Inspect JSON-backed UTCM snapshot presets.

    .DESCRIPTION
        - Lists available preset names (default).
        - Or combines one or more presets and returns their resources without connecting to Graph.

    .PARAMETER Name
        One or more preset names (e.g., Full, FullWithBeta, TeamsCore+Voice). If omitted,
        all names are listed. Combined resources retain first-seen order without duplicates.

    .PARAMETER Raw
        Return just the string[] of resource identifiers for the preset (no wrapper object).

    .PARAMETER SearchPaths
        Optional override for preset JSON search paths. Uses module defaults otherwise.

    .EXAMPLE
        # List all preset names
        Get-UTCMPreset

    .EXAMPLE
        # Show resources in a given preset
        Get-UTCMPreset -Name TenantCore

    .EXAMPLE
        # Get raw resource array (string[])
        Get-UTCMPreset -Name 'TeamsCore+Voice' -Raw

    .EXAMPLE
        Get-UTCMPreset -Name EntraFull,TeamsCore -Raw
    #>
    [CmdletBinding(DefaultParameterSetName='List')]
    param(
        [Parameter(ParameterSetName='ByName')]
        [ValidateNotNullOrEmpty()][string[]] $Name,

        [Parameter(ParameterSetName='ByName')]
        [switch] $Raw,

        [string[]] $SearchPaths
    )

    if (-not $SearchPaths) { $SearchPaths = (Get-UTCMPresetSearchPaths) }

    if ($PSCmdlet.ParameterSetName -eq 'List') {
        $presets = Get-UTCMResourcePresets -SearchPaths $SearchPaths
        return ($presets.Keys | Sort-Object)
    }

    $resources = @(Resolve-UTCMResources -Preset $Name -PresetSearchPaths $SearchPaths)

    if ($Raw) {
        return $resources
    }

    [pscustomobject]@{
        Name      = if ($Name.Count -eq 1) { $Name[0] } else { $Name }
        Resources = $resources
    }
}