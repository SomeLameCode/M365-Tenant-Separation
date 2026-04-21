#Requires -Version 7.0
#Requires -Modules ExchangeOnlineManagement

<#
.SYNOPSIS
    Exports a complete mailbox inventory from the source [Source Tenant] Exchange Online tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Exports four CSV files to .\output\<timestamp>\ covering:
      - User mailboxes (name, email, aliases)              → mailboxes.csv
      - Shared mailboxes (name, email, members)           → shared-mailboxes.csv
      - Distribution groups (name, email, members)        → distribution-groups.csv
      - Mailbox permissions (Full Access, Send As, SOB)   → mailbox-permissions.csv

    These satisfy Phase 0 items P01–P06 of the [Client] migration runbook and
    provide the source data for BitTitan MigrationWiz user mapping.

.NOTES
    Prerequisites:
      - PowerShell 7+
      - ExchangeOnlineManagement module v3+  (Install-Module ExchangeOnlineManagement)
      - Global Admin or Exchange Admin credentials for the [Source Tenant] source tenant

    Run as:
      .\Get-SrcMailboxInventory.ps1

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
$timestamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir  = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n"

# ---------------------------------------------------------------------------
# Connect to Exchange Online (source [Source Tenant] tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Exchange Online — open https://microsoft.com/devicelogin and enter the code shown below..."
Connect-ExchangeOnline -Device -ShowBanner:$false

# ---------------------------------------------------------------------------
# 1. User mailboxes
# ---------------------------------------------------------------------------
Write-Host "Exporting user mailboxes..."

$userMailboxes = Get-Mailbox -RecipientTypeDetails UserMailbox -ResultSize Unlimited |
    Select-Object DisplayName, Alias, PrimarySmtpAddress,
                  @{ N='EmailAddresses'; E={ ($_.EmailAddresses | Where-Object { $_ -like 'smtp:*' }) -join ';' } },
                  HiddenFromAddressListsEnabled

$userMailboxes | Export-Csv -Path "$outputDir\mailboxes.csv" -NoTypeInformation -Encoding UTF8
Write-Host "  -> $($userMailboxes.Count) user mailboxes written to mailboxes.csv"

# ---------------------------------------------------------------------------
# 2. Shared mailboxes
# ---------------------------------------------------------------------------
Write-Host "Exporting shared mailboxes..."

$sharedMailboxes = Get-Mailbox -RecipientTypeDetails SharedMailbox -ResultSize Unlimited |
    Select-Object DisplayName, Alias, PrimarySmtpAddress,
                  @{ N='EmailAddresses'; E={ ($_.EmailAddresses | Where-Object { $_ -like 'smtp:*' }) -join ';' } }

$sharedMailboxes | Export-Csv -Path "$outputDir\shared-mailboxes.csv" -NoTypeInformation -Encoding UTF8
Write-Host "  -> $($sharedMailboxes.Count) shared mailboxes written to shared-mailboxes.csv"

# ---------------------------------------------------------------------------
# 3. Distribution groups (with member expansion)
# ---------------------------------------------------------------------------
Write-Host "Exporting distribution groups..."

$dgRows = [System.Collections.Generic.List[PSCustomObject]]::new()

Get-DistributionGroup -ResultSize Unlimited | ForEach-Object {
    $dg      = $_
    $members = (Get-DistributionGroupMember -Identity $dg.Identity -ResultSize Unlimited |
                    Select-Object -ExpandProperty PrimarySmtpAddress -ErrorAction SilentlyContinue) -join ';'
    $dgRows.Add([PSCustomObject]@{
        DisplayName        = $dg.DisplayName
        Alias              = $dg.Alias
        PrimarySmtpAddress = $dg.PrimarySmtpAddress
        MemberCount        = @($members -split ';' | Where-Object { $_ }).Count
        Members            = $members
    })
}

$dgRows | Export-Csv -Path "$outputDir\distribution-groups.csv" -NoTypeInformation -Encoding UTF8
Write-Host "  -> $($dgRows.Count) distribution groups written to distribution-groups.csv"

# ---------------------------------------------------------------------------
# 4. Mailbox permissions
# ---------------------------------------------------------------------------
Write-Host "Exporting mailbox permissions (Full Access, Send As, Send on Behalf)..."

$permRows = [System.Collections.Generic.List[PSCustomObject]]::new()

Get-Mailbox -ResultSize Unlimited | ForEach-Object {
    $mbx = $_

    # Full Access
    Get-MailboxPermission -Identity $mbx.PrimarySmtpAddress |
        Where-Object { $_.AccessRights -contains 'FullAccess' -and -not $_.IsInherited -and $_.User -notlike 'NT AUTHORITY\*' } |
        ForEach-Object {
            $permRows.Add([PSCustomObject]@{
                Mailbox    = $mbx.PrimarySmtpAddress
                Trustee    = $_.User
                Permission = 'FullAccess'
            })
        }

    # Send As
    Get-RecipientPermission -Identity $mbx.PrimarySmtpAddress |
        Where-Object { $_.AccessRights -contains 'SendAs' -and $_.Trustee -notlike 'NT AUTHORITY\*' } |
        ForEach-Object {
            $permRows.Add([PSCustomObject]@{
                Mailbox    = $mbx.PrimarySmtpAddress
                Trustee    = $_.Trustee
                Permission = 'SendAs'
            })
        }

    # Send on Behalf
    $mbx.GrantSendOnBehalfTo | ForEach-Object {
        if ($_) {
            $permRows.Add([PSCustomObject]@{
                Mailbox    = $mbx.PrimarySmtpAddress
                Trustee    = $_
                Permission = 'SendOnBehalf'
            })
        }
    }
}

$permRows | Export-Csv -Path "$outputDir\mailbox-permissions.csv" -NoTypeInformation -Encoding UTF8
Write-Host "  -> $($permRows.Count) permission entries written to mailbox-permissions.csv"

# ---------------------------------------------------------------------------
# Disconnect and summarise
# ---------------------------------------------------------------------------
Disconnect-ExchangeOnline -Confirm:$false

Write-Host @"

==============================================================
  Export complete — $timestamp
==============================================================
  User mailboxes    : $($userMailboxes.Count)   -> mailboxes.csv
  Shared mailboxes  : $($sharedMailboxes.Count)   -> shared-mailboxes.csv
  Distribution groups: $($dgRows.Count)   -> distribution-groups.csv
  Permission entries : $($permRows.Count)  -> mailbox-permissions.csv

  Output folder: $outputDir

  Next step (manual): add a 'MobileNumber' column to mailboxes.csv
  for each user (required for MFA SMS registration at cutover).
==============================================================
"@
