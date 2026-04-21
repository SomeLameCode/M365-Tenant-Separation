#Requires -Version 7.0
#Requires -Modules ExchangeOnlineManagement

<#
.SYNOPSIS
    Exports mailbox sizes for all user and shared mailboxes in the [Source Tenant] Exchange Online tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Queries Get-MailboxStatistics for every user and shared mailbox and exports:
      - mailbox-sizes.csv  (DisplayName, PrimarySmtpAddress, MailboxType, TotalItemSizeMB, ItemCount)

    Use this output for BitTitan MigrationWiz pre-stage sizing and migration estimation.

.NOTES
    Prerequisites:
      - PowerShell 7+
      - ExchangeOnlineManagement module v3+  (Install-Module ExchangeOnlineManagement)
      - Global Admin or Exchange Admin credentials for the [Source Tenant] source tenant

    Run as:
      .\Get-SrcMailboxSize.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Ensure ExchangeOnlineManagement module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module ExchangeOnlineManagement -ListAvailable)) {
    Write-Host "Installing ExchangeOnlineManagement module..."
    Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force
}
Import-Module ExchangeOnlineManagement

# ---------------------------------------------------------------------------
# Output folder
# ---------------------------------------------------------------------------
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Connect to Exchange Online (source [Source Tenant] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Exchange Online — open https://microsoft.com/devicelogin and enter the code shown below..."
Connect-ExchangeOnline -UserPrincipalName 'admin2-adm@[SOURCE-TENANT-DOMAIN]' -Device -ShowBanner:$false

# ---------------------------------------------------------------------------
# Collect sizes for user + shared mailboxes
# ---------------------------------------------------------------------------
Write-Host "Querying mailbox sizes (this may take several minutes for large tenants)..."

$rows = [System.Collections.Generic.List[PSCustomObject]]::new()

foreach ($type in @('UserMailbox', 'SharedMailbox')) {
    Get-Mailbox -RecipientTypeDetails $type -ResultSize Unlimited | ForEach-Object {
        $mbx   = $_
        $stats = Get-MailboxStatistics -Identity $mbx.Identity -ErrorAction SilentlyContinue
        $sizeMB = 0
        $itemCount = 0
        if ($stats -and $stats.TotalItemSize) {
            # TotalItemSize is deserialized — parse bytes from string e.g. "1.5 GB (1,610,612,736 bytes)"
            if ($stats.TotalItemSize.ToString() -match '\(([0-9,]+) bytes\)') {
                $sizeMB = [math]::Round(([long]($matches[1] -replace ',', '')) / 1MB, 2)
            }
            $itemCount = $stats.ItemCount
        }
        $rows.Add([PSCustomObject]@{
            DisplayName        = $mbx.DisplayName
            PrimarySmtpAddress = $mbx.PrimarySmtpAddress
            MailboxType        = $type
            TotalItemSizeMB    = $sizeMB
            ItemCount          = $itemCount
        })
    }
}

$rows | Sort-Object TotalItemSizeMB -Descending |
    Export-Csv -Path "$outputDir\mailbox-sizes.csv" -NoTypeInformation -Encoding UTF8

Write-Host "  -> $($rows.Count) mailboxes written to mailbox-sizes.csv"

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false } catch { <# WAM token cache cleanup bug — safe to ignore #> }

$totalGB = [math]::Round(($rows | Measure-Object TotalItemSizeMB -Sum).Sum / 1024, 2)

Write-Host @"

==============================================================
  Export complete — $timestamp
==============================================================
  Mailboxes exported : $($rows.Count)
  Total data size    : $totalGB GB

  Output folder: $outputDir
==============================================================
"@
