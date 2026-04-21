#Requires -Version 7.0

<#
.SYNOPSIS
    MAKES CHANGES - Raises MaxSendSize and MaxReceiveSize to 150 MB on
    in-scope [Source Tenant] mailboxes.

.DESCRIPTION
    MAKES CHANGES to the [Source Tenant] tenant. Run with care.

    Reads the in-scope user list and raises MaxSendSize and MaxReceiveSize to
    150 MB on each [Source Tenant] mailbox that is in scope for migration. Only the users
    listed in the input CSV are updated -- the full [Source Tenant] tenant is NOT touched.

    Background: BitTitan MigrationWiz uses EWS (not SMTP) to read mailbox
    content. EWS is subject to per-mailbox MaxSendSize and MaxReceiveSize
    limits. Mailboxes set to Unlimited inherit the tenant default (~35 MB),
    which causes ErrorMessageSizeExceeded on any item over that threshold.
    Raising to 150 MB (Exchange Online maximum) resolves this for the
    vast majority of items.

    Output files written to .\output\<timestamp>\:
      [source-tenant]-mailbox-size-limits-set-<timestamp>.csv

.NOTES
    Prerequisites:
      - PowerShell 7+ (run as: pwsh)
      - ExchangeOnlineManagement module
        (Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force)
      - Global Admin or Exchange Admin role in [Source Tenant] tenant

    Input file:
      .\input\[client]-users-inscope2.csv
      Must contain DisplayName and UserPrincipalName columns (first two).

    Run as (PowerShell 7):
      pwsh -ExecutionPolicy Bypass -File .\src\Set-SrcMailboxSizeLimits.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working
    directory.

    After running, wait ~2 minutes for Exchange Online to propagate the new
    limits before retrying failed BitTitan migration items.
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
$inputCsv = '.\input\[client]-users-inscope2.csv'

# ---------------------------------------------------------------------------
# Ensure ExchangeOnlineManagement module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module ExchangeOnlineManagement -ListAvailable)) {
    Write-Host "Installing ExchangeOnlineManagement module..."
    Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force -AllowClobber
}
Import-Module ExchangeOnlineManagement -ErrorAction Stop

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
# Supply custom headers to handle duplicate 'assignedLicenses' columns.
# Only DisplayName and UserPrincipalName are used.
$csvHeaders = 'DisplayName','UserPrincipalName','UserType','OnPremSyncEnabled','SignInActivity','AccountEnabled','License1','License2','License3','License4'
$users = Import-Csv $inputCsv -Header $csvHeaders | Select-Object -Skip 1
Write-Host "Loaded $($users.Count) users from $inputCsv`n"

# ---------------------------------------------------------------------------
# Connect to [Source Tenant] Exchange Online - interactive device code flow
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Source Tenant] Exchange Online..."
Write-Host "Sign in with your [Source Tenant] Global Admin or Exchange Admin account.`n"
Connect-ExchangeOnline -Device -ShowBanner:$false

# ---------------------------------------------------------------------------
# Apply 150 MB limits to each in-scope mailbox
# ---------------------------------------------------------------------------
$results        = [System.Collections.Generic.List[PSCustomObject]]::new()
$countApplied   = 0
$countAlready   = 0
$countError     = 0
$total          = $users.Count
$i              = 0

$limit150MB = 150 * 1024 * 1024

foreach ($user in $users) {
    $i++
    $upn  = $user.UserPrincipalName
    $name = $user.DisplayName

    $sendBefore = ''
    $recvBefore = ''
    $action     = ''
    $errorMsg   = ''

    Write-Host "[$i/$total] $name ($upn)" -NoNewline

    try {
        $mbx = Get-Mailbox -Identity $upn -ErrorAction Stop

        $sendBefore = $mbx.MaxSendSize.ToString()
        $recvBefore = $mbx.MaxReceiveSize.ToString()

        # .Value is null when set to Unlimited - treat as 0 (needs update)
        $sendBytes = if ($mbx.MaxSendSize.Value  -ne $null) { $mbx.MaxSendSize.Value.ToBytes()  } else { 0 }
        $recvBytes = if ($mbx.MaxReceiveSize.Value -ne $null) { $mbx.MaxReceiveSize.Value.ToBytes() } else { 0 }

        if (($sendBytes -ge $limit150MB) -and ($recvBytes -ge $limit150MB)) {
            Write-Host " - Already at 150 MB" -ForegroundColor Cyan
            $action = 'AlreadyAt150MB'
            $countAlready++
        }
        else {
            Set-Mailbox -Identity $upn -MaxSendSize 150MB -MaxReceiveSize 150MB -ErrorAction Stop
            Write-Host " - Applied  (was: Send=$sendBefore Recv=$recvBefore)" -ForegroundColor Green
            $action = 'Applied'
            $countApplied++
        }
    }
    catch {
        Write-Host " - ERROR" -ForegroundColor Red
        Write-Warning "  $($_.Exception.Message)"
        $action   = 'Error'
        $errorMsg = $_.Exception.Message
        $countError++
    }

    $results.Add([PSCustomObject]@{
        DisplayName          = $name
        UserPrincipalName    = $upn
        MaxSendSizeBefore    = $sendBefore
        MaxReceiveSizeBefore = $recvBefore
        Action               = $action
        Error                = $errorMsg
    })
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\[source-tenant]-mailbox-size-limits-set-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue } catch { }

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Set-SrcMailboxSizeLimits complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Mailboxes processed : $total"
Write-Host "    Applied           : $countApplied" -ForegroundColor Green
Write-Host "    Already at 150 MB : $countAlready" -ForegroundColor Cyan
if ($countError -gt 0) {
    Write-Host "    Errors            : $countError" -ForegroundColor Red
    Write-Host ""
    Write-Host "  WARNING: $countError mailbox(es) failed to update." -ForegroundColor Red
    Write-Host "  Check the Error column in the results CSV." -ForegroundColor Red
} else {
    Write-Host "    Errors            : $countError"
    Write-Host ""
    Write-Host "  All in-scope [Source Tenant] mailboxes updated to 150 MB limits." -ForegroundColor Green
    Write-Host "  Wait ~2 minutes then retry failed items in BitTitan." -ForegroundColor Green
}
Write-Host "  Output folder       : $outputDir"
Write-Host "  Results CSV         : $resultCsv"
Write-Host "=============================================================="
