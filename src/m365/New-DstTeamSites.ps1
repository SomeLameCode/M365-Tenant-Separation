#Requires -Version 5.1

<#
.SYNOPSIS
    Deletes the existing STS#3 SharePoint sites in [Client] and recreates them as
    full M365 Group-connected Teams sites (Group + Teams + SharePoint in one operation).

.DESCRIPTION
    The original [Client] SharePoint sites were created as STS#3 (modern team site,
    no M365 Group) to satisfy BitTitan MigrationWiz destination requirements. This script
    replaces each STS#3 site with a proper M365 Group + Teams + SharePoint site by:

      Step 1 - Delete existing STS#3 site (Remove-SPOSite)
      Step 2 - Purge from SharePoint recycle bin (Remove-SPODeletedSite)
               REQUIRED: SharePoint holds the URL for 93 days unless permanently deleted.
      Step 3 - Create Teams team with same MailNickName (New-Team)
               New-Team creates: M365 Group + Teams team + SharePoint team site.
               The SharePoint site provisions at the IDENTICAL URL (sites/{slug}).
      Step 4 - Poll until the SharePoint site is available (Get-SPOSite)
      Step 5 - Grant Site Collection Administrator to the migration account (Set-SPOUser)
      Step 6 - Export migrationwiz-line-items.csv with identical paths to the original

    BitTitan MigrationWiz connector paths (sites/{slug}/Shared Documents) are unchanged
    after recreation. Verify Credentials and prestage must be re-run after this script.

    Permissions applied by Set-DstSharePointPermissions.ps1 are lost when the site is
    deleted and must be re-applied after this script completes.

.PARAMETER OwnerUpn
    UPN of the [Client] admin account. Granted Site Collection Administrator on each
    recreated site and used as the Teams team owner.
    Example: admin@[destination-tenant].onmicrosoft.com

.PARAMETER SiteFilter
    Optional URL slug to process a single site only. Use for test runs.
    Example: -SiteFilter "[SP-Group-1]"
    Omit to process all 11 Team sites in the input CSV.

.PARAMETER ListOnly
    Prints what would be done without connecting or making any changes.

.NOTES
    Prerequisites:
      - PowerShell 7  (run as: pwsh)
      - MicrosoftTeams module:
          Install-Module MicrosoftTeams -Scope CurrentUser -Force
      - Microsoft.Online.SharePoint.PowerShell module (already installed):
          Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force
      - Global Admin or SharePoint Admin + Teams Admin credentials for [Client]

    After this script completes (per site):
      1. Re-run Set-DstSharePointPermissions.ps1 to restore site permissions
      2. BitTitan - re-run Verify Credentials on the site connector
      3. BitTitan - re-run prestage pass for the site

    Test run ([SP-Group-1] only):
      powershell.exe -ExecutionPolicy Bypass -File .\New-DstTeamSites.ps1 `
          -OwnerUpn "admin@[destination-tenant].onmicrosoft.com" `
          -SiteFilter "[SP-Group-1]" `
          -ListOnly

      powershell.exe -ExecutionPolicy Bypass -File .\New-DstTeamSites.ps1 `
          -OwnerUpn "admin@[destination-tenant].onmicrosoft.com" `
          -SiteFilter "[SP-Group-1]"

    Full run (all 11 sites, after test passes):
      powershell.exe -ExecutionPolicy Bypass -File .\New-DstTeamSites.ps1 `
          -OwnerUpn "admin@[destination-tenant].onmicrosoft.com"
#>

param(
    [Parameter(Mandatory)]
    [string]$OwnerUpn,

    [string]$SiteFilter,

    [switch]$ListOnly
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$adminUrl      = 'https://[destination-tenant]-admin.sharepoint.com'
$destTenantUrl = 'https://[destination-tenant].sharepoint.com'
$inputCsv      = Join-Path $PSScriptRoot 'input\SharepointSitesToMigrate.csv'
$defaultLibrary = 'Shared Documents'
$pollMaxSec    = 300   # 5 minutes max wait for SharePoint site to provision
$pollInterval  = 15

# ---------------------------------------------------------------------------
# Module check and import
# ---------------------------------------------------------------------------
$requiredModules = @('MicrosoftTeams', 'Microsoft.Online.SharePoint.PowerShell')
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

Import-Module Microsoft.Online.SharePoint.PowerShell -WarningAction SilentlyContinue
Import-Module MicrosoftTeams -WarningAction SilentlyContinue

# ---------------------------------------------------------------------------
# Load and filter CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    Write-Error "Input CSV not found: $inputCsv"
}

$rawContent   = (Get-Content -Path $inputCsv -Raw -Encoding UTF8).TrimStart([char]0xFEFF)
$allSites     = $rawContent | ConvertFrom-Csv
$teamSites    = @($allSites | Where-Object { $_.Template -eq 'Team site' -and $_.Status -ne 'Done' })

if ($SiteFilter) {
    $teamSites = @($teamSites | Where-Object { $_.URL -like "*$SiteFilter*" })
    if ($teamSites.Count -eq 0) {
        Write-Error "No team sites found matching SiteFilter '$SiteFilter'. Check the URL slug."
    }
}

Write-Host ""
Write-Host "New-DstTeamSites"
Write-Host "  Input CSV   : $inputCsv"
Write-Host "  Sites scope : $($teamSites.Count)$(if ($SiteFilter) { "  (filtered: $SiteFilter)" })"
Write-Host "  Owner UPN   : $OwnerUpn"
Write-Host ""

# ---------------------------------------------------------------------------
# ListOnly - preview and exit
# ---------------------------------------------------------------------------
if ($ListOnly) {
    Write-Host "LISTONLY - actions that would be taken per site (no changes made):"
    Write-Host ""
    $n = 0
    foreach ($site in $teamSites) {
        $n++
        $slug    = $site.URL.Split('/')[-1]
        $destUrl = "$destTenantUrl/sites/$slug"
        Write-Host ("  [{0,2}] {1}" -f $n, $site.Site_name)
        Write-Host ("         Slug     : {0}" -f $slug)
        Write-Host ("         Dest URL : {0}" -f $destUrl)
        Write-Host "         Step 1   : Remove-SPOSite (move to recycle bin)"
        Write-Host "         Step 2   : Remove-SPODeletedSite (purge URL)"
        Write-Host ("         Step 3   : New-Team -DisplayName '{0}' -MailNickName '{1}'" -f $site.Site_name, $slug)
        Write-Host "         Step 4   : Poll Get-SPOSite until site provisions"
        Write-Host ("         Step 5   : Grant SC Admin to {0}" -f $OwnerUpn)
        Write-Host ""
    }
    Write-Host "  BitTitan paths unchanged: sites/{slug}/Shared Documents"
    Write-Host ""
    Write-Host "Re-run without -ListOnly to execute."
    return
}

# ---------------------------------------------------------------------------
# Connect - MicrosoftTeams (for New-Team)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Microsoft Teams - a browser window will open..."
Connect-MicrosoftTeams | Out-Null
Write-Host "  Teams connected."
Write-Host ""

# ---------------------------------------------------------------------------
# Connect - SharePoint Online (for delete, purge, admin grant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Client] SharePoint Online - a browser window will open..."
Connect-SPOService -Url $adminUrl
Write-Host "  SPO connected."
Write-Host ""

# ---------------------------------------------------------------------------
# Process sites
# ---------------------------------------------------------------------------
$results = [System.Collections.Generic.List[PSCustomObject]]::new()
$errors  = [System.Collections.Generic.List[PSCustomObject]]::new()
$i       = 0
$total   = $teamSites.Count

foreach ($site in $teamSites) {
    $i++
    $slug    = $site.URL.Split('/')[-1]
    $destUrl = "$destTenantUrl/sites/$slug"
    $title   = $site.Site_name

    Write-Host "[$i/$total] $title  ($slug)"

    try {
        # ------------------------------------------------------------------
        # Step 1: Delete existing STS#3 site
        # ------------------------------------------------------------------
        Write-Host "  Step 1: Deleting STS#3 site..."
        $existing = $null
        try {
            $existing = Get-SPOSite -Identity $destUrl -ErrorAction Stop
        }
        catch {
            $existing = $null
        }

        if ($existing) {
            Remove-SPOSite -Identity $destUrl -Confirm:$false
            Write-Host "         Moved to recycle bin."
        }
        else {
            Write-Host "         Site not found - skipping delete (may already be deleted)."
        }

        # ------------------------------------------------------------------
        # Step 2: Purge from recycle bin so URL is immediately available
        # ------------------------------------------------------------------
        Write-Host "  Step 2: Purging from recycle bin..."
        try {
            Remove-SPODeletedSite -Identity $destUrl -Confirm:$false
            Write-Host "         URL released."
        }
        catch {
            Write-Host "         Not in recycle bin (already purged or never existed)."
        }

        # ------------------------------------------------------------------
        # Step 3: Create Teams team (creates M365 Group + Teams + SharePoint)
        # ------------------------------------------------------------------
        Write-Host "  Step 3: Creating Teams team  '$title'  (MailNickName: $slug)..."
        $team = New-Team -DisplayName $title -MailNickName $slug -Visibility Private
        Write-Host "         Team created - Group ID: $($team.GroupId)"

        # ------------------------------------------------------------------
        # Step 4: Poll until SharePoint site provisions at the same URL
        # ------------------------------------------------------------------
        Write-Host "  Step 4: Waiting for SharePoint site to provision..."
        $spoSite  = $null
        $waited   = 0
        do {
            Start-Sleep -Seconds $pollInterval
            $waited += $pollInterval
            try {
                $spoSite = Get-SPOSite -Identity $destUrl -ErrorAction Stop
            }
            catch {
                $spoSite = $null
            }
            if ($spoSite) {
                Write-Host "         Site available after ${waited}s: $destUrl"
            }
            else {
                Write-Host "         Still provisioning... (${waited}s / ${pollMaxSec}s)"
            }
        } while (-not $spoSite -and $waited -lt $pollMaxSec)

        if (-not $spoSite) {
            throw "SharePoint site did not appear at $destUrl after ${pollMaxSec}s"
        }

        # ------------------------------------------------------------------
        # Step 5: Grant Site Collection Administrator to migration account
        # ------------------------------------------------------------------
        Write-Host "  Step 5: Granting Site Collection Admin to $OwnerUpn..."
        Set-SPOUser -Site $destUrl -LoginName $OwnerUpn -IsSiteCollectionAdmin $true | Out-Null
        Write-Host "         SC Admin granted."

        $results.Add([PSCustomObject]@{
            Status         = 'Created'
            SiteName       = $title
            Slug           = $slug
            DestinationUrl = $destUrl
            GroupId        = $team.GroupId
        })
        Write-Host "  OK"
    }
    catch {
        Write-Warning "  ERROR: $_"
        $errors.Add([PSCustomObject]@{
            SiteName     = $title
            Slug         = $slug
            DestUrl      = $destUrl
            ErrorMessage = $_.Exception.Message
        })
    }

    Write-Host ""
}

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-MicrosoftTeams } catch { <# ignore #> }
try { Disconnect-SPOService     } catch { <# ignore #> }

# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path $PSScriptRoot "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null

$resultOut = "$outputDir\dst-team-sites-created.csv"
$errorOut  = "$outputDir\dst-team-sites-errors.csv"
$mwizOut   = "$outputDir\migrationwiz-line-items.csv"

$results | Export-Csv -Path $resultOut -NoTypeInformation -Encoding UTF8
$errors  | Export-Csv -Path $errorOut  -NoTypeInformation -Encoding UTF8

$mwizRows = foreach ($row in $results) {
    $srcSlug = ($allSites | Where-Object { $_.URL -like "*$($row.Slug)*" } | Select-Object -First 1).URL.Split('/')[-1]
    [PSCustomObject]@{
        SiteName        = $row.SiteName
        SourceItem      = "sites/$srcSlug/$defaultLibrary"
        DestinationItem = "sites/$($row.Slug)/$defaultLibrary"
        GroupId         = $row.GroupId
        Notes           = ''
    }
}
$mwizRows | Export-Csv -Path $mwizOut -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
$created  = @($results | Where-Object { $_.Status -eq 'Created' }).Count
$errCount = $errors.Count

Write-Host ""
Write-Host "=============================================================="
Write-Host "  New-DstTeamSites complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Sites processed : $total"
Write-Host "  Created OK      : $created"
Write-Host "  Errors          : $errCount"
Write-Host ""
Write-Host "  Output: $outputDir"
Write-Host "    dst-team-sites-created.csv  - creation log with Group IDs"
if ($errCount -gt 0) {
Write-Host "    dst-team-sites-errors.csv   - failed sites (investigate and re-run)"
}
Write-Host "    migrationwiz-line-items.csv  - BitTitan Source/Destination paths (unchanged)"
Write-Host ""
Write-Host "  NEXT STEPS (per recreated site):"
Write-Host "  1. Re-apply permissions:"
$permCmd = "powershell.exe -ExecutionPolicy Bypass -File .\Set-DstSharePointPermissions.ps1"
if ($SiteFilter) { $permCmd += " -SiteFilter $SiteFilter" }
Write-Host "     $permCmd"
Write-Host "  2. BitTitan - re-run Verify Credentials on each site connector"
Write-Host "     Paths are unchanged: sites/{slug}/Shared Documents"
Write-Host "  3. BitTitan - re-run prestage pass for each site"
Write-Host "  4. SharePoint Admin Center - confirm sites show as Group-connected:"
Write-Host "     https://[destination-tenant]-admin.sharepoint.com"
Write-Host "  5. Teams app - confirm team appears with Files tab"
Write-Host "=============================================================="
