#Requires -Version 7.0

<#
.SYNOPSIS
    Requests OneDrive for Business provisioning for all [Client] users via Microsoft Graph.

.DESCRIPTION
    MAKES CHANGES to the [Client] tenant. Run with care.

    Alternative to Request-DstOneDriveProvisioning.ps1 (SPO module / PS5.1).
    Uses Microsoft Graph GET /users/{id}/drive which triggers OneDrive provisioning
    through a different API path - useful when Request-SPOPersonalSite is silently
    ignored on a brand-new tenant where the SharePoint User Profile Service has not
    yet fully initialised.

    Reads the [Client] user list from the standard input CSV and calls
    Get-MgUserDrive for each user. If the OneDrive site does not exist, Graph
    triggers provisioning and returns the drive object once ready. If the profile
    has not yet synced in SPO, the call will fail with a meaningful error that is
    captured in the output CSV.

    The operation is safe to re-run multiple times.

    Output files written to .\output\<timestamp>\:
      - onedrive-provisioning-graph-<timestamp>.csv  - one row per user with status

.NOTES
    Prerequisites:
      - PowerShell 7 (run as: pwsh)
      - Microsoft.Graph module
        (Install-Module Microsoft.Graph -Scope CurrentUser -Force)
      - Global Administrator credentials for the [Client] tenant

    Input file:
      .\input\dst-users-import_v02.csv
      Must contain UserPrincipalName and DisplayName columns.

    Run as (PowerShell 7):
      pwsh -ExecutionPolicy Bypass -File .\src\Request-DstOneDriveProvisioning_v02.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.

    If this script also fails with LoginName/profile sync errors, the SharePoint
    User Profile Service on the new tenant needs more time to initialise (can take
    4-8 hours on a brand-new tenant). Wait and re-run either provisioning script.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# !! CONFIGURE THESE before running !!
# ---------------------------------------------------------------------------
$tenantId  = '[destination-tenant-id]'
$inputCsv  = '.\input\dst-users-import0331.csv'

# ---------------------------------------------------------------------------
# Ensure Microsoft.Graph module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module Microsoft.Graph.Authentication -ListAvailable)) {
    Write-Host "Installing Microsoft.Graph module..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force
}
Import-Module Microsoft.Graph.Authentication -WarningAction SilentlyContinue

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
# Connect to Microsoft Graph ([Client] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Microsoft Graph ([Client] tenant) - a browser window will open for sign-in..."
# Note: UseDeviceAuthentication omitted -- SDK bug causes token renewal to fail on subsequent
# Invoke-MgGraphRequest calls. Browser auth is reliable. TenantId scopes to [Client].
Connect-MgGraph -TenantId $tenantId -Scopes "Files.ReadWrite.All","Sites.ReadWrite.All","User.Read.All" -NoWelcome

# ---------------------------------------------------------------------------
# Trigger OneDrive provisioning for each user via Graph
# ---------------------------------------------------------------------------
$results     = [System.Collections.Generic.List[PSCustomObject]]::new()
$countOk     = 0
$countFailed = 0
$total       = $users.Count
$i           = 0

foreach ($user in $users) {
    $i++
    $upn         = $user.UserPrincipalName
    $displayName = $user.DisplayName

    Write-Host "[$i/$total] $displayName ($upn) ..." -NoNewline

    try {
        $driveResp = Invoke-MgGraphRequest -Method GET `
            -Uri "https://graph.microsoft.com/v1.0/users/$([Uri]::EscapeDataString($upn))/drive" `
            -OutputType PSObject
        Write-Host " Provisioned - $($driveResp.webUrl)" -ForegroundColor Green
        $countOk++
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            Status            = 'Provisioned'
            DriveId           = $driveResp.id
            WebUrl            = $driveResp.webUrl
            ErrorMessage      = ''
        })
    }
    catch {
        Write-Host " FAILED" -ForegroundColor Red
        Write-Warning "  $($_.Exception.Message)"
        $countFailed++
        $results.Add([PSCustomObject]@{
            UserPrincipalName = $upn
            DisplayName       = $displayName
            Status            = 'Failed'
            DriveId           = ''
            WebUrl            = ''
            ErrorMessage      = $_.Exception.Message
        })
    }
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\onedrive-provisioning-graph-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
try { Disconnect-MgGraph } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Print failed list
# ---------------------------------------------------------------------------
$failed = $results | Where-Object { $_.Status -ne 'Provisioned' }
if ($failed) {
    Write-Host "`n  Users that failed provisioning:"
    foreach ($u in $failed) {
        Write-Host "    $($u.UserPrincipalName)" -ForegroundColor Yellow
        Write-Host "    $($u.ErrorMessage)" -ForegroundColor DarkYellow
    }
}

Write-Host @"

==============================================================
  Request-DstOneDriveProvisioning_v02 complete - $timestamp
==============================================================
  Method              : Microsoft Graph (Get-MgUserDrive)
  Input file          : $inputCsv
  Users processed     : $total
    Provisioned       : $countOk
    Failed            : $countFailed
  Output folder       : $outputDir
  Results CSV         : $resultCsv

  If all users show Provisioned, run Get-DstOneDriveProvisioningStatus.ps1
  to confirm via SPO and produce the evidence CSV for BitTitan pre-stage.

  If users are still failing with LoginName/profile sync errors, wait
  4-8 hours and re-run this script or Request-DstOneDriveProvisioning.ps1.
==============================================================
"@
