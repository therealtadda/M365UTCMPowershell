function Get-UTCMWorkloadDirectoryRole {
    param([string[]] $Workloads)

    if ('Teams' -in $Workloads -or 'TeamsUser' -in $Workloads) {
        'Global Reader'
    }
    if ('EntraAdministrativeUnits' -in $Workloads -or 'EntraEntitlementManagement' -in $Workloads) {
        'Security Reader'
    }
}

function Get-UTCMWorkloadSetupScope {
    param([string[]] $Workloads)

    'Application.ReadWrite.All'
    'AppRoleAssignment.ReadWrite.All'
    if (Get-UTCMWorkloadDirectoryRole -Workloads $Workloads) {
        'RoleManagement.ReadWrite.Directory'
    }
}
