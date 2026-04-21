<#
.SYNOPSIS
    Imports the OneDrive Settings Catalog profile into the [Client] Intune tenant via Graph API.

.DESCRIPTION
    Reads intune-profile-OneDrive-dst-newco.json (Graph-API-ready payload) and creates a new
    Settings Catalog configuration policy in [Client] Intune via Microsoft Graph.

    The JSON is a cleaned export of the [Source Tenant] OneDrive profile with:
    - All read-only fields stripped (id, createdDateTime, lastModifiedDateTime)
    - KFM tenant ID updated from [Source Tenant] (271aa7c9-...) to [Client] (...)
    - exportMeta wrapper removed

    After import, assign the profile to GRP-[Client]-AutopilotDevices in Intune manually
    (Devices -> Configuration -> select profile -> Properties -> Assignments).

.NOTES
    Requires: PowerShell 7, Microsoft.Graph module
    Run as: pwsh -File .\src\Import-DstIntuneOneDriveProfile.ps1
    Target tenant: [Client] ([destination-tenant].onmicrosoft.com)
#>

#Requires -Version 7

$JsonPath = Join-Path $PSScriptRoot 'output\intune\intune-profile-OneDrive-dst-newco.json'

if (-not (Test-Path $JsonPath)) {
    Write-Error "JSON file not found: $JsonPath"
    exit 1
}

Write-Host "Connecting to Microsoft Graph ([Client] tenant) - a URL and code will be displayed for sign-in..."
Connect-MgGraph -Scopes 'DeviceManagementConfiguration.ReadWrite.All' -NoWelcome -UseDeviceAuthentication

$ProfileJson = Get-Content $JsonPath -Raw

Write-Host "Posting OneDrive Settings Catalog profile to Intune..."

try {
    $Result = Invoke-MgGraphRequest `
        -Method POST `
        -Uri 'https://graph.microsoft.com/beta/deviceManagement/configurationPolicies' `
        -Body $ProfileJson `
        -ContentType 'application/json'

    $NewId = $Result.id
    $PortalLink = "https://intune.microsoft.com/#view/Microsoft_Intune_DeviceSettings/DeviceConfigurationProfileBlade/profileId/$NewId"

    Write-Host ""
    Write-Host "Profile created successfully." -ForegroundColor Green
    Write-Host "  Name : $($Result.name)"
    Write-Host "  ID   : $NewId"
    Write-Host "  Link : $PortalLink"
    Write-Host ""
    Write-Host "Next step: assign this profile to GRP-[Client]-AutopilotDevices in Intune." -ForegroundColor Yellow
}
catch {
    Write-Error "Failed to create profile: $_"
}
finally {
    Disconnect-MgGraph | Out-Null
}
