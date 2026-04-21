#Requires -Version 7.0
#Requires -Modules ExchangeOnlineManagement

<#
.SYNOPSIS
    Exports a complete inventory of in-scope shared mailboxes from the [Source Tenant] source tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to the source tenant.

    Scoped to the 23 shared mailboxes listed in .\input\shared-mailbox.csv.

    Produces three CSV files in .\output\<timestamp>\ :

      shared-mailboxes-inventory.csv
          One row per mailbox — all properties required to create the mailbox in the
          [Client] destination tenant (DisplayName, Alias, PrimarySmtp, DestinationEmail,
          email addresses, GAL visibility, inactive status, size, last logon, auto-reply).

      shared-mailbox-permissions.csv
          One row per permission entry (FullAccess, SendAs, SendOnBehalf) — used to
          re-apply delegations in [Client] after cutover.
          Includes TrusteeDestinationEmail (domain-swapped) for easy re-application.

      bittitan-shared-mapping.csv
          SourceEmail,DestinationEmail — ready for direct import into the BitTitan
          MigrationWiz project (Add -> Import from CSV).

.NOTES
    Prerequisites:
      - PowerShell 7+
      - ExchangeOnlineManagement module v3+  (Install-Module ExchangeOnlineManagement)
      - Global Admin or Exchange Admin credentials for the [Source Tenant] source tenant

    Run from the repo root:
      pwsh -File src\Get-SrcSharedMailboxExport.ps1

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.

    Source domain  : [client-domain]  ([Source Tenant] tenant)
    Destination domain : [destination-tenant].onmicrosoft.com  ([Client] tenant)
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Ensure ExchangeOnlineManagement module is available
# ---------------------------------------------------------------------------
if (-not (Get-Module ExchangeOnlineManagement -ListAvailable)) {
    Write-Host "Installing ExchangeOnlineManagement module..." -ForegroundColor Yellow
    Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force
}
Import-Module ExchangeOnlineManagement

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$inputCsv  = Join-Path $PSScriptRoot 'input\shared-mailbox.csv'

if (-not (Test-Path $inputCsv)) {
    Write-Host "ERROR: Input file not found: $inputCsv" -ForegroundColor Red
    exit 1
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n" -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# Load input list
# ---------------------------------------------------------------------------
$inputList = Import-Csv -Path $inputCsv -Encoding UTF8
Write-Host "Input: $($inputList.Count) shared mailboxes loaded from shared-mailbox.csv`n" -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# Connect to Exchange Online ([Source Tenant] source tenant)
# ---------------------------------------------------------------------------
Write-Host "Connecting to Exchange Online — open https://microsoft.com/devicelogin and enter the code shown below..." -ForegroundColor Yellow
Connect-ExchangeOnline -Device -ShowBanner:$false

# ---------------------------------------------------------------------------
# Helper: strip HTML tags and truncate
# ---------------------------------------------------------------------------
function Remove-HtmlTags {
    param([string]$Text, [int]$MaxLength = 200)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $stripped = $Text -replace '<[^>]+>', '' -replace '&nbsp;', ' ' -replace '&amp;', '&' -replace '&lt;', '<' -replace '&gt;', '>'
    $stripped = $stripped.Trim() -replace '\s{2,}', ' '
    if ($stripped.Length -gt $MaxLength) { return $stripped.Substring(0, $MaxLength) + '...' }
    return $stripped
}

# ---------------------------------------------------------------------------
# Helper: derive destination email from source UPN
# Maps  alias@[destination-tenant].onmicrosoft.com
#    -> alias@[destination-tenant].onmicrosoft.com
# ---------------------------------------------------------------------------
function Get-DestinationEmail {
    param([string]$SourceUpn)
    $alias = ($SourceUpn -split '@')[0]
    return "$alias@[destination-tenant].onmicrosoft.com"
}

# ---------------------------------------------------------------------------
# Helper: map trustee address to destination domain where possible
# ---------------------------------------------------------------------------
function Get-TrusteeDestination {
    param([string]$Trustee)
    if ($Trustee -match '@[client]\.com\.au$') {
        return $Trustee -replace '@[client]\.com\.au$', '@[destination-tenant].onmicrosoft.com'
    }
    return $Trustee
}

# ---------------------------------------------------------------------------
# Collections
# ---------------------------------------------------------------------------
$inventoryRows   = [System.Collections.Generic.List[PSCustomObject]]::new()
$permissionRows  = [System.Collections.Generic.List[PSCustomObject]]::new()
$bittitanRows    = [System.Collections.Generic.List[PSCustomObject]]::new()

$skipped = [System.Collections.Generic.List[string]]::new()

# ---------------------------------------------------------------------------
# Main loop — one pass per shared mailbox
# ---------------------------------------------------------------------------
$counter = 0
foreach ($row in $inputList) {
    $counter++
    $upn         = $row.userPrincipalName.Trim()
    $displayName = $row.displayName.Trim()

    Write-Host "[$counter/$($inputList.Count)] $displayName ($upn)" -ForegroundColor Cyan

    # ------------------------------------------------------------------
    # Get mailbox object — include inactive mailboxes (e.g. Location4-old)
    # ------------------------------------------------------------------
    $mbx = $null
    try {
        $mbx = Get-Mailbox -Identity $upn -IncludeInactiveMailbox -ErrorAction Stop
    }
    catch {
        Write-Host "  WARNING: Could not retrieve mailbox — skipping. Error: $_" -ForegroundColor Yellow
        $skipped.Add($upn)
        continue
    }

    $primarySmtp     = $mbx.PrimarySmtpAddress.ToString()
    $destinationEmail = Get-DestinationEmail -SourceUpn $upn

    $allAddresses = ($mbx.EmailAddresses |
        Where-Object { $_ -like 'smtp:*' } |
        ForEach-Object { $_ -replace '^smtp:', '' }) -join ';'

    # ------------------------------------------------------------------
    # Mailbox statistics (size, item count, last logon)
    # ------------------------------------------------------------------
    $sizeGb       = $null
    $itemCount    = $null
    $lastLogon    = $null

    try {
        $stats = Get-MailboxStatistics -Identity $upn -IncludeQuarantinedRecipient -ErrorAction SilentlyContinue
        if ($null -eq $stats) {
            # Fallback for inactive mailboxes
            $stats = Get-MailboxStatistics -Identity $mbx.ExchangeGuid.ToString() -ErrorAction SilentlyContinue
        }
        if ($stats) {
            # TotalItemSize comes back as a ByteQuantifiedSize — extract bytes
            $bytes    = $stats.TotalItemSize.Value.ToBytes()
            $sizeGb   = [math]::Round($bytes / 1GB, 2)
            $itemCount = $stats.ItemCount
            $lastLogon = $stats.LastLogonTime
        }
    }
    catch {
        Write-Host "  Note: Could not retrieve mailbox statistics." -ForegroundColor Yellow
    }

    # ------------------------------------------------------------------
    # Auto-reply configuration
    # ------------------------------------------------------------------
    $autoReplyState   = $null
    $autoReplyMessage = $null

    try {
        $autoReply = Get-MailboxAutoReplyConfiguration -Identity $upn -ErrorAction SilentlyContinue
        if ($autoReply) {
            $autoReplyState   = $autoReply.AutoReplyState.ToString()
            $autoReplyMessage = Remove-HtmlTags -Text $autoReply.InternalMessage
        }
    }
    catch {
        Write-Host "  Note: Could not retrieve auto-reply configuration." -ForegroundColor Yellow
    }

    # ------------------------------------------------------------------
    # Inventory row
    # ------------------------------------------------------------------
    $inventoryRows.Add([PSCustomObject]@{
        DisplayName       = $mbx.DisplayName
        Alias             = $mbx.Alias
        SourcePrimarySmtp = $primarySmtp
        DestinationEmail  = $destinationEmail
        AllEmailAddresses = $allAddresses
        HiddenFromGAL     = $mbx.HiddenFromAddressListsEnabled
        IsInactive        = $mbx.IsInactiveMailbox
        MailboxSizeGB     = $sizeGb
        ItemCount         = $itemCount
        LastLogonTime     = $lastLogon
        AutoReplyState    = $autoReplyState
        AutoReplyMessage  = $autoReplyMessage
    })

    # ------------------------------------------------------------------
    # BitTitan mapping row
    # ------------------------------------------------------------------
    $bittitanRows.Add([PSCustomObject]@{
        SourceEmail      = $primarySmtp
        DestinationEmail = $destinationEmail
    })

    # ------------------------------------------------------------------
    # Permissions — Full Access
    # ------------------------------------------------------------------
    try {
        Get-MailboxPermission -Identity $primarySmtp -ErrorAction SilentlyContinue |
            Where-Object {
                $_.AccessRights -contains 'FullAccess' -and
                -not $_.IsInherited -and
                $_.User -notlike 'NT AUTHORITY\*'
            } |
            ForEach-Object {
                $trustee = $_.User.ToString()
                $permissionRows.Add([PSCustomObject]@{
                    Mailbox               = $primarySmtp
                    Permission            = 'FullAccess'
                    Trustee               = $trustee
                    TrusteeDestinationEmail = Get-TrusteeDestination -Trustee $trustee
                })
            }
    }
    catch {
        Write-Host "  Note: Could not retrieve FullAccess permissions." -ForegroundColor Yellow
    }

    # ------------------------------------------------------------------
    # Permissions — Send As
    # ------------------------------------------------------------------
    try {
        Get-RecipientPermission -Identity $primarySmtp -ErrorAction SilentlyContinue |
            Where-Object {
                $_.AccessRights -contains 'SendAs' -and
                $_.Trustee -notlike 'NT AUTHORITY\*'
            } |
            ForEach-Object {
                $trustee = $_.Trustee.ToString()
                $permissionRows.Add([PSCustomObject]@{
                    Mailbox               = $primarySmtp
                    Permission            = 'SendAs'
                    Trustee               = $trustee
                    TrusteeDestinationEmail = Get-TrusteeDestination -Trustee $trustee
                })
            }
    }
    catch {
        Write-Host "  Note: Could not retrieve SendAs permissions." -ForegroundColor Yellow
    }

    # ------------------------------------------------------------------
    # Permissions — Send on Behalf
    # ------------------------------------------------------------------
    $mbx.GrantSendOnBehalfTo | ForEach-Object {
        if (-not [string]::IsNullOrWhiteSpace($_)) {
            $trustee = $_.ToString()
            $permissionRows.Add([PSCustomObject]@{
                Mailbox               = $primarySmtp
                Permission            = 'SendOnBehalf'
                Trustee               = $trustee
                TrusteeDestinationEmail = Get-TrusteeDestination -Trustee $trustee
            })
        }
    }

    Write-Host "  OK — smtp: $primarySmtp  dest: $destinationEmail  size: $($sizeGb)GB  inactive: $($mbx.IsInactiveMailbox)" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Export CSVs
# ---------------------------------------------------------------------------
$inventoryPath  = Join-Path $outputDir 'shared-mailboxes-inventory.csv'
$permissionsPath = Join-Path $outputDir 'shared-mailbox-permissions.csv'
$bittitanPath   = Join-Path $outputDir 'bittitan-shared-mapping.csv'

$inventoryRows  | Export-Csv -Path $inventoryPath  -NoTypeInformation -Encoding UTF8
$permissionRows | Export-Csv -Path $permissionsPath -NoTypeInformation -Encoding UTF8
$bittitanRows   | Export-Csv -Path $bittitanPath   -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
Disconnect-ExchangeOnline -Confirm:$false

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
Write-Host @"

==============================================================
  Export complete — $timestamp
==============================================================
  Mailboxes processed  : $($inventoryRows.Count)  (of $($inputList.Count) in input)
  Mailboxes skipped    : $($skipped.Count)$(if ($skipped.Count -gt 0) { "`n    " + ($skipped -join "`n    ") } else { '' })
  Permission entries   : $($permissionRows.Count)

  Output files:
    $inventoryPath
    $permissionsPath
    $bittitanPath

  Next steps:
    1. Review shared-mailboxes-inventory.csv — verify SourcePrimarySmtp and
       DestinationEmail for all 23 rows before creating mailboxes in [Client].
    2. Use bittitan-shared-mapping.csv for BitTitan Add -> Import from CSV
       in the existing mailbox migration project.
    3. Retain shared-mailbox-permissions.csv — use post-cutover to re-apply
       Full Access, Send As, and Send on Behalf delegations in [Client].
==============================================================
"@ -ForegroundColor Cyan
