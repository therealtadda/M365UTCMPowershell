function ConvertTo-UTCMBaselineResource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable[]] $Resources,
        [ValidateSet('v1.0','beta')][string] $ApiVersion = 'v1.0'
    )

    $knownPreviewTypes = if ($ApiVersion -eq 'beta') { @(Get-UTCMBuiltinPreviewResourceTypes) } else { @() }
    foreach ($resource in $Resources) {
        if (-not $resource.displayName -or -not $resource.resourceType -or -not $resource.properties) {
            throw "Each baseline resource must have 'displayName', 'resourceType', and 'properties' keys."
        }
        $isPreview = $resource.resourceType -match '^microsoft\.(agent|copilot)\.'
        if ($ApiVersion -ne 'beta' -and ($isPreview -or $resource.ContainsKey('resourceVersion'))) {
            throw "Resource '$($resource.resourceType)' requires -ApiVersion beta when using preview types or resourceVersion."
        }

        $result = @{
            displayName = $resource.displayName
            resourceType = $resource.resourceType
            properties = $resource.properties
        }
        if ($resource.ContainsKey('resourceVersion')) {
            $version = 0
            if (-not [int]::TryParse([string]$resource.resourceVersion, [ref]$version) -or $version -lt 0) {
                throw "Resource '$($resource.resourceType)' has an invalid resourceVersion."
            }
            if ($resource.resourceType -in $knownPreviewTypes -and $version -ne 1) {
                throw "Resource '$($resource.resourceType)' requires resourceVersion 1."
            }
            $result.resourceVersion = $version
        } elseif ($resource.resourceType -in $knownPreviewTypes) {
            $result.resourceVersion = 1
        } elseif ($isPreview) {
            throw "The preview resource '$($resource.resourceType)' is not in the reviewed catalogue; provide its resourceVersion explicitly."
        }
        $result
    }
}
