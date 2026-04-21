#Requires -Version 5.1

<#
.SYNOPSIS
    Exports a SharePoint Online site inventory from the source [Source Tenant] tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Exports two CSV files to .\output\<timestamp>\ covering:
      - SharePoint site collections (team sites, comm sites, etc.)  → sharepoint-sites.csv
      - Personal OneDrive sites                                      → onedrive-sites.csv

    Use this output to scope SharePoint content, identify owners, and size the migration
    for the [Client] separation project.

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
        (Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force)
      - SharePoint Administrator or Global Administrator credentials for the [Source Tenant] source tenant

    IMPORTANT: Set $adminUrl below to match your actual tenant before running.

    Run as (Windows PowerShell 5.1):
      powershell.exe -ExecutionPolicy Bypass -File .\Get-SrcSharePointInventory.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THIS before running !!
# ---------------------------------------------------------------------------
$adminUrl = 'https://[source-tenant]-admin.sharepoint.com'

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
# Connect to SharePoint Online (source [Source Tenant] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to SharePoint Online - a browser window will open for authentication..."
Connect-SPOService -Url $adminUrl

# ---------------------------------------------------------------------------
# 1. SharePoint site collections (excluding OneDrive personal sites)
# ---------------------------------------------------------------------------
Write-Host "Exporting SharePoint site collections..."

$spSites = Get-SPOSite -Limit All | Select-Object `
    Title,
    Url,
    Template,
    @{ N='StorageUsageMB';  E={ $_.StorageUsageCurrent } },
    @{ N='StorageQuotaMB';  E={ $_.StorageQuota } },
    Owner,
    LastContentModifiedDate,
    SharingCapability,
    IsHubSite,
    Status

$spSites | Sort-Object StorageUsageMB -Descending |
    Export-Csv -Path "$outputDir\sharepoint-sites.csv" -NoTypeInformation -Encoding UTF8

Write-Host "  -> $($spSites.Count) site collections written to sharepoint-sites.csv"

# ---------------------------------------------------------------------------
# 2. OneDrive personal sites
# ---------------------------------------------------------------------------
Write-Host "Exporting OneDrive personal sites..."

$odSites = Get-SPOSite -Limit All -IncludePersonalSite $true `
    -Filter "Url -like '-my.sharepoint.com/personal/'" |
    Select-Object `
        Owner,
        Url,
        @{ N='StorageUsageMB'; E={ $_.StorageUsageCurrent } },
        LastContentModifiedDate,
        Status

$odSites | Sort-Object StorageUsageMB -Descending |
    Export-Csv -Path "$outputDir\onedrive-sites.csv" -NoTypeInformation -Encoding UTF8

Write-Host "  -> $($odSites.Count) OneDrive sites written to onedrive-sites.csv"

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

$spCount  = if ($spSites) { @($spSites).Count } else { 0 }
$odCount  = if ($odSites) { @($odSites).Count } else { 0 }
$spTotalGB = [math]::Round(($spSites | Measure-Object StorageUsageMB -Sum).Sum / 1024, 2)
$odTotalGB = [math]::Round(($odSites | Measure-Object StorageUsageMB -Sum).Sum / 1024, 2)

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Export complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  SharePoint sites   : $spCount   - $spTotalGB GB  -> sharepoint-sites.csv"
Write-Host "  OneDrive sites     : $odCount   - $odTotalGB GB  -> onedrive-sites.csv"
Write-Host ""
Write-Host "  Output folder: $outputDir"
Write-Host ""
Write-Host "  Next step: review sharepoint-sites.csv to identify sites in"
Write-Host "  scope for migration vs. sites that stay in the [Source Tenant] tenant."
Write-Host "=============================================================="
