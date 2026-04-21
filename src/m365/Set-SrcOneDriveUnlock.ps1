#Requires -Version 5.1

<#
.SYNOPSIS
    Unlocks [Source Tenant] OneDrive personal sites that are in a locked state, and optionally
    adds a specified account as Site Collection Admin on each site.

.DESCRIPTION
    MAKES CHANGES to the source ([Source Tenant]) tenant. Run with care.

    Reads the CSV produced by Get-SrcOneDriveSiteStatus.ps1 and, for each site where
    LockState is not "Unlock", calls Set-SPOSite -LockState Unlock.

    Optionally adds a specified admin account as Site Collection Admin on all sites in
    the input CSV. This is required when BitTitan cannot add the admin automatically
    (as in the error: "site is locked, please make sure the user is added as site admin manually").

    Output files written to .\output\<timestamp>\:
      - [source-tenant]-onedrive-unlock-<timestamp>.csv  -- one row per site with action taken

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
        (Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force)
      - SharePoint Administrator or Global Administrator credentials for the [Source Tenant] source tenant

    Input file:
      The CSV output from Get-SrcOneDriveSiteStatus.ps1
      (.\output\<timestamp>\[source-tenant]-onedrive-site-status-<timestamp>.csv)

    Run as (Windows PowerShell 5.1):
      powershell.exe -ExecutionPolicy Bypass -File .\src\Set-SrcOneDriveUnlock.ps1 `
          -StatusCsv ".\output\<timestamp>\[source-tenant]-onedrive-site-status-<timestamp>.csv" `
          [-AdminLoginName "admin2-adm@[SOURCE-TENANT-DOMAIN]"]

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

param(
    # Path to the CSV from Get-SrcOneDriveSiteStatus.ps1
    [Parameter(Mandatory = $true)]
    [string]$StatusCsv,

    # If provided, this account will be added as Site Collection Admin on every site in the CSV.
    # Use this to pre-authorise the BitTitan delegated admin so it can read source files.
    [Parameter(Mandatory = $false)]
    [string]$AdminLoginName = ''
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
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
# Load status CSV
# ---------------------------------------------------------------------------
if (-not (Test-Path $StatusCsv)) {
    Write-Error "Status CSV not found: $StatusCsv`nRun Get-SrcOneDriveSiteStatus.ps1 first."
}
$sites = Import-Csv $StatusCsv
Write-Host "Loaded $($sites.Count) sites from $StatusCsv`n"

if ($AdminLoginName) {
    Write-Host "Will add '$AdminLoginName' as Site Collection Admin on all sites.`n"
}

# ---------------------------------------------------------------------------
# Connect to SharePoint Online (source [Source Tenant] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to SharePoint Online ([Source Tenant]) - a browser window will open for authentication..."
Connect-SPOService -Url $adminUrl

# ---------------------------------------------------------------------------
# Process each site
# ---------------------------------------------------------------------------
$results       = [System.Collections.Generic.List[PSCustomObject]]::new()
$countUnlocked = 0
$countAlready  = 0
$countAdminOk  = 0
$countFailed   = 0
$total         = $sites.Count
$i             = 0

foreach ($site in $sites) {
    $i++
    $upn      = $site.UserPrincipalName
    $name     = $site.DisplayName
    $siteUrl  = $site.SiteUrl
    $prevLock = $site.LockState

    Write-Host "[$i/$total] $name ($upn)"

    $unlockAction = 'Skipped'
    $adminAction  = 'Skipped'
    $errorMsg     = ''

    # -- Unlock (always, to clear NoAdditions / ReadOnly / NoAccess states) --
    # Get-SPOSite.LockState can report 'Unlock' while the site is effectively in NoAdditions
    # state, causing Set-SPOUser to fail with "Additions to this Web site have been blocked".
    # Forcing Set-SPOSite -LockState Unlock on every site is idempotent and safe.
    if ($prevLock -eq 'Unknown' -or $prevLock -eq '') {
        Write-Host "  SKIP - site was not found or in error state previously." -ForegroundColor Yellow
        $unlockAction = 'SkippedNotFound'
    }
    else {
        $verb = if ($prevLock -eq 'Unlock') { 'Force-unlock (ensure clean state)' } else { "Unlock (was '$prevLock')" }
        Write-Host "  $verb..." -NoNewline
        try {
            Set-SPOSite -Identity $siteUrl -LockState Unlock -ErrorAction Stop
            Write-Host " OK" -ForegroundColor Green
            if ($prevLock -eq 'Unlock') {
                $unlockAction = 'ForceUnlocked'
                $countAlready++
            } else {
                $unlockAction = 'Unlocked'
                $countUnlocked++
            }
        }
        catch {
            Write-Host " FAILED" -ForegroundColor Red
            Write-Warning "  $($_.Exception.Message)"
            $unlockAction = 'UnlockFailed'
            $errorMsg = $_.Exception.Message
            $countFailed++
        }
    }

    # -- Add site collection admin if requested --
    if ($AdminLoginName -and $unlockAction -ne 'SkippedNotFound' -and $unlockAction -ne 'UnlockFailed') {
        Write-Host "  Adding '$AdminLoginName' as Site Collection Admin..." -NoNewline
        try {
            Set-SPOUser -Site $siteUrl -LoginName $AdminLoginName -IsSiteCollectionAdmin $true -ErrorAction Stop
            Write-Host " OK" -ForegroundColor Green
            $adminAction = 'Added'
            $countAdminOk++
        }
        catch {
            Write-Host " FAILED" -ForegroundColor Red
            Write-Warning "  $($_.Exception.Message)"
            $adminAction = 'AddFailed'
            if ($errorMsg) { $errorMsg += ' | ' }
            $errorMsg += $_.Exception.Message
            $countFailed++
        }
    }

    $results.Add([PSCustomObject]@{
        DisplayName       = $name
        UserPrincipalName = $upn
        SiteUrl           = $siteUrl
        PreviousLockState = $prevLock
        UnlockAction      = $unlockAction
        AdminAction       = $adminAction
        Error             = $errorMsg
    })
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\[source-tenant]-onedrive-unlock-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Set-SrcOneDriveUnlock complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Input CSV         : $StatusCsv"
Write-Host "  Sites processed   : $total"
Write-Host "    Force-unlocked  : $countAlready"
Write-Host "    Unlocked (was locked): $countUnlocked"
if ($AdminLoginName) {
    Write-Host "  Admin added       : $countAdminOk"
} else {
    Write-Host "  (No admin account specified)"
}
Write-Host "    Errors          : $countFailed"
Write-Host "  Output folder     : $outputDir"
Write-Host "  Results CSV       : $resultCsv"
Write-Host ""
Write-Host "  Next steps:"
Write-Host "    1. Review results CSV for any errors"
Write-Host "    2. Re-run Get-SrcOneDriveSiteStatus.ps1 to confirm all sites show Unlock"
Write-Host "    3. Retry BitTitan pre-stage migration"
Write-Host "=============================================================="
