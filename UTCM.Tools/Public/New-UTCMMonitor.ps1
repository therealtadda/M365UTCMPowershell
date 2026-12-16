function New-UTCMMonitor {
    <#
    .SYNOPSIS
        Creates a new UTCM configuration monitor for automated drift detection.

    .DESCRIPTION
Sign-in preferences: Get-Help Set-UTCMAuthenticationPreference.

        Creates a configurationMonitor via
        POST /{apiVersion}/admin/configurationManagement/configurationMonitors.
        Monitors run periodically (every 6 hours at fixed GMT times: 6 AM, 12 PM, 6 PM, 12 AM)
        and compare the current tenant configuration against the specified baseline.

        Basic allowances include 30 monitors and 800 resource evaluations per day;
        additional licensing can add capacity. Monitor updates cannot change the
        fixed six-hour frequency.

        The baseline defines which resources and property values to monitor. When a property
        drifts from its desired value, the API records a configurationDrift that can be
        queried via Get-UTCMDrift.

    .PARAMETER DisplayName
        Friendly name for the monitor. Required.

    .PARAMETER Description
        Optional description.

    .PARAMETER BaselineDisplayName
        Friendly name for the baseline attached to the monitor. Default: same as monitor DisplayName.

    .PARAMETER BaselineDescription
        Optional description for the baseline.

    .PARAMETER BaselineResources
        Array of hashtables defining resources to monitor. Each hashtable must have:
          - displayName (string): friendly name for this resource instance
          - resourceType (string): UTCM resource type (e.g., microsoft.exchange.sharedmailbox)
          - properties (hashtable): key-value pairs of the desired configuration state

    .PARAMETER SnapshotId
        Alternative to -BaselineResources. GUID of an existing UTCM snapshot whose
        captured configuration items will be converted into the baseline. Internally
        fetches the snapshot via Get-UTCMSnapshot -IncludeItems and pipes its items
        through ConvertTo-UTCMMonitorResource, applying any of the filtering
        parameters below. The snapshot must have succeeded; partial snapshots are rejected.

    .PARAMETER TemplateId
        Preview template identifier. Requires -TemplateVersion and -ApiVersion beta.

    .PARAMETER TemplateVersion
        Explicit numbered version or latest. Latest is resolved once at creation;
        the monitor does not automatically move to later versions.

    .PARAMETER ResourceType
        When sourcing from -SnapshotId: optional resource-type allow-list used to
        narrow the snapshot down to just the types you want to monitor.

    .PARAMETER Identity
        When sourcing from -SnapshotId: optional id allow-list (matched against the
        normalized item id).

    .PARAMETER IncludeProperty
        When sourcing from -SnapshotId: optional property allow-list. Only these
        property names are carried into each resource's baseline properties.

    .PARAMETER ExcludeProperty
        When sourcing from -SnapshotId: optional property deny-list, applied after
        IncludeProperty.

    .PARAMETER Parameters
        Optional hashtable of key-value pairs that can be referenced in the baseline.

    .PARAMETER ApiVersion
        Graph API version. Defaults to v1.0; beta is an explicit preview opt-in.

    .OUTPUTS
        PSObject representing the created configurationMonitor.

    .EXAMPLE
        $resources = @(
            @{
                displayName  = 'TestSharedMailbox Resource'
                resourceType = 'microsoft.exchange.sharedmailbox'
                properties   = @{
                    DisplayName      = 'TestSharedMailbox'
                    Alias            = 'testSharedMailbox'
                    Identity         = 'TestSharedMailbox'
                    Ensure           = 'Present'
                    PrimarySmtpAddress = 'testSharedMailbox@contoso.onmicrosoft.com'
                }
            }
        )
        New-UTCMMonitor -DisplayName 'Exchange Monitor' -BaselineResources $resources

    .EXAMPLE
        # Monitor an accepted domain stays present
        $resources = @(
            @{
                displayName  = 'Accepted Domain'
                resourceType = 'microsoft.exchange.accepteddomain'
                properties   = @{
                    Identity   = 'contoso.onmicrosoft.com'
                    DomainType = 'InternalRelay'
                    Ensure     = 'Present'
                }
            }
        )
        New-UTCMMonitor -DisplayName 'Domain Monitor' -Description 'Ensure domain stays present' -BaselineResources $resources

    .EXAMPLE
        # Build a monitor from an existing snapshot, filtered to a single resource type
        New-UTCMMonitor -DisplayName 'Shared Mailbox Monitor' `
            -SnapshotId 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' `
            -ResourceType microsoft.exchange.sharedmailbox

    .EXAMPLE
        # Build a monitor from a snapshot, keeping only specific properties
        New-UTCMMonitor -DisplayName 'Domain Monitor' `
            -SnapshotId $snapshotId `
            -ResourceType microsoft.exchange.accepteddomain `
            -IncludeProperty Identity,DomainType,Ensure
    #>
    [CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'FromResources')]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $DisplayName,

        [string] $Description,

        [Parameter(ParameterSetName = 'FromResources')]
        [Parameter(ParameterSetName = 'FromSnapshot')]
        [string] $BaselineDisplayName,

        [Parameter(ParameterSetName = 'FromResources')]
        [Parameter(ParameterSetName = 'FromSnapshot')]
        [string] $BaselineDescription,

        [Parameter(Mandatory, ParameterSetName = 'FromResources')]
        [ValidateNotNullOrEmpty()]
        [hashtable[]] $BaselineResources,

        [Parameter(Mandatory, ParameterSetName = 'FromSnapshot')]
        [ValidateScript({
            if (-not (Validate-Guid $_)) { throw "SnapshotId '$_' is not a valid GUID." }
            $true
        })]
        [string] $SnapshotId,

        [Parameter(ParameterSetName = 'FromSnapshot')]
        [string[]] $ResourceType,

        [Parameter(ParameterSetName = 'FromSnapshot')]
        [string[]] $Identity,

        [Parameter(ParameterSetName = 'FromSnapshot')]
        [string[]] $IncludeProperty,

        [Parameter(ParameterSetName = 'FromSnapshot')]
        [string[]] $ExcludeProperty,

        [Parameter(Mandatory, ParameterSetName = 'FromTemplate')]
        [ValidateNotNullOrEmpty()]
        [string] $TemplateId,

        [Parameter(Mandatory, ParameterSetName = 'FromTemplate')]
        [ValidatePattern('^(?:[1-9][0-9]*|latest)$')]
        [string] $TemplateVersion,

        [hashtable] $Parameters,

        [ValidateSet('v1.0','beta')]
        [string] $ApiVersion = 'v1.0'
    )

    if ($PSCmdlet.ParameterSetName -eq 'FromTemplate' -and $ApiVersion -ne 'beta') {
        throw 'Template-linked monitors require the explicit -ApiVersion beta preview opt-in.'
    }
    if (-not $PSCmdlet.ShouldProcess($DisplayName, "Create UTCM configuration monitor")) {
        return
    }

    if (Get-Command -Name Ensure-GraphConnection -ErrorAction SilentlyContinue) {
        Ensure-GraphConnection
    }

    $body = @{ displayName = $DisplayName }
    $resourceObjects = @()
    if ($PSCmdlet.ParameterSetName -eq 'FromTemplate') {
        $body.template = @{ templateId = $TemplateId; version = $TemplateVersion }
    } else {
        if (-not $BaselineDisplayName) {
            $BaselineDisplayName = "$DisplayName Baseline"
        }

        # If sourcing from a snapshot, materialize BaselineResources via the converter.
        if ($PSCmdlet.ParameterSetName -eq 'FromSnapshot') {
            if (-not (Get-Command -Name ConvertTo-UTCMMonitorResource -ErrorAction SilentlyContinue)) {
                throw "ConvertTo-UTCMMonitorResource is not available; cannot build baseline from snapshot."
            }

            $convertParams = @{ SnapshotId = $SnapshotId; ApiVersion = $ApiVersion }
            if ($ResourceType)    { $convertParams['ResourceType']    = $ResourceType }
            if ($Identity)        { $convertParams['Identity']        = $Identity }
            if ($IncludeProperty) { $convertParams['IncludeProperty'] = $IncludeProperty }
            if ($ExcludeProperty) { $convertParams['ExcludeProperty'] = $ExcludeProperty }

            $BaselineResources = @(ConvertTo-UTCMMonitorResource @convertParams)

            if (-not $BaselineResources -or $BaselineResources.Count -eq 0) {
                throw ("Snapshot '{0}' produced no resources for the supplied filters; nothing to monitor." -f $SnapshotId)
            }
        }

        $resourceObjects = @(ConvertTo-UTCMBaselineResource -Resources $BaselineResources -ApiVersion $ApiVersion)
        $body.baseline = @{
            displayName = $BaselineDisplayName
            resources   = @($resourceObjects)
        }
        if ($BaselineDescription) {
            $body.baseline.description = $BaselineDescription
        }
    }

    if ($Description) {
        $body['description'] = $Description
    }
    if ($Parameters) {
        $body['parameters'] = $Parameters
    }
    if ($ApiVersion -eq 'beta') { $body.mode = 'monitorOnly' }

    if (Get-Command -Name Write-Log -ErrorAction SilentlyContinue) {
        $source = if ($PSCmdlet.ParameterSetName -eq 'FromTemplate') { "template=$TemplateId, version=$TemplateVersion" } else { "resources=$($resourceObjects.Count)" }
        Write-Log -Message ("Creating UTCM monitor: {0} ({1})" -f $DisplayName, $source) -Color Cyan
    }

    $uri = Get-UTCMApiUri -Uri $script:ConfigurationMonitorsUri -ApiVersion $ApiVersion
    $result = Invoke-GraphRequestWithRetry -Method 'POST' -Uri $uri -Body $body

    if (Get-Command -Name Write-Log -ErrorAction SilentlyContinue) {
        Write-Log -Message ("Monitor created: {0} (id={1}, status={2})" -f $result.displayName, $result.id, $result.status) -Color Green
    }

    return $result
}
