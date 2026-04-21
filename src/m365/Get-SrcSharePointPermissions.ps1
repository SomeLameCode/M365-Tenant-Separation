#Requires -Version 5.1

<#
.SYNOPSIS
    Exports SharePoint Online site permissions from the source [Source Tenant] tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Reads an existing sharepoint-sites.csv (produced by Get-SrcSharePointInventory.ps1)
    and for each site exports:
      - SharePoint groups and their members
      - Site collection administrators

    Output files written to .\output\<timestamp>\:
      - sharepoint-permissions.csv  — one row per (site, group, user)
      - permissions-errors.csv      — sites that could not be queried

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
        (Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force)
      - SharePoint Administrator or Global Administrator credentials for the [Source Tenant] source tenant

    IMPORTANT: Set $adminUrl and $inputCsv below before running.

    Run as (Windows PowerShell 5.1):
      powershell.exe -ExecutionPolicy Bypass -File .\Get-SrcSharePointPermissions.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THESE before running !!
# ---------------------------------------------------------------------------
$adminUrl = 'https://[source-tenant]-admin.sharepoint.com'
$inputCsv = '.\output\m365-related\sharepoint-sites.csv'   # path to existing inventory CSV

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
$permRows  = [System.Collections.Generic.List[PSCustomObject]]::new()
$errorRows = [System.Collections.Generic.List[PSCustomObject]]::new()

$total = $sites.Count
$i = 0

foreach ($site in $sites) {
    $i++
    $siteUrl   = $site.Url
    $siteTitle = $site.Title
    Write-Host "[$i/$total] $siteTitle"

    try {
        # -- Site collection admins ------------------------------------------
        $admins = Get-SPOUser -Site $siteUrl -ErrorAction Stop |
                  Where-Object { $_.IsSiteAdmin -eq $true }

        foreach ($u in $admins) {
            $permRows.Add([PSCustomObject]@{
                SiteTitle       = $siteTitle
                SiteUrl         = $siteUrl
                GroupName       = 'Site Collection Administrators'
                GroupRole       = 'Admin'
                UserLoginName   = $u.LoginName
                UserDisplayName = $u.DisplayName
                UserEmail       = $u.Email
                IsAdmin         = $true
            })
        }

        # -- SharePoint groups and their members -----------------------------
        $groups = Get-SPOSiteGroup -Site $siteUrl -ErrorAction Stop

        foreach ($group in $groups) {
            # Infer a role label from the group title (best effort)
            $role = switch -Wildcard ($group.Title) {
                '*Owner*'   { 'Owner'   }
                '*Member*'  { 'Member'  }
                '*Visitor*' { 'Visitor' }
                default     { 'Custom'  }
            }

            $members = Get-SPOUser -Site $siteUrl -Group $group.Title -ErrorAction Stop

            foreach ($u in $members) {
                $permRows.Add([PSCustomObject]@{
                    SiteTitle       = $siteTitle
                    SiteUrl         = $siteUrl
                    GroupName       = $group.Title
                    GroupRole       = $role
                    UserLoginName   = $u.LoginName
                    UserDisplayName = $u.DisplayName
                    UserEmail       = $u.Email
                    IsAdmin         = $u.IsSiteAdmin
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
$permOut  = "$outputDir\sharepoint-permissions.csv"
$errorOut = "$outputDir\permissions-errors.csv"

$permRows  | Export-Csv -Path $permOut  -NoTypeInformation -Encoding UTF8
$errorRows | Export-Csv -Path $errorOut -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Export complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Sites processed : $total"
Write-Host "  Permission rows : $($permRows.Count)   -> sharepoint-permissions.csv"
Write-Host "  Errors          : $($errorRows.Count)   -> permissions-errors.csv"
Write-Host ""
Write-Host "  Output folder: $outputDir"
Write-Host "=============================================================="
