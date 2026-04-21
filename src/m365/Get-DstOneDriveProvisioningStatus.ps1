#Requires -Version 5.1

<#
.SYNOPSIS
    Verifies OneDrive for Business provisioning status for all [Client] users in scope.

.DESCRIPTION
    READ-ONLY. Makes no changes to the [Client] tenant.

    Reads the [Client] user list from the standard input CSV and checks whether a
    OneDrive for Business site is active for each user. Exports a status CSV that
    serves as evidence of provisioning readiness before starting the BitTitan migration.

    For each user, the script derives the expected OneDrive URL from their UPN
    (replacing @ and . with _ and lowercasing) then queries SPO for that site.

    Output files written to .\output\<timestamp>\:
      - onedrive-provisioning-status-<timestamp>.csv  -one row per user with status

.NOTES
    Prerequisites:
      - Windows PowerShell 5.1 (run as: powershell.exe, NOT pwsh)
      - Microsoft.Online.SharePoint.PowerShell module
        (Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser -Force)
      - SharePoint Administrator or Global Administrator credentials for the [Client] tenant

    Input file:
      .\src\input\dst-users-import_v02.csv
      Must contain UserPrincipalName and DisplayName columns.

    Run as (Windows PowerShell 5.1):
      powershell.exe -ExecutionPolicy Bypass -File .\src\Get-DstOneDriveProvisioningStatus.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.

    Run this script after Request-DstOneDriveProvisioning.ps1, and again periodically
    until all users show Provisioned status. All users must be Provisioned before
    starting the BitTitan OneDrive pre-stage migration.

    HARD GATE: Do not authorise any device reset until the corresponding user's
    OneDrive migration is 100% confirmed complete in BitTitan.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THESE before running !!
# ---------------------------------------------------------------------------
$adminUrl      = 'https://[destination-tenant]-admin.sharepoint.com'
$mySharePoint  = 'https://[destination-tenant]-my.sharepoint.com/personal/'
$inputCsv      = '.\input\dst-users-import_v02.csv'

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
# Check provisioning status for each user
# ---------------------------------------------------------------------------
$results           = [System.Collections.Generic.List[PSCustomObject]]::new()
$countProvisioned  = 0
$countNotProvision = 0
$countError        = 0
$total             = $users.Count
$i                 = 0

foreach ($user in $users) {
    $i++
    $upn         = $user.UserPrincipalName
    $displayName = $user.DisplayName

    # Derive expected OneDrive URL: replace @ and . with _, lowercase
    # e.g. user@[destination-tenant].onmicrosoft.com
    #   -> user_[destination-tenant]_onmicrosoft_com
    $urlSlug  = ($upn -replace '[@.]', '_').ToLower()
    $odUrl    = "$mySharePoint$urlSlug"

    Write-Host "[$i/$total] $displayName" -NoNewline

    try {
        $site = Get-SPOSite -Identity $odUrl -ErrorAction SilentlyContinue

        if ($null -eq $site) {
            Write-Host " -Not Provisioned" -ForegroundColor Yellow
            $countNotProvision++
            $results.Add([PSCustomObject]@{
                UserPrincipalName = $upn
                DisplayName       = $displayName
                OneDriveUrl       = $odUrl
                Status            = 'NotProvisioned'
                StorageQuotaMB    = ''
                ErrorMessage      = ''
            })
        }
        else {
            Write-Host " -Provisioned ($($site.Status))" -ForegroundColor Green
            $countProvisioned++
            $results.Add([PSCustomObject]@{
                UserPrincipalName = $upn
                DisplayName       = $displayName
                OneDriveUrl       = $site.Url
                Status            = 'Provisioned'
                StorageQuotaMB    = $site.StorageQuota
                ErrorMessage      = ''
            })
        }
    }
    catch {
        Write-Host " -ERROR" -ForegroundColor Red
        Write-Warning "  $($_.Exception.Message)"
        $countError++
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            OneDriveUrl       = $odUrl
            Status            = 'Error'
            StorageQuotaMB    = ''
            ErrorMessage      = $_.Exception.Message
        })
    }
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\onedrive-provisioning-status-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-SPOService } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Print not-yet-provisioned list
# ---------------------------------------------------------------------------
$notProvisioned = $results | Where-Object { $_.Status -ne 'Provisioned' }
if ($notProvisioned) {
    Write-Host "`n  Users not yet provisioned / errored:"
    foreach ($u in $notProvisioned) {
        Write-Host "    $($u.Status.PadRight(16)) $($u.UserPrincipalName)" -ForegroundColor Yellow
    }
}

Write-Host @"

==============================================================
  Get-DstOneDriveProvisioningStatus complete -$timestamp
==============================================================
  Input file          : $inputCsv
  Users checked       : $total
    Provisioned       : $countProvisioned
    Not provisioned   : $countNotProvision
    Errors            : $countError
  Output folder       : $outputDir
  Status CSV          : $resultCsv

  GATE: All $total users must show Provisioned before starting
        the BitTitan OneDrive pre-stage migration project.
        If users are still NotProvisioned, wait and re-run this script.
==============================================================
"@
