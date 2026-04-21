#Requires -Version 5.1

<#
.SYNOPSIS
    Requests OneDrive for Business provisioning for all [Client] users in scope.

.DESCRIPTION
    MAKES CHANGES to the [Client] tenant. Run with care.

    Reads the [Client] user list from the standard input CSV and calls
    Request-SPOPersonalSite for each user. This triggers SharePoint Online to
    provision a OneDrive for Business site for each user if one does not already exist.

    The cmdlet is idempotent — calling it against already-provisioned users has no effect.
    It is safe to re-run this script multiple times.

    Output files written to .\output\<timestamp>\:
      - onedrive-provisioning-request-<timestamp>.csv  — one row per user with status

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
        (Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force)
      - SharePoint Administrator or Global Administrator credentials for the [Client] tenant

    Input file:
      .\src\input\dst-users-import_v02.csv
      Must contain a UserPrincipalName column with [Client] UPNs.

    Run as (Windows PowerShell 5.1):
      powershell.exe -ExecutionPolicy Bypass -File .\src\Request-DstOneDriveProvisioning.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.

    After running, wait up to 24 hours for all OneDrive sites to fully provision,
    then run Get-DstOneDriveProvisioningStatus.ps1 to verify.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THESE before running !!
# ---------------------------------------------------------------------------
$adminUrl = 'https://[destination-tenant]-admin.sharepoint.com'
#$inputCsv = '.\src\input\dst-users-import_v02.csv'
$inputCsv = '.\input\dst-users-import0331.csv'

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
$users = Import-Csv $inputCsv
Write-Host "Loaded $($users.Count) users from $inputCsv`n"

# ---------------------------------------------------------------------------
# Connect to SharePoint Online ([Client] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to SharePoint Online - a browser window will open for authentication..."
Connect-SPOService -Url $adminUrl

# ---------------------------------------------------------------------------
# Request OneDrive provisioning for each user
# ---------------------------------------------------------------------------
$results      = [System.Collections.Generic.List[PSCustomObject]]::new()
$countOk      = 0
$countFailed  = 0
$total        = $users.Count
$i            = 0

foreach ($user in $users) {
    $i++
    $upn         = $user.UserPrincipalName
    $displayName = $user.DisplayName

    Write-Host "[$i/$total] $displayName ($upn) ..." -NoNewline

    try {
        Request-SPOPersonalSite -UserEmails @($upn) -NoWait -ErrorAction Stop
        Write-Host " Requested" -ForegroundColor Green
        $countOk++
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            Status            = 'Requested'
            ErrorMessage      = ''
        })
    }
    catch {
        Write-Host " FAILED" -ForegroundColor Red
        Write-Warning "  Error: $($_.Exception.Message)"
        $countFailed++
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            Status            = 'Failed'
            ErrorMessage      = $_.Exception.Message
        })
    }
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\onedrive-provisioning-request-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

Write-Host @"

==============================================================
  Request-DstOneDriveProvisioning complete - $timestamp
==============================================================
  Input file        : $inputCsv
  Users processed   : $total
    Requested       : $countOk
    Failed          : $countFailed
  Output folder     : $outputDir
  Results CSV       : $resultCsv

  Next steps:
    1. Wait up to 24 hours for SharePoint Online to provision all sites
       (most sites appear within minutes on a small tenant)
    2. Run Get-DstOneDriveProvisioningStatus.ps1 to verify all sites are active
    3. Once all sites show Provisioned, proceed with BitTitan OneDrive project setup
==============================================================
"@
