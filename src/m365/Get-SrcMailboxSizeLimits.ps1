#Requires -Version 7.0

<#
.SYNOPSIS
    READ-ONLY - Reports MaxSendSize and MaxReceiveSize for in-scope [Source Tenant] mailboxes.

.DESCRIPTION
    READ-ONLY. No changes are made to the [Source Tenant] tenant.

    Reads the in-scope user list and checks MaxSendSize and MaxReceiveSize for
    each [Source Tenant] mailbox that is in scope for migration. Flags any mailbox
    whose limits are below 150 MB.

    Only the users in the input CSV are checked -- the full [Source Tenant] tenant is NOT
    enumerated. This avoids touching accounts outside the migration scope.

    Use this before deciding whether to apply a size-limit fix to the source
    tenant. If all in-scope mailboxes already show 150 MB, no source-side
    changes are needed.

    Background: BitTitan MigrationWiz uses EWS (not SMTP) to read mailbox
    content. EWS is subject to per-mailbox MaxSendSize and MaxReceiveSize limits.
    Items over those limits fail with ErrorMessageSizeExceeded regardless of
    SMTP transport settings. The fix is to raise the limits to 150 MB (Exchange
    Online maximum) on the affected mailboxes.

    Output files written to .\output\<timestamp>\:
      [source-tenant]-mailbox-size-limits-<timestamp>.csv

.NOTES
    Prerequisites:
      - PowerShell 7+ (run as: pwsh)
      - ExchangeOnlineManagement module
        (Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force)
      - Global Admin or Exchange Admin role in [Source Tenant] tenant

    Input file:
      .\input\[client]-users-inscope2.csv
      Must contain a userPrincipalName column (e.g. user@[client-domain]).

    Run as (PowerShell 7):
      pwsh -ExecutionPolicy Bypass -File .\src\Get-SrcMailboxSizeLimits.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working
    directory.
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
# The CSV has duplicate 'assignedLicenses' column headers which Import-Csv rejects.
# Supply custom header names for all columns and skip the original header row.
# Only DisplayName and UserPrincipalName are used; remaining columns are discarded.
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
# Process each in-scope user
# ---------------------------------------------------------------------------
$results          = [System.Collections.Generic.List[PSCustomObject]]::new()
$countAt150       = 0
$countNeedsUpdate = 0
$countError       = 0
$total            = $users.Count
$i                = 0

# 150 MB expressed in bytes for comparison
$limit150MB = 150 * 1024 * 1024

foreach ($user in $users) {
    $i++
    $upn = $user.UserPrincipalName

    $name    = ''
    $type    = ''
    $plan    = ''
    $sendStr = ''
    $recvStr = ''
    $needsUpdate = $false
    $errorMsg = ''

    Write-Host "[$i/$total] $upn" -NoNewline

    try {
        $mbx = Get-Mailbox -Identity $upn -ErrorAction Stop

        $name    = $mbx.DisplayName
        $type    = $mbx.RecipientTypeDetails
        $plan    = $mbx.MailboxPlan
        $sendStr = $mbx.MaxSendSize.ToString()
        $recvStr = $mbx.MaxReceiveSize.ToString()

        # .Value is null when the property is set to Unlimited (inherits tenant default).
        # Treat Unlimited as 0 so it is flagged as NeedsUpdate.
        $sendBytes = if ($mbx.MaxSendSize.Value  -ne $null) { $mbx.MaxSendSize.Value.ToBytes()  } else { 0 }
        $recvBytes = if ($mbx.MaxReceiveSize.Value -ne $null) { $mbx.MaxReceiveSize.Value.ToBytes() } else { 0 }

        $needsUpdate = ($sendBytes -lt $limit150MB) -or ($recvBytes -lt $limit150MB)

        if ($needsUpdate) {
            Write-Host " [$name] - NEEDS UPDATE  Send: $sendStr  Recv: $recvStr" -ForegroundColor Yellow
            $countNeedsUpdate++
        }
        else {
            Write-Host " [$name] - OK             Send: $sendStr  Recv: $recvStr" -ForegroundColor Cyan
            $countAt150++
        }
    }
    catch {
        Write-Host " - ERROR" -ForegroundColor Red
        Write-Warning "  $($_.Exception.Message)"
        $errorMsg = $_.Exception.Message
        $countError++
    }

    $results.Add([PSCustomObject]@{
        UserPrincipalName    = $upn
        DisplayName          = $name
        RecipientTypeDetails = $type
        MailboxPlan          = $plan
        MaxSendSize          = $sendStr
        MaxReceiveSize       = $recvStr
        NeedsUpdate          = $needsUpdate
        Error                = $errorMsg
    })
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\[source-tenant]-mailbox-size-limits-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue } catch { }

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Get-SrcMailboxSizeLimits complete - $timestamp"
Write-Host "=============================================================="
Write-Host "  Users checked         : $total"
if ($countAt150 -gt 0) {
    Write-Host "    Already at 150 MB  : $countAt150" -ForegroundColor Cyan
} else {
    Write-Host "    Already at 150 MB  : $countAt150"
}
if ($countNeedsUpdate -gt 0) {
    Write-Host "    Needs update       : $countNeedsUpdate" -ForegroundColor Yellow
} else {
    Write-Host "    Needs update       : $countNeedsUpdate"
}
if ($countError -gt 0) {
    Write-Host "    Errors             : $countError" -ForegroundColor Red
} else {
    Write-Host "    Errors             : $countError"
}
Write-Host ""
if ($countNeedsUpdate -gt 0) {
    Write-Host "  ACTION REQUIRED: $countNeedsUpdate mailbox(es) have limits below 150 MB." -ForegroundColor Yellow
    Write-Host "  Review NeedsUpdate column in results CSV." -ForegroundColor Yellow
    Write-Host "  Follow the source-fix steps in the runbook (Part 13, Step 3)." -ForegroundColor Yellow
} elseif ($countError -eq 0) {
    Write-Host "  No action required on [Source Tenant] source -- all in-scope limits already at 150 MB." -ForegroundColor Green
}
Write-Host "  Output folder         : $outputDir"
Write-Host "  Results CSV           : $resultCsv"
Write-Host "=============================================================="
