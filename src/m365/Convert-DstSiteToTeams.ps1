#Requires -Version 7.0

<#
.SYNOPSIS
    Converts an existing STS#3 SharePoint site to a full M365 Group-connected Teams site.

.DESCRIPTION
    Performs a three-phase "groupify" process for a [Client] SharePoint site that was
    originally created without an M365 Group (STS#3 template). Uses Microsoft Graph for
    all operations -- no PnP PowerShell required.

      Phase 1 - Groupify (Microsoft Graph beta)
        Connects the existing modern team site (STS#3, no M365 Group) to a new Microsoft 365
        Group via POST /beta/sites/{id}/groupify. The site URL, document libraries, and
        existing SharePoint group permissions are unchanged. The BitTitan MigrationWiz path
        (sites/{alias}/Shared Documents) remains valid after conversion.

      Phase 2 - Add Teams (Microsoft Graph)
        Creates a Microsoft Teams team backed by the M365 Group from Phase 1 via
        PUT /v1.0/groups/{id}/team. Adds a "General" channel and makes the site accessible
        via the Teams Files tab.

      Phase 3 - Populate M365 Group Membership (Microsoft Graph)
        Adds the supplied owners and members to the M365 Group. This is separate from
        SharePoint group permissions (Owners/Members/Visitors SP groups) and controls
        Teams access only.

    Note: SharePoint group permissions applied by Set-DstSharePointPermissions.ps1 are
    preserved and unchanged. Only M365 Group membership (Teams access) needs populating.

.PARAMETER SiteUrl
    Full URL of the [Client] SharePoint site to convert.
    Example: https://[destination-tenant].sharepoint.com/sites/[SP-Group-1]

.PARAMETER TeamDisplayName
    Display name for the Teams team and M365 Group.
    Example: "[Client] WHS"

.PARAMETER Alias
    Mail nickname (alias) for the new M365 Group.
    Defaults to the URL slug (e.g. "[SP-Group-1]" from .../sites/[SP-Group-1]).
    Must be unique in the tenant and must not contain spaces.

.PARAMETER Owners
    One or more UPNs to add as M365 Group owners. Owners also become Teams owners.
    Example: -Owners "alice@[destination-tenant].onmicrosoft.com"

.PARAMETER Members
    One or more UPNs to add as M365 Group members. Members also become Teams members.

.PARAMETER GroupId
    If the M365 Group was already created manually (via SharePoint Admin Center), supply its
    GUID here to skip Phase 1 (groupify) and go straight to Phase 2 (add Teams) and Phase 3
    (membership). Find the GUID in Entra admin center -- Groups -- select the group -- Object ID.

.PARAMETER ListOnly
    Shows what would be created without connecting or making any changes.

.NOTES
    Prerequisites:
      - PowerShell 7  (run as: pwsh)
      - Microsoft.Graph.Groups module:
          Install-Module Microsoft.Graph.Groups -Scope CurrentUser -Force
      - Microsoft.Graph.Teams module:
          Install-Module Microsoft.Graph.Teams -Scope CurrentUser -Force
      - Microsoft.Graph.Users module:
          Install-Module Microsoft.Graph.Users -Scope CurrentUser -Force
      - Global Admin or SharePoint Admin + Teams Admin credentials for [Client]

    First run: Graph will prompt for admin consent on Sites.Manage.All.
    Accept the consent prompt (tick "Consent on behalf of your organisation") in the browser.

    Dry run:
      pwsh -File .\Convert-DstSiteToTeams.ps1 `
          -SiteUrl         "https://[destination-tenant].sharepoint.com/sites/[SP-Group-1]" `
          -TeamDisplayName "[Client] WHS" `
          -ListOnly

    Execute:
      pwsh -File .\Convert-DstSiteToTeams.ps1 `
          -SiteUrl         "https://[destination-tenant].sharepoint.com/sites/[SP-Group-1]" `
          -TeamDisplayName "[Client] WHS" `
          -Owners          "admin@[destination-tenant].onmicrosoft.com"

    Post-run verification:
      1. BitTitan - re-run Verify Credentials on the site connector; path unchanged.
      2. Open the site URL - should show Teams-connected SharePoint view.
      3. Teams app - team should appear; Files tab shows the Shared Documents library.
      4. Entra admin center - confirm M365 Group exists with correct owners/members.
#>

param(
    [Parameter(Mandatory)]
    [string]$SiteUrl,

    [Parameter(Mandatory)]
    [string]$TeamDisplayName,

    [string]$Alias,

    [string[]]$Owners = @(),

    [string[]]$Members = @(),

    # Supply this to skip Phase 1 (groupify) when the M365 Group already exists.
    # Value is the group's Object ID GUID from Entra admin center.
    [string]$GroupId,

    [switch]$ListOnly
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Derive alias from URL slug if not supplied
# ---------------------------------------------------------------------------
if (-not $Alias) {
    $Alias = ($SiteUrl.TrimEnd('/') -split '/sites/', 2)[-1]
}

Write-Host ""
Write-Host "Convert-DstSiteToTeams"
Write-Host "  Site            : $SiteUrl"
Write-Host "  Team/Group name : $TeamDisplayName"
Write-Host "  Alias           : $Alias"
Write-Host "  Owners supplied : $($Owners.Count)"
Write-Host "  Members supplied: $($Members.Count)"
Write-Host ""

# ---------------------------------------------------------------------------
# Module check
# ---------------------------------------------------------------------------
$requiredModules = @(
    'Microsoft.Graph.Groups',
    'Microsoft.Graph.Teams',
    'Microsoft.Graph.Users'
)
$missing = @()
foreach ($mod in $requiredModules) {
    if (-not (Get-Module -Name $mod -ListAvailable)) {
        $missing += $mod
    }
}
if ($missing.Count -gt 0) {
    Write-Host "Missing required modules:"
    foreach ($m in $missing) {
        Write-Host "  Install-Module $m -Scope CurrentUser -Force"
    }
    Write-Error "Install missing modules and re-run."
}

# ---------------------------------------------------------------------------
# ListOnly - preview and exit
# ---------------------------------------------------------------------------
if ($ListOnly) {
    Write-Host "LISTONLY - actions that would be taken (no changes made):"
    Write-Host ""
    if ($GroupId) {
    Write-Host "  Phase 1 - Groupify: SKIP (-GroupId supplied, group already exists)"
    Write-Host "    Group ID: $GroupId"
    } else {
    Write-Host "  Phase 1 - Groupify (Microsoft Graph beta)"
    Write-Host "    GET  /v1.0/sites/{host}:/sites/$Alias  -- resolve site Graph ID"
    Write-Host "    POST /beta/sites/{siteId}/groupify"
    Write-Host "         displayName : $TeamDisplayName"
    Write-Host "         alias       : $Alias"
    Write-Host "         isPublic    : false"
    Write-Host "         owners      : $(if ($Owners.Count -gt 0) { $Owners -join ', ' } else { '(none supplied)' })"
    }
    Write-Host ""
    Write-Host "  Phase 2 - Add Teams (Microsoft Graph)"
    Write-Host "    PUT  /v1.0/groups/{groupId}/team"
    Write-Host ""
    Write-Host "  Phase 3 - Populate M365 Group membership (Microsoft Graph)"
    Write-Host "    Owners : $(if ($Owners.Count  -gt 0) { $Owners  -join ', ' } else { '(none)' })"
    Write-Host "    Members: $(if ($Members.Count -gt 0) { $Members -join ', ' } else { '(none)' })"
    Write-Host ""
    Write-Host "  BitTitan path unchanged: sites/$Alias/Shared Documents"
    Write-Host ""
    Write-Host "Re-run without -ListOnly to execute."
    return
}

# ---------------------------------------------------------------------------
# Connect - Microsoft Graph
# Sites.FullControl.All is required for the groupify operation (Phase 1).
# ---------------------------------------------------------------------------
Write-Host "Connecting to Microsoft Graph - a browser window will open..."
Write-Host "  Note: Sites.FullControl.All requires admin consent on first use."
Connect-MgGraph `
    -TenantId '[destination-tenant].onmicrosoft.com' `
    -Scopes 'Sites.Manage.All', 'Group.ReadWrite.All', 'TeamSettings.ReadWrite.All', 'User.Read.All' `
    -NoWelcome -UseDeviceAuthentication
Write-Host "  Graph connected."
Write-Host ""

# ---------------------------------------------------------------------------
# Phase 1: Groupify
# Skip if -GroupId was supplied (group was created manually via SharePoint Admin Center).
# ---------------------------------------------------------------------------
Write-Host "--------------------------------------------------------------"
Write-Host "Phase 1: Groupify"

$group = $null

if ($GroupId) {
    Write-Host "  -GroupId supplied - skipping groupify, looking up existing group..."
    $group = Get-MgGroup -GroupId $GroupId -ErrorAction Stop
    Write-Host "  Group found: $($group.DisplayName)  (ID: $($group.Id))"
}
else {
    Write-Host "  Resolving site Graph ID..."

    $siteUri  = [System.Uri]$SiteUrl
    $siteHost = $siteUri.Host
    $sitePath = $siteUri.AbsolutePath.TrimEnd('/')

    $siteInfo = Invoke-MgGraphRequest -Method GET `
        -Uri "https://graph.microsoft.com/v1.0/sites/${siteHost}:${sitePath}"
    $siteId = $siteInfo.id
    Write-Host "  Site Graph ID: $siteId"
    Write-Host "  Connecting site to new M365 Group..."

    $groupifyBody = [ordered]@{
        displayName = $TeamDisplayName
        alias       = $Alias
        isPublic    = $false
    }
    if ($Owners.Count -gt 0) {
        $groupifyBody.owners = @($Owners | ForEach-Object { @{ userPrincipalName = $_ } })
    }

    Invoke-MgGraphRequest -Method POST `
        -Uri         "https://graph.microsoft.com/beta/sites/$siteId/groupify" `
        -Body        ($groupifyBody | ConvertTo-Json -Depth 5) `
        -ContentType 'application/json'

    Write-Host "  Groupify submitted. Polling for M365 Group provisioning..."

    $maxWaitSec = 90
    $waited     = 0
    $interval   = 5

    do {
        Start-Sleep -Seconds $interval
        $waited += $interval
        $group = Get-MgGroup -Filter "mailNickname eq '$Alias'" -ErrorAction SilentlyContinue
        if ($group) {
            Write-Host "  M365 Group provisioned - ID: $($group.Id)"
        } else {
            Write-Host "  Waiting... ($waited / $maxWaitSec s)"
        }
    } while (-not $group -and $waited -lt $maxWaitSec)

    if (-not $group) {
        Write-Error "M365 Group '$Alias' not found after ${maxWaitSec}s. Check Entra admin center, then retry with -GroupId <guid>"
    }
}

Write-Host ""

# ---------------------------------------------------------------------------
# Phase 2: Add Teams to the M365 Group
# ---------------------------------------------------------------------------
Write-Host "--------------------------------------------------------------"
Write-Host "Phase 2: Add Teams"
Write-Host "  Creating Teams team for group $($group.Id)..."

$teamBody = @{
    memberSettings    = @{ allowCreateUpdateChannels = $true }
    messagingSettings = @{ allowUserEditMessages = $true; allowUserDeleteMessages = $true }
    funSettings       = @{ allowGiphy = $false }
} | ConvertTo-Json -Depth 4

try {
    Invoke-MgGraphRequest `
        -Method      PUT `
        -Uri         "https://graph.microsoft.com/v1.0/groups/$($group.Id)/team" `
        -Body        $teamBody `
        -ContentType 'application/json'
    Write-Host "  Teams team created: $TeamDisplayName"
}
catch {
    # 409 Conflict means a Teams team already exists on this group
    if ($_.Exception.Response -and $_.Exception.Response.StatusCode -eq 409) {
        Write-Host "  Teams team already exists on this group (no change)."
    }
    else {
        Write-Warning "  Teams creation returned an error: $_"
        Write-Warning "  The M365 Group was created successfully. Add Teams manually if needed:"
        Write-Warning "    Teams app -> Create team -> From existing Microsoft 365 group -> '$TeamDisplayName'"
    }
}

Write-Host ""

# ---------------------------------------------------------------------------
# Phase 3: Populate M365 Group membership
# ---------------------------------------------------------------------------
Write-Host "--------------------------------------------------------------"
Write-Host "Phase 3: Populate M365 Group membership"

$addedOwners  = [System.Collections.Generic.List[string]]::new()
$addedMembers = [System.Collections.Generic.List[string]]::new()
$failedUsers  = [System.Collections.Generic.List[string]]::new()

if ($Owners.Count -eq 0 -and $Members.Count -eq 0) {
    Write-Host "  No owners or members supplied - skipping."
    Write-Host "  Add members later via Entra admin center or re-run with -Owners / -Members."
}
else {
    foreach ($upn in $Owners) {
        try {
            $user = Get-MgUser -UserId $upn -ErrorAction Stop
            New-MgGroupOwner -GroupId $group.Id -DirectoryObjectId $user.Id -ErrorAction Stop
            Write-Host "  Owner  added : $upn"
            $addedOwners.Add($upn)
        }
        catch {
            Write-Warning "  Owner  FAIL  : $upn -- $_"
            $failedUsers.Add("Owner:$upn")
        }
    }

    foreach ($upn in $Members) {
        try {
            $user = Get-MgUser -UserId $upn -ErrorAction Stop
            New-MgGroupMember -GroupId $group.Id -DirectoryObjectId $user.Id -ErrorAction Stop
            Write-Host "  Member added : $upn"
            $addedMembers.Add($upn)
        }
        catch {
            Write-Warning "  Member FAIL  : $upn -- $_"
            $failedUsers.Add("Member:$upn")
        }
    }
}

Write-Host ""

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-MgGraph } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
Write-Host "=============================================================="
Write-Host "  Convert-DstSiteToTeams complete"
Write-Host "=============================================================="
Write-Host "  Site URL        : $SiteUrl"
Write-Host "  M365 Group      : $TeamDisplayName  (alias: $Alias)"
Write-Host "  Group ID        : $($group.Id)"
Write-Host "  Owners added    : $($addedOwners.Count)"
Write-Host "  Members added   : $($addedMembers.Count)"
if ($failedUsers.Count -gt 0) {
    Write-Host "  Failed users    : $($failedUsers.Count) - check warnings above"
}
Write-Host ""
Write-Host "  BitTitan path unchanged: sites/$Alias/Shared Documents"
Write-Host ""
Write-Host "  NEXT STEPS:"
Write-Host "  1. BitTitan - re-run Verify Credentials on $Alias connector"
Write-Host "  2. Teams app - confirm '$TeamDisplayName' team appears"
Write-Host "     Files tab should show Shared Documents library"
Write-Host "  3. Entra admin center - verify M365 Group membership"
Write-Host "     https://entra.microsoft.com - Groups - $TeamDisplayName"
Write-Host "  4. SharePoint admin center - confirm site shows as Group-connected"
Write-Host "     https://[destination-tenant]-admin.sharepoint.com"
Write-Host "=============================================================="
