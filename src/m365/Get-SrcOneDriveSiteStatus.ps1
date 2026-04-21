#Requires -Version 5.1

<#
.SYNOPSIS
    Reports the lock state and storage details of [Source Tenant] OneDrive personal sites for all
    [Client] Scaffolding in-scope users.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    For each user in the in-scope CSV, derives the expected [Source Tenant] OneDrive URL and calls
    Get-SPOSite to retrieve the site's LockState, StorageUsage, and LastContentModifiedDate.

    Use the output to identify any locked sites before initiating a BitTitan pre-stage pass.
    A site with LockState other than "Unlock" will cause BitTitan to fail with a 403 error.

    Output files written to .\output\<timestamp>\:
      - [source-tenant]-onedrive-site-status-<timestamp>.csv  -- one row per user

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
        (Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force)
      - SharePoint Administrator or Global Administrator credentials for the [Source Tenant] source tenant

    Input file:
      .\input\[client]-users-inscope.csv
      Must contain a userPrincipalName column with [Source Tenant] source UPNs (@[client-domain]).

    Run as (Windows PowerShell 5.1):
      powershell.exe -ExecutionPolicy Bypass -File .\src\Get-SrcOneDriveSiteStatus.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$adminUrl   = 'https://[source-tenant]-admin.sharepoint.com'
$myBaseUrl  = 'https://[source-tenant]-my.sharepoint.com/personal'
$inputCsv   = '.\input\[client]-users-inscope2.csv'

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
    Write-Error "Input CSV not found: $inputCsv`nVerify the path and re-run."
}
$users = Import-Csv $inputCsv -Header 'displayName','userPrincipalName','userType','onPremisesSyncEnabled','signInActivity','accountEnabled','license1','license2','license3','license4' |
    Select-Object -Skip 1  # drop original header row treated as data
Write-Host "Loaded $($users.Count) users from $inputCsv`n"

# ---------------------------------------------------------------------------
# Connect to SharePoint Online (source [Source Tenant] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to SharePoint Online ([Source Tenant]) - a browser window will open for authentication..."
Connect-SPOService -Url $adminUrl

# ---------------------------------------------------------------------------
# Query OneDrive site status for each user
# ---------------------------------------------------------------------------
$results     = [System.Collections.Generic.List[PSCustomObject]]::new()
$countOk     = 0
$countLocked = 0
$countMissing= 0
$total       = $users.Count
$i           = 0

foreach ($user in $users) {
    $i++
    $upn  = $user.userPrincipalName
    $name = $user.displayName

    # Derive personal site URL: lowercase UPN, replace @ and . with _
    $slug    = $upn.ToLower() -replace '[\.@]', '_'
    $siteUrl = "$myBaseUrl/$slug"

    Write-Host "[$i/$total] $name ($upn)" -NoNewline

    try {
        $site = Get-SPOSite -Identity $siteUrl -ErrorAction Stop

        $lockState = $site.LockState
        $color = if ($lockState -eq 'Unlock') { 'Green' } else { 'Red' }
        Write-Host "  LockState: $lockState" -ForegroundColor $color

        if ($lockState -eq 'Unlock') { $countOk++ } else { $countLocked++ }

        $results.Add([PSCustomObject]@{
            DisplayName             = $name
            UserPrincipalName       = $upn
            SiteUrl                 = $siteUrl
            LockState               = $lockState
            StorageUsageMB          = $site.StorageUsageCurrent
            LastContentModifiedDate = $site.LastContentModifiedDate
            Status                  = $site.Status
            Error                   = ''
        })
    }
    catch {
        Write-Host "  NOT FOUND / ERROR" -ForegroundColor Yellow
        Write-Warning "  $($_.Exception.Message)"
        $countMissing++
        $results.Add([PSCustomObject]@{
            DisplayName             = $name
            UserPrincipalName       = $upn
            SiteUrl                 = $siteUrl
            LockState               = 'Unknown'
            StorageUsageMB          = ''
            LastContentModifiedDate = ''
            Status                  = ''
            Error                   = $_.Exception.Message
        })
    }
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\[source-tenant]-onedrive-site-status-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

Write-Host @"

==============================================================
  Get-SrcOneDriveSiteStatus complete - $timestamp
==============================================================
  Input file        : $inputCsv
  Users checked     : $total
    Unlocked (OK)   : $countOk
    Locked          : $countLocked
    Not found/error : $countMissing
  Output folder     : $outputDir
  Results CSV       : $resultCsv

  Next steps:
    - If countLocked > 0: run Set-SrcOneDriveUnlock.ps1 with the results CSV above
    - Once all sites show LockState = Unlock: retry BitTitan pre-stage
==============================================================
"@
