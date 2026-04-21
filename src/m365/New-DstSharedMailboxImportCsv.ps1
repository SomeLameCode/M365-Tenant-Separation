#Requires -Version 7.0

<#
.SYNOPSIS
    Transforms the shared mailbox inventory export into an import-ready CSV for
    creating shared mailboxes in the [Client] Exchange Online tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to any tenant.

    Reads the shared mailbox inventory produced by Get-SrcSharedMailboxExport.ps1
    and outputs a clean 4-column CSV used by the downstream creation script
    (Import-DstSharedMailboxes.ps1).

    Columns in output CSV:
      DisplayName         — mailbox display name (New-Mailbox -Name)
      Alias               — Exchange alias      (New-Mailbox -Alias)
      PrimarySmtpAddress  — destination address  (New-Mailbox -PrimarySmtpAddress)
                            Uses @[destination-tenant].onmicrosoft.com — the
                            [client-domain] domain is not yet in [Client]
                            at creation time; aliases are added post-domain-release.
      HiddenFromGAL       — preserved from source (New-Mailbox -HiddenFromAddressListsEnabled)

    Excluded from output (intentionally):
      AllEmailAddresses   — secondary aliases added post-domain-release (separate step)
      SourcePrimarySmtp   — source tenant only; not used in destination creation
      IsInactive          — not a New-Mailbox parameter; all mailboxes created active
      MailboxSizeGB / ItemCount / LastLogonTime — informational only
      AutoReplyState / AutoReplyMessage — all auto-replies in source are Disabled
                            and contain stale holiday messages (Dec 2024 / Nov 2024);
                            do not apply at creation time

.NOTES
    Prerequisites:
      - PowerShell 7+
      - No module requirements — pure CSV transformation

    Run from the repo root:
      pwsh -File src\New-DstSharedMailboxImportCsv.ps1

    Input  : src\output\shared-mailboxes-inventory\shared-mailboxes-inventory.csv
    Output : src\input\shared-mailboxes-import.csv  (overwrites if exists)
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$inventoryCsv = Join-Path $PSScriptRoot 'output\shared-mailboxes-inventory\shared-mailboxes-inventory.csv'
$outputCsv    = Join-Path $PSScriptRoot 'input\shared-mailboxes-import.csv'

if (-not (Test-Path $inventoryCsv)) {
    Write-Host "ERROR: Inventory file not found: $inventoryCsv" -ForegroundColor Red
    Write-Host "Run Get-SrcSharedMailboxExport.ps1 first and copy/move the output to the expected path." -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------------------
# Load inventory
# ---------------------------------------------------------------------------
$inventory = Import-Csv -Path $inventoryCsv -Encoding UTF8
Write-Host "`nLoaded $($inventory.Count) rows from inventory CSV.`n" -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# Transform
# ---------------------------------------------------------------------------
$outputRows = [System.Collections.Generic.List[PSCustomObject]]::new()
$warnings   = [System.Collections.Generic.List[string]]::new()

foreach ($row in $inventory) {
    $displayName       = $row.DisplayName.Trim()
    $alias             = $row.Alias.Trim()
    $primarySmtp       = $row.DestinationEmail.Trim()   # @[destination-tenant].onmicrosoft.com
    $hiddenFromGAL     = $row.HiddenFromGAL.Trim()
    $sourcePrimarySmtp = $row.SourcePrimarySmtp.Trim()

    # Flag mailboxes whose source primary SMTP is not a @[client-domain] address —
    # indicates an unusual configuration in the source tenant worth reviewing.
    if ($sourcePrimarySmtp -notmatch '@[client]\.com\.au$') {
        $warnings.Add("  NOTICE: '$displayName' — SourcePrimarySmtp is '$sourcePrimarySmtp' (not @[client-domain]). Destination address is '$primarySmtp'. Verify this is correct before importing.")
        Write-Host "  NOTICE  : $displayName — unusual source SMTP: $sourcePrimarySmtp" -ForegroundColor Yellow
    } else {
        Write-Host "  OK      : $displayName -> $primarySmtp" -ForegroundColor Green
    }

    $outputRows.Add([PSCustomObject]@{
        DisplayName        = $displayName
        Alias              = $alias
        PrimarySmtpAddress = $primarySmtp
        HiddenFromGAL      = $hiddenFromGAL
    })
}

# ---------------------------------------------------------------------------
# Write output CSV
# ---------------------------------------------------------------------------
$outputRows | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8 -Force

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
Write-Host @"

==============================================================
  New-DstSharedMailboxImportCsv complete
==============================================================
  Input  : $inventoryCsv
  Output : $outputCsv

  Rows written : $($outputRows.Count)
$(if ($warnings.Count -gt 0) {
"
  Notices ($($warnings.Count)):
$($warnings -join "`n")
"
} else {
"  No data anomalies detected.
"
})
  Columns in output CSV:
    DisplayName        — mailbox display name
    Alias              — Exchange alias
    PrimarySmtpAddress — @[destination-tenant].onmicrosoft.com addresses
    HiddenFromGAL      — GAL visibility (False = visible)

  Next step:
    Review $outputCsv, then run:
      pwsh -File src\Import-DstSharedMailboxes.ps1
    to create these mailboxes in the [Client] Exchange Online tenant.

  NOTE: Secondary email aliases ([client-domain] addresses) are NOT
  included in this CSV. They will be added as a separate step after the
  [client-domain] domain is released from [Source Tenant] and added to [Client].
==============================================================
"@ -ForegroundColor Cyan
