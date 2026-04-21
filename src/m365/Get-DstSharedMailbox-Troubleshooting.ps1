#Requires -Version 7.0
#Requires -Modules ExchangeOnlineManagement

<#
.SYNOPSIS
    Diagnoses the 4 shared mailboxes that are failing MigrationWiz pre-stage with
    "destination endpoint failed to respond" on the [Client] destination tenant.

.DESCRIPTION
    READ-ONLY. Makes no changes to any tenant.

    Connects to the [Client] DESTINATION Exchange Online tenant and runs the
    following checks against each mailbox listed in
    .\input\shared-mailboxes-troubleshooting.csv:

      1. Mailbox exists             (Get-Mailbox)
      2. RecipientTypeDetails       SharedMailbox expected
      3. EWSEnabled                 Must be True for MigrationWiz to connect
      4. MaxSendSize / MaxReceiveSize  Should be >= 150 MB (set by Set-DstMailboxSizeLimits)
      5. HiddenFromGAL              Info only
      6. Folder count               > 1000 folders can trigger MigrationWiz 15-min timeout
      7. Mailbox size / item count  Info only

    Why the destination endpoint fails:
      MigrationWiz must authenticate to the destination mailbox via EWS and retrieve
      a full folder list within 15 minutes. If EWS is disabled at the per-mailbox
      level, or the mailbox has an unusually large number of folders, the connection
      times out and the job is aborted.

    Produces:
      output\<timestamp>\dst-shared-mailbox-troubleshooting.csv
          One row per mailbox. All checks as columns plus an OverallStatus column:
          PASS  - no issues found
          ISSUES FOUND  - one or more FAIL or WARN flags raised

.NOTES
    Prerequisites:
      - PowerShell 7+
      - ExchangeOnlineManagement module v3+  (Install-Module ExchangeOnlineManagement)
      - Exchange Admin credentials for the [Client] DESTINATION tenant

    Run from the repo root:
      pwsh -File src\m365\Get-DstSharedMailbox-Troubleshooting.ps1

    Input file:
      src\input\shared-mailboxes-troubleshooting.csv
      Headers: DisplayName, Alias, DestinationPrimarySmtpAddress, Source-SMTP

    Output lands in .\src\output\YYYYMMDD-HHmmss\ relative to the current working directory.

    Destination tenant: [destination-tenant].onmicrosoft.com ([Client])
    Source tenant:      [client-domain] ([Source Tenant] - not connected by this script)

    If EWSEnabled = False for any mailbox, fix with:
      Set-CASMailbox -Identity <address> -EWSEnabled $true
    Then resubmit the mailbox in MigrationWiz.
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
$inputCsv = Join-Path $PSScriptRoot '..\input\shared-mailboxes-troubleshooting.csv'

if (-not (Test-Path $inputCsv)) {
    Write-Host "ERROR: Input file not found: $inputCsv" -ForegroundColor Red
    exit 1
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$repoRoot  = (Resolve-Path (Join-Path $PSScriptRoot '..\..\')).Path
$outputDir = Join-Path $repoRoot "src\output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Host "`nOutput directory: $outputDir`n" -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# Load input list
# ---------------------------------------------------------------------------
$inputList = Import-Csv -Path $inputCsv -Encoding UTF8
Write-Host "Input: $($inputList.Count) mailboxes loaded from shared-mailboxes-troubleshooting.csv`n" -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# Connect to Exchange Online - [Client] DESTINATION tenant
# ---------------------------------------------------------------------------
Write-Host "Connecting to [Client] DESTINATION Exchange Online..." -ForegroundColor Yellow
Write-Host "Open https://microsoft.com/devicelogin and enter the code shown below.`n" -ForegroundColor Yellow
Connect-ExchangeOnline -Device -ShowBanner:$false

# ---------------------------------------------------------------------------
# Helper: convert a mailbox size string to MB for threshold comparison
# e.g. "157286400 B (150 MB)" or a ByteQuantifiedSize object
# ---------------------------------------------------------------------------
function ConvertTo-MB {
    param($SizeValue)
    if ($null -eq $SizeValue) { return $null }
    try {
        # ByteQuantifiedSize object returned by Get-Mailbox
        $bytes = $SizeValue.ToBytes()
        return [math]::Round($bytes / 1MB, 2)
    }
    catch {
        # Fall back to string parsing
        $str = $SizeValue.ToString()
        if ($str -match '(\d[\d,]*)\s*B\b') {
            return [math]::Round([long]($Matches[1] -replace ',', '') / 1MB, 2)
        }
        return $null
    }
}

# ---------------------------------------------------------------------------
# Results collection
# ---------------------------------------------------------------------------
$results = [System.Collections.Generic.List[PSCustomObject]]::new()

# ---------------------------------------------------------------------------
# Main loop - one pass per mailbox
# ---------------------------------------------------------------------------
$counter = 0
foreach ($row in $inputList) {
    $counter++
    $destAddr    = $row.DestinationPrimarySmtpAddress.Trim()
    $displayName = $row.DisplayName.Trim()
    $sourceAddr  = $row.'Source-SMTP'.Trim()

    Write-Host "[$counter/$($inputList.Count)] $displayName" -ForegroundColor Cyan
    Write-Host "  Destination : $destAddr" -ForegroundColor Gray
    Write-Host "  Source      : $sourceAddr" -ForegroundColor Gray

    # Initialise result row with defaults
    $result = [PSCustomObject]@{
        DisplayName         = $displayName
        Alias               = $row.Alias.Trim()
        DestinationAddress  = $destAddr
        SourceAddress       = $sourceAddr
        MailboxExists       = 'UNKNOWN'
        RecipientTypeDetails = 'UNKNOWN'
        EWSEnabled          = 'UNKNOWN'
        MaxSendSizeMB       = 'UNKNOWN'
        MaxReceiveSizeMB    = 'UNKNOWN'
        HiddenFromGAL       = 'UNKNOWN'
        FolderCount         = 'UNKNOWN'
        MailboxSizeGB       = 'UNKNOWN'
        ItemCount           = 'UNKNOWN'
        EWSCheck            = 'UNKNOWN'
        SizeLimitCheck      = 'UNKNOWN'
        FolderCountCheck    = 'UNKNOWN'
        OverallStatus       = 'UNKNOWN'
    }

    $issues = [System.Collections.Generic.List[string]]::new()

    # ------------------------------------------------------------------
    # CHECK 1 + 2: Mailbox exists and is correct type
    # ------------------------------------------------------------------
    $mbx = $null
    try {
        $mbx = Get-Mailbox -Identity $destAddr -ErrorAction Stop
        $result.MailboxExists        = 'EXISTS'
        $result.RecipientTypeDetails = $mbx.RecipientTypeDetails.ToString()

        if ($mbx.RecipientTypeDetails -ne 'SharedMailbox') {
            $issues.Add("RecipientTypeDetails is '$($mbx.RecipientTypeDetails)' - expected SharedMailbox")
            Write-Host "  [WARN] RecipientTypeDetails = $($mbx.RecipientTypeDetails) (expected SharedMailbox)" -ForegroundColor Yellow
        }
        else {
            Write-Host "  [PASS] Mailbox exists as SharedMailbox" -ForegroundColor Green
        }

        # HiddenFromGAL
        $result.HiddenFromGAL = $mbx.HiddenFromAddressListsEnabled.ToString()

        # Size limits
        $sendMB    = ConvertTo-MB -SizeValue $mbx.MaxSendSize
        $receiveMB = ConvertTo-MB -SizeValue $mbx.MaxReceiveSize
        $result.MaxSendSizeMB    = if ($null -ne $sendMB)    { $sendMB }    else { 'N/A (org default)' }
        $result.MaxReceiveSizeMB = if ($null -ne $receiveMB) { $receiveMB } else { 'N/A (org default)' }

        # Flag size limit < 150 MB only when explicitly set (not org default)
        $sizeFail = $false
        if ($null -ne $sendMB -and $sendMB -lt 150) {
            $issues.Add("MaxSendSize = $($sendMB)MB (expected >= 150 MB)")
            $sizeFail = $true
        }
        if ($null -ne $receiveMB -and $receiveMB -lt 150) {
            $issues.Add("MaxReceiveSize = $($receiveMB)MB (expected >= 150 MB)")
            $sizeFail = $true
        }
        $result.SizeLimitCheck = if ($sizeFail) { 'WARN' } else { 'PASS' }

        if ($sizeFail) {
            Write-Host "  [WARN] Mailbox size limits below 150 MB - Send: $($result.MaxSendSizeMB) MB  Receive: $($result.MaxReceiveSizeMB) MB" -ForegroundColor Yellow
        }
        else {
            Write-Host "  [PASS] Size limits OK - Send: $($result.MaxSendSizeMB)  Receive: $($result.MaxReceiveSizeMB)" -ForegroundColor Green
        }
    }
    catch {
        $result.MailboxExists = 'NOT FOUND'
        $issues.Add("Mailbox does not exist in destination tenant")
        Write-Host "  [FAIL] Mailbox NOT FOUND in [Client] destination tenant" -ForegroundColor Red
        # Cannot run further checks without a mailbox object
        $result.EWSCheck       = 'SKIP'
        $result.SizeLimitCheck = 'SKIP'
        $result.FolderCountCheck = 'SKIP'
        $result.OverallStatus  = 'ISSUES FOUND'
        $results.Add($result)
        continue
    }

    # ------------------------------------------------------------------
    # CHECK 3: EWS enabled at per-mailbox level
    # ------------------------------------------------------------------
    try {
        $cas = Get-CASMailbox -Identity $destAddr -ErrorAction Stop
        $result.EWSEnabled = $cas.EWSEnabled.ToString()

        if ($cas.EWSEnabled -eq $false) {
            $issues.Add("EWSEnabled = False - MigrationWiz cannot connect via EWS")
            $result.EWSCheck = 'FAIL'
            Write-Host "  [FAIL] EWSEnabled = False -- this is the most likely cause of the MigrationWiz error" -ForegroundColor Red
        }
        else {
            $result.EWSCheck = 'PASS'
            Write-Host "  [PASS] EWSEnabled = True" -ForegroundColor Green
        }
    }
    catch {
        $result.EWSEnabled = 'ERROR'
        $result.EWSCheck   = 'ERROR'
        $issues.Add("Could not retrieve CAS mailbox settings: $_")
        Write-Host "  [ERROR] Could not retrieve CAS mailbox settings: $_" -ForegroundColor Red
    }

    # ------------------------------------------------------------------
    # CHECK 4: Folder count (> 1000 triggers MigrationWiz 15-min timeout)
    # ------------------------------------------------------------------
    try {
        $folders = Get-MailboxFolderStatistics -Identity $destAddr -ErrorAction Stop
        $folderCount = ($folders | Measure-Object).Count
        $result.FolderCount = $folderCount

        if ($folderCount -gt 1000) {
            $issues.Add("Folder count = $folderCount (> 1000 may trigger MigrationWiz timeout)")
            $result.FolderCountCheck = 'WARN'
            Write-Host "  [WARN] Folder count = $folderCount (> 1000 can cause MigrationWiz 15-min timeout)" -ForegroundColor Yellow
        }
        else {
            $result.FolderCountCheck = 'PASS'
            Write-Host "  [PASS] Folder count = $folderCount" -ForegroundColor Green
        }
    }
    catch {
        $result.FolderCount      = 'ERROR'
        $result.FolderCountCheck = 'ERROR'
        $issues.Add("Could not retrieve folder statistics: $_")
        Write-Host "  [ERROR] Could not retrieve folder statistics: $_" -ForegroundColor Red
    }

    # ------------------------------------------------------------------
    # CHECK 5: Mailbox statistics (size / item count - info only)
    # ------------------------------------------------------------------
    try {
        $stats = Get-MailboxStatistics -Identity $destAddr -ErrorAction SilentlyContinue
        if ($stats) {
            # TotalItemSize is a deserialized ByteQuantifiedSize in remote sessions
            # -- .ToBytes() is unavailable; parse the byte count from the string instead
            # String format: "X.X MB (Y,YYY,YYY bytes)" or "Y,YYY,YYY B (Y,YYY,YYY bytes)"
            $sizeStr = $stats.TotalItemSize.ToString()
            if ($sizeStr -match '\(([0-9,]+)\s*bytes?\)') {
                $bytes = [long]($Matches[1] -replace ',', '')
                $result.MailboxSizeGB = [math]::Round($bytes / 1GB, 3)
            }
            else {
                $result.MailboxSizeGB = $sizeStr
            }
            $result.ItemCount = $stats.ItemCount
            Write-Host "  [INFO] Size = $($result.MailboxSizeGB) GB  Items = $($result.ItemCount)" -ForegroundColor Gray
        }
        else {
            $result.MailboxSizeGB = 'N/A'
            $result.ItemCount     = 'N/A'
            Write-Host "  [INFO] No mailbox statistics available (mailbox likely empty)" -ForegroundColor Gray
        }
    }
    catch {
        $result.MailboxSizeGB = 'ERROR'
        $result.ItemCount     = 'ERROR'
        Write-Host "  [WARN] Could not retrieve mailbox statistics: $_" -ForegroundColor Yellow
    }

    # ------------------------------------------------------------------
    # Overall status
    # ------------------------------------------------------------------
    if ($issues.Count -gt 0) {
        $result.OverallStatus = 'ISSUES FOUND'
        Write-Host "  --> $($issues.Count) issue(s) found:" -ForegroundColor Red
        $issues | ForEach-Object { Write-Host "      - $_" -ForegroundColor Red }
    }
    else {
        $result.OverallStatus = 'PASS'
        Write-Host "  --> All checks passed" -ForegroundColor Green
    }

    $results.Add($result)
    Write-Host ""
}

# ---------------------------------------------------------------------------
# Export CSV
# ---------------------------------------------------------------------------
$outputCsv = Join-Path $outputDir 'dst-shared-mailbox-troubleshooting.csv'
$results | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------
Disconnect-ExchangeOnline -Confirm:$false

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
$issueMailboxes = @($results | Where-Object { $_.OverallStatus -ne 'PASS' })
$passCount      = @($results | Where-Object { $_.OverallStatus -eq 'PASS' }).Count

Write-Host @"

==============================================================
  Troubleshooting check complete -- $timestamp
==============================================================
  Mailboxes checked : $($results.Count)
  PASS              : $passCount
  ISSUES FOUND      : $($issueMailboxes.Count)

"@ -ForegroundColor Cyan

if ($issueMailboxes.Count -gt 0) {
    Write-Host "  Mailboxes with issues:" -ForegroundColor Red
    foreach ($m in $issueMailboxes) {
        Write-Host "    $($m.DisplayName) ($($m.DestinationAddress))" -ForegroundColor Red
        Write-Host "      EWS: $($m.EWSEnabled)  Folders: $($m.FolderCount)  Type: $($m.RecipientTypeDetails)" -ForegroundColor Red
    }
    Write-Host ""
    Write-Host "  Recommended fix if EWSEnabled = False:" -ForegroundColor Yellow
    Write-Host "    Set-CASMailbox -Identity <address> -EWSEnabled `$true" -ForegroundColor Yellow
    Write-Host "  Then resubmit the mailbox in MigrationWiz." -ForegroundColor Yellow
}
else {
    Write-Host "  No issues found. If MigrationWiz still fails after resubmit," -ForegroundColor Green
    Write-Host "  raise a support ticket with BitTitan and provide the CSV output." -ForegroundColor Green
}

Write-Host @"

  Output file:
    $outputCsv
==============================================================
"@ -ForegroundColor Cyan
