#Requires -Version 7.0
#Requires -Modules ExchangeOnlineManagement

<#
.SYNOPSIS
    Creates shared mailboxes in the [Client] Exchange Online tenant from a CSV.

.DESCRIPTION
    MAKES CHANGES to the [Client] Exchange Online tenant. Run with care.

    Reads .\input\shared-mailboxes-import.csv and creates each shared mailbox via
    New-Mailbox -Shared, then applies HiddenFromGAL and enables EWS per mailbox.

    The script is IDEMPOTENT — if a mailbox with the given PrimarySmtpAddress
    already exists it is skipped automatically. Safe to re-run after partial failures.

    PILOT MODE (-PilotOnly switch)
    ------------------------------
    Processes only the first row of the CSV (Location1 North Branch). Use this to
    validate a single mailbox in the Exchange Admin Center before committing to
    a full import.

    FULL IMPORT (no switch)
    -----------------------
    Processes all 23 rows. Pilot mailbox is skipped automatically if it already exists.

    OUTPUT
    ------
    Writes .\output\<timestamp>\shared-mailbox-results.csv with columns:
      DisplayName, Alias, PrimarySmtpAddress, Status, ErrorMessage

    Status values: Created | Skipped | Failed

.PARAMETER PilotOnly
    When present, process only the first mailbox row. Omit to process all.

.EXAMPLE
    # Pilot run — create first mailbox only
    pwsh -File .\Import-DstSharedMailboxes.ps1 -PilotOnly

.EXAMPLE
    # Full import — all 23 mailboxes
    pwsh -File .\Import-DstSharedMailboxes.ps1

.NOTES
    Prerequisites:
      - PowerShell 7+
      - ExchangeOnlineManagement module v3+  (script will install if missing)
      - Exchange Administrator or Global Administrator role in [Client] tenant

    Authentication:
      A browser device-login flow is used. Sign in with a [Client] admin account
      when prompted (e.g. your admin account at @[destination-tenant].onmicrosoft.com).

    Input file:
      src/input/shared-mailboxes-import.csv

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.

    After creation:
      - Verify mailboxes in Exchange Admin Center -> Recipients -> Shared
      - Add to BitTitan project using: src/output/shared-mailboxes-inventory/bittitan-shared-mapping.csv
      - Secondary aliases (@[client-domain]) are added separately after domain release
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [switch] $PilotOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── Helpers ───────────────────────────────────────────────────────────────────

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# ── Step 1: Prerequisites ─────────────────────────────────────────────────────

Write-Step "Checking prerequisites"

if (-not (Get-Module ExchangeOnlineManagement -ListAvailable)) {
    Write-Info "Installing ExchangeOnlineManagement module..."
    Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force
}
Import-Module ExchangeOnlineManagement
Write-Info "ExchangeOnlineManagement: OK"

# ── Step 2: Load CSV ──────────────────────────────────────────────────────────

Write-Step "Loading input CSV"

$inputCsv = Join-Path $PSScriptRoot 'input\shared-mailboxes-import.csv'

if (-not (Test-Path $inputCsv)) {
    throw "Input CSV not found: $inputCsv`nRun New-DstSharedMailboxImportCsv.ps1 first."
}

$allMailboxes = Import-Csv -Path $inputCsv -Encoding UTF8

if ($PilotOnly) {
    Write-Host "`n    PILOT MODE: processing first mailbox only." -ForegroundColor Yellow
    $mailboxes = $allMailboxes | Select-Object -First 1
} else {
    $mailboxes = $allMailboxes
}

Write-Info "Mailboxes in CSV     : $($allMailboxes.Count)"
Write-Info "Mailboxes to process : $($mailboxes.Count)"

# ── Step 3: Output folder ─────────────────────────────────────────────────────

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
$resultCsv = Join-Path $outputDir 'shared-mailbox-results.csv'
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory     : $outputDir"

# ── Step 4: Connect to [Client] Exchange Online ─────────────────────────────

Write-Step "Connecting to [Client] Exchange Online"
Write-Info "Open https://microsoft.com/devicelogin and enter the code shown below."
Write-Info "Sign in with a [Client] Exchange Administrator or Global Administrator account."

Connect-ExchangeOnline -Device -ShowBanner:$false

Write-Info "Connected to Exchange Online."

# ── Step 5: Create shared mailboxes ───────────────────────────────────────────

Write-Step "Creating shared mailboxes"

$results       = [System.Collections.Generic.List[PSCustomObject]]::new()
$countCreated  = 0
$countSkipped  = 0
$countFailed   = 0

foreach ($row in $mailboxes) {
    $displayName = $row.DisplayName.Trim()
    $alias       = $row.Alias.Trim()
    $primarySmtp = $row.PrimarySmtpAddress.Trim()
    $hiddenFromGAL = [System.Convert]::ToBoolean($row.HiddenFromGAL.Trim())

    Write-Host "    $displayName <$primarySmtp>" -NoNewline

    # ------------------------------------------------------------------
    # Idempotency — skip if mailbox already exists
    # ------------------------------------------------------------------
    $existing = Get-Mailbox -Identity $primarySmtp -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Host " -> SKIPPED (already exists)" -ForegroundColor Yellow
        $results.Add([PSCustomObject]@{
            DisplayName        = $displayName
            Alias              = $alias
            PrimarySmtpAddress = $primarySmtp
            Status             = 'Skipped'
            ErrorMessage       = 'Mailbox already exists in Exchange Online'
        })
        $countSkipped++
        continue
    }

    try {
        # Create the shared mailbox
        New-Mailbox -Shared `
            -Name $displayName `
            -Alias $alias `
            -PrimarySmtpAddress $primarySmtp | Out-Null

        # Set HiddenFromGAL (New-Mailbox -Shared does not accept this parameter directly)
        Set-Mailbox -Identity $primarySmtp `
            -HiddenFromAddressListsEnabled $hiddenFromGAL

        # Ensure EWS is enabled per-mailbox (belt-and-suspenders;
        # org-level EwsEnabled was set to True in Part 1 of the pre-stage procedure)
        Set-CASMailbox -Identity $primarySmtp -EWSEnabled $true

        Write-Host " -> CREATED" -ForegroundColor Green
        $results.Add([PSCustomObject]@{
            DisplayName        = $displayName
            Alias              = $alias
            PrimarySmtpAddress = $primarySmtp
            Status             = 'Created'
            ErrorMessage       = ''
        })
        $countCreated++

    } catch {
        $errMsg = $_.Exception.Message
        Write-Host " -> FAILED" -ForegroundColor Red
        Write-Warn "Error: $errMsg"
        $results.Add([PSCustomObject]@{
            DisplayName        = $displayName
            Alias              = $alias
            PrimarySmtpAddress = $primarySmtp
            Status             = 'Failed'
            ErrorMessage       = $errMsg
        })
        $countFailed++
    }
}

# ── Step 6: Export results ────────────────────────────────────────────────────

Write-Step "Saving results"

$results | Export-Csv -Path $resultCsv -NoTypeInformation -Encoding UTF8
Write-Info "Results CSV: $resultCsv"

# ── Disconnect ────────────────────────────────────────────────────────────────

try { Disconnect-ExchangeOnline -Confirm:$false } catch { <# ignore cleanup errors #> }

# ── Summary ───────────────────────────────────────────────────────────────────

$modeLabel = if ($PilotOnly) { 'PILOT (first mailbox only)' } else { "FULL ($($allMailboxes.Count) mailboxes)" }

Write-Host @"

==============================================================
  Import-DstSharedMailboxes complete — $timestamp
==============================================================
  Mode                : $modeLabel

  Mailboxes in CSV    : $($allMailboxes.Count)
  Mailboxes processed : $($mailboxes.Count)
    Created           : $countCreated
    Skipped (exist)   : $countSkipped
    Failed            : $countFailed

  Results CSV         : $resultCsv

  Next steps:
$(if ($PilotOnly) {
"    1. Open Exchange Admin Center -> Recipients -> Shared.
    2. Find 'Location1 North Branch' and verify:
         - PrimarySmtpAddress = Location1North@[destination-tenant].onmicrosoft.com
         - Type = Shared mailbox
         - EWS enabled (Mail flow settings or CAS mailbox properties)
    3. If the pilot mailbox looks correct, re-run WITHOUT -PilotOnly to import all.
       The pilot mailbox will be automatically skipped (already exists)."
} else {
"    1. Review shared-mailbox-results.csv for any Failed rows.
       For failed mailboxes: check ErrorMessage, fix the issue, and re-run.
       Already-created mailboxes are skipped safely — no duplicates.
    2. Verify in Exchange Admin Center -> Recipients -> Shared (23 entries expected).
    3. Spot-check Location4 Branch — PrimarySmtpAddress should be
       Location4-old@[destination-tenant].onmicrosoft.com with Alias = Location4.
    4. Add shared mailboxes to the BitTitan project using:
       src\output\shared-mailboxes-inventory\bittitan-shared-mapping.csv
       (Add -> Import from CSV in the existing mailbox migration project)
    5. Secondary email aliases (@[client-domain] addresses) are NOT yet set.
       These will be added as a separate step after the [client-domain] domain
       is released from [Source Tenant] and added to the [Client] tenant."
})
==============================================================
"@
