#Requires -Version 7.0

<#
.SYNOPSIS
    MAKES CHANGES - Raises MaxSendSize and MaxReceiveSize to 150 MB on all
    [Client] mailboxes and updates the MailboxPlan.

.DESCRIPTION
    MAKES CHANGES to the [Client] tenant. Run with care.

    Raises MaxSendSize and MaxReceiveSize to 150 MB (the Exchange Online
    maximum) on every existing mailbox (UserMailbox and SharedMailbox) in the
    [Client] tenant. Also updates all MailboxPlans so any future mailboxes
    created under those plans inherit the raised limits.

    Background: BitTitan MigrationWiz uses EWS (not SMTP) to write mailbox
    content. EWS is subject to per-mailbox MaxSendSize and MaxReceiveSize
    limits. New Exchange Online tenants default to ~35-36 MB. Items over those
    limits fail with ErrorMessageSizeExceeded. Raising to 150 MB resolves this
    for the vast majority of items. Items genuinely over 35 MB that still fail
    after this fix are hitting the EWS service-layer ceiling, which is a
    platform constraint and must be handled out-of-band.

    Note: Set-MailboxPlan is forward-looking only and does NOT update existing
    mailboxes. The Set-Mailbox loop in this script is the operative fix.

    Output files written to .\output\<timestamp>\:
      dst-mailbox-size-limits-<timestamp>.csv

.NOTES
    Prerequisites:
      - PowerShell 7+ (run as: pwsh)
      - ExchangeOnlineManagement module
        (Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force)
      - Global Admin or Exchange Admin role in [Client] tenant

    Run as (PowerShell 7):
      pwsh -ExecutionPolicy Bypass -File .\src\Set-DstMailboxSizeLimits.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working
    directory.

    After running this script, wait approximately 2 minutes for Exchange Online
    to propagate the new limits before retrying failed BitTitan migration items.
#>

$ErrorActionPreference = 'Stop'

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
# Connect to [Client] Exchange Online - interactive device code flow
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Client] Exchange Online..."
Write-Host "Sign in with your [Client] Global Admin or Exchange Admin account.`n"
Connect-ExchangeOnline -Device -ShowBanner:$false

# ---------------------------------------------------------------------------
# Step A: Update MailboxPlan (housekeeping - applies to future mailboxes only)
# ---------------------------------------------------------------------------
Write-Host "Step A: Updating MailboxPlan limits (applies to future mailboxes)..."
$plans = Get-MailboxPlan
foreach ($plan in $plans) {
    try {
        Set-MailboxPlan -Identity $plan.Identity -MaxSendSize 150MB -MaxReceiveSize 150MB -ErrorAction Stop
        Write-Host "  MailboxPlan updated: $($plan.DisplayName)" -ForegroundColor Cyan
    }
    catch {
        Write-Warning "  MailboxPlan update failed for $($plan.DisplayName): $($_.Exception.Message)"
    }
}
Write-Host ""

# ---------------------------------------------------------------------------
# Step B: Update all existing mailboxes
# ---------------------------------------------------------------------------
Write-Host "Step B: Retrieving all mailboxes (ResultSize Unlimited)..."
$mailboxes = Get-Mailbox -ResultSize Unlimited |
    Where-Object { $_.RecipientTypeDetails -in @('UserMailbox', 'SharedMailbox') }
Write-Host "Found $($mailboxes.Count) mailboxes. Applying 150 MB limits...`n"

$results        = [System.Collections.Generic.List[PSCustomObject]]::new()
$countApplied   = 0
$countAlready   = 0
$countError     = 0
$total          = $mailboxes.Count
$i              = 0

$limit150MB = 150 * 1024 * 1024

foreach ($mbx in $mailboxes) {
    $i++
    $upn  = $mbx.UserPrincipalName
    $name = $mbx.DisplayName
    $type = $mbx.RecipientTypeDetails

    $sendBefore = $mbx.MaxSendSize.ToString()
    $recvBefore = $mbx.MaxReceiveSize.ToString()
    # .Value is null when the property is set to Unlimited (inherits tenant default).
    # Treat Unlimited as 0 so it is always updated to an explicit 150 MB value.
    $sendBytes  = if ($mbx.MaxSendSize.Value  -ne $null) { $mbx.MaxSendSize.Value.ToBytes()  } else { 0 }
    $recvBytes  = if ($mbx.MaxReceiveSize.Value -ne $null) { $mbx.MaxReceiveSize.Value.ToBytes() } else { 0 }

    $action   = ''
    $errorMsg = ''

    Write-Host "[$i/$total] $name ($type)" -NoNewline

    if (($sendBytes -ge $limit150MB) -and ($recvBytes -ge $limit150MB)) {
        Write-Host " - Already at 150 MB" -ForegroundColor Cyan
        $action = 'AlreadyAt150MB'
        $countAlready++
    }
    else {
        try {
            Set-Mailbox -Identity $upn -MaxSendSize 150MB -MaxReceiveSize 150MB -ErrorAction Stop
            Write-Host " - Applied  (was: Send=$sendBefore Recv=$recvBefore)" -ForegroundColor Green
            $action = 'Applied'
            $countApplied++
        }
        catch {
            Write-Host " - ERROR" -ForegroundColor Red
            Write-Warning "  $($_.Exception.Message)"
            $action   = 'Error'
            $errorMsg = $_.Exception.Message
            $countError++
        }
    }

    $results.Add([PSCustomObject]@{
        DisplayName          = $name
        UserPrincipalName    = $upn
        RecipientTypeDetails = $type
        MaxSendSizeBefore    = $sendBefore
        MaxReceiveSizeBefore = $recvBefore
        Action               = $action
        Error                = $errorMsg
    })
}

# ---------------------------------------------------------------------------
# Export results
# ---------------------------------------------------------------------------
$resultCsv = "$outputDir\dst-mailbox-size-limits-$timestamp.csv"
$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue } catch { }

Write-Host ""
Write-Host "=============================================================="
Write-Host "  Set-DstMailboxSizeLimits complete - $timestamp"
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
    Write-Host "  All mailboxes successfully updated to 150 MB limits." -ForegroundColor Green
    Write-Host "  Wait ~2 minutes for Exchange propagation before retrying BitTitan." -ForegroundColor Green
}
Write-Host "  Output folder       : $outputDir"
Write-Host "  Results CSV         : $resultCsv"
Write-Host "=============================================================="
