#Requires -Version 5.1

<#
.SYNOPSIS
    Exports SharePoint Online site permissions from the source [Source Tenant] tenant (filtered, group-level).

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    v02 changes from v01:
      - Excludes SharePoint internal pseudo-groups (SharingLinks, Limited Access System Group,
        Style Resource Readers, SharePointHome OrgLinks)
      - Skips test and development sites (configurable via $excludedSiteTitles)
      - Consolidates output to one row per (site, group) with a pipe-delimited DstMembers
        column listing all members as "DisplayName (LoginName)"

    Reads an existing sharepoint-sites.csv (produced by Get-SrcSharePointInventory.ps1)
    and for each site exports:
      - SharePoint groups and their members (aggregated)
      - Site collection administrators (aggregated)

    Output files written to .\output\<timestamp>\:
      - sharepoint-permissions-dst.csv  — one row per (site, group)
      - permissions-errors.csv           — sites that could not be queried

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
        (Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force)
      - SharePoint Administrator or Global Administrator credentials for the [Source Tenant] source tenant

    IMPORTANT: Set $adminUrl and $inputCsv below before running.

    Run as (Windows PowerShell 5.1):
      powershell.exe -ExecutionPolicy Bypass -File .\Get-SrcSharePointPermissions_v02.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THESE before running !!
# ---------------------------------------------------------------------------
$adminUrl = 'https://[source-tenant]-admin.sharepoint.com'
$inputCsv = '.\output\m365-related\sharepoint-sites.csv'   # path to existing inventory CSV

# Site titles to skip (case-insensitive; supports wildcards). Extend as needed.
$excludedSiteTitles = @(
    'test',
    '[Source Tenant] Development Site',
    '*dev*',
    '*sandbox*'
)

# ---------------------------------------------------------------------------
# SharePoint internal pseudo-group patterns to exclude (case-insensitive wildcards/exact).
# These groups have no actionable permission meaning for migration planning.
# ---------------------------------------------------------------------------
$excludedGroupPatterns = @(
    'SharingLinks*',
    'Limited Access System Group*',
    'Style Resource Readers',
    'SharePointHome OrgLinks*'
)

# Helper: returns $true if $name matches any pattern in $excludedGroupPatterns
function Test-GroupExcluded {
    param([string]$Name)
    foreach ($pattern in $excludedGroupPatterns) {
        if ($Name -ilike $pattern) { return $true }
    }
    return $false
}

# Helper: returns $true if $title matches any entry in $excludedSiteTitles
function Test-SiteExcluded {
    param([string]$Title)
    foreach ($pattern in $excludedSiteTitles) {
        if ($Title -ilike $pattern) { return $true }
    }
    return $false
}

# ---------------------------------------------------------------------------
# Ensure Microsoft.Online.SharePoint.PowerShell module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module Microsoft.Online.SharePoint.PowerShell -ListAvailable)) {
    Write-Host "Installing Microsoft.Online.SharePoint.PowerShell module..."
    Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force
}
Import-Module Microsoft.Online.SharePoint.PowerShell -WarningAction SilentlyContinue

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Load input CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $inputCsv)) {
    Write-Error "Input CSV not found: $inputCsv`nUpdate the `$inputCsv variable at the top of the script."
}
$sites = Import-Csv $inputCsv
Write-Host "Loaded $($sites.Count) sites from $inputCsv`n"

# ---------------------------------------------------------------------------
# Connect to SharePoint Online (source [Source Tenant] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to SharePoint Online - a browser window will open for authentication..."
Connect-SPOService -Url $adminUrl

# ---------------------------------------------------------------------------
# Enumerate permissions for each site
# ---------------------------------------------------------------------------
$permRows    = [System.Collections.Generic.List[PSCustomObject]]::new()
$errorRows   = [System.Collections.Generic.List[PSCustomObject]]::new()
$skippedSites = 0

$total = $sites.Count
$i = 0

foreach ($site in $sites) {
    $i++
    $siteUrl   = $site.Url
    $siteTitle = $site.Title

    # -- Skip test/dev sites -------------------------------------------------
    if (Test-SiteExcluded -Title $siteTitle) {
        Write-Host "[$i/$total] SKIPPED (excluded title): $siteTitle"
        $skippedSites++
        continue
    }

    Write-Host "[$i/$total] $siteTitle"

    try {
        # -- Site collection admins (aggregated) -----------------------------
        $admins = Get-SPOUser -Site $siteUrl -ErrorAction Stop |
                  Where-Object { $_.IsSiteAdmin -eq $true }

        if ($admins) {
            $memberStrings = foreach ($u in $admins) {
                "$($u.DisplayName) ($($u.LoginName))"
            }
            $permRows.Add([PSCustomObject]@{
                SiteTitle    = $siteTitle
                SiteUrl      = $siteUrl
                GroupName    = 'Site Collection Administrators'
                GroupRole    = 'Admin'
                IsAdmin      = $true
                DstMembers  = ($memberStrings -join ' | ')
            })
        }

        # -- SharePoint groups (aggregated, filtered) ------------------------
        $groups = Get-SPOSiteGroup -Site $siteUrl -ErrorAction Stop

        foreach ($group in $groups) {
            # Skip internal pseudo-groups
            if (Test-GroupExcluded -Name $group.Title) {
                continue
            }

            # Infer a role label from the group title (best effort)
            $role = switch -Wildcard ($group.Title) {
                '*Owner*'   { 'Owner'   }
                '*Member*'  { 'Member'  }
                '*Visitor*' { 'Visitor' }
                default     { 'Custom'  }
            }

            $members = Get-SPOUser -Site $siteUrl -Group $group.Title -ErrorAction Stop

            if ($members) {
                $isAdmin = ($members | Where-Object { $_.IsSiteAdmin -eq $true }) -as [bool]

                $memberStrings = foreach ($u in $members) {
                    "$($u.DisplayName) ($($u.LoginName))"
                }

                $permRows.Add([PSCustomObject]@{
                    SiteTitle    = $siteTitle
                    SiteUrl      = $siteUrl
                    GroupName    = $group.Title
                    GroupRole    = $role
                    IsAdmin      = $isAdmin
                    DstMembers  = ($memberStrings -join ' | ')
                })
            }
        }
    }
    catch {
        Write-Warning "  ERROR on $siteUrl : $_"
        $errorRows.Add([PSCustomObject]@{
            SiteUrl      = $siteUrl
            SiteTitle    = $siteTitle
            ErrorMessage = $_.Exception.Message
        })
    }
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$permOut  = "$outputDir\sharepoint-permissions-dst.csv"
$errorOut = "$outputDir\permissions-errors.csv"

$permRows  | Export-Csv -Path $permOut  -NoTypeInformation -Encoding UTF8
$errorRows | Export-Csv -Path $errorOut -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

$sitesProcessed = $total - $skippedSites - $errorRows.Count

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Export complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Sites in input   : $total"
Write-Host "  Sites skipped    : $skippedSites  (excluded titles)"
Write-Host "  Sites errored    : $($errorRows.Count)   -> permissions-errors.csv"
Write-Host "  Sites processed  : $sitesProcessed"
Write-Host "  Groups in output : $($permRows.Count)   -> sharepoint-permissions-dst.csv"
Write-Host ""
Write-Host "  Output folder: $outputDir"
Write-Host "=============================================================="
