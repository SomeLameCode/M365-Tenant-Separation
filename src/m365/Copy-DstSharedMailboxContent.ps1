#Requires -Version 7.0
#Requires -Modules ExchangeOnlineManagement

<#
.SYNOPSIS
    Copies the full contents of Location4-old@[client-domain] into a subfolder of
    Location4@[client-domain] named 'zzz_Location4Old'.

.DESCRIPTION
    MAKES CHANGES to the [Client] Exchange Online tenant. Run with care.

    Uses Exchange Online's native PST export/import mechanism to stage mailbox content
    through Azure Blob Storage. Both operations run server-side as background jobs; this
    script polls until each job completes. The source mailbox is NOT modified.

    PHASES
    ------
    Phase 1 - Export
      Exports all content from Location4-old@[client-domain] to a PST file at the
      Azure Blob SAS URL supplied via -BlobSasUrl. Expected duration: 30-90 min for ~1.2 GB.

    Phase 2 - Import
      Imports the PST into Location4@[client-domain] under the subfolder
      'zzz_Location4Old'. The folder is created automatically if it does not exist.

    PRE-REQUISITES (complete before running this script)
    -----------------------------------------------------
    1. Assign the 'Mailbox Import Export' RBAC role to your admin account and wait ~1 hour:
         New-ManagementRoleAssignment -Role "Mailbox Import Export" ``
             -User "admin@[destination-tenant].onmicrosoft.com"

       Without this role the export cmdlet fails immediately with "insufficient permissions".

    2. Create a write-capable Azure Blob SAS URL:
         Storage account : intunecollection
         Container       : mailbox-exports  (create in Azure Portal if absent)
         Blob name       : Location4-old-YYYYMMDD.pst
         SAS resource    : Blob  (NOT Container)
         SAS permissions : Read + Write + Create  (rcw)
         SAS expiry      : at least 24 hours from now

       Generate in Azure Portal:
         Storage account -> Containers -> mailbox-exports ->
         ... -> Generate SAS -> set resource=Blob, permissions=rcw, expiry=+24h -> Generate

       Pass the resulting URL as -BlobSasUrl.

    POST-RUN CLEANUP (required -- do not skip)
    ------------------------------------------
    Delete the PST blob from Azure Blob Storage after confirming the import.
    The blob contains a full copy of live mailbox data.

.PARAMETER BlobSasUrl
    Full Azure Blob SAS URL pointing to the staging PST file (write + read capable).
    Example:
      https://intunecollection.blob.core.windows.net/mailbox-exports/Location4-old-20260417.pst?sv=...

.EXAMPLE
    pwsh -File .\src\m365\Copy-DstSharedMailboxContent.ps1 `
         -BlobSasUrl "https://intunecollection.blob.core.windows.net/mailbox-exports/Location4-old-20260417.pst?sv=..."

.NOTES
    Prerequisites:
      - PowerShell 7+
      - ExchangeOnlineManagement module v3+
      - Exchange Administrator or Global Administrator role in [Client] tenant
      - 'Mailbox Import Export' management role assigned to your admin account (see above)

    Authentication:
      Interactive device-login flow. Sign in with a [Client] admin account when prompted.

    Keep the PowerShell window open during the entire run -- the script polls until both
    the export and import jobs complete. Closing the window does NOT cancel the server-side
    jobs; however you will lose the progress output and will need to check job status manually.
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string] $BlobSasUrl
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

$SourceMailbox   = 'Location4-old@[client-domain]'
$DestMailbox     = 'Location4@[client-domain]'
$TargetFolder    = 'zzz_Location4_Old'
$datestamp       = Get-Date -Format 'yyyyMMdd'
$ExportJobName   = "Location4Old-Export-$datestamp"
$ImportJobName   = "Location4Old-Import-$datestamp"
$PollIntervalSec = 30

# Terminal states that end the polling loop
$TerminalStates  = @('Completed', 'CompletedWithWarning', 'Failed', 'Suspended')

# ---------------------------------------------------------------------------
# Step 1: Validate parameters
# ---------------------------------------------------------------------------

Write-Step "Validating parameters"

if (-not $BlobSasUrl.StartsWith('https://')) {
    throw "-BlobSasUrl must be a full HTTPS Azure Blob SAS URL."
}
if ($BlobSasUrl -notmatch '\.pst\?') {
    throw "-BlobSasUrl must point to a .pst blob (e.g. .../mailbox-exports/Location4-old-20260417.pst?sv=...)."
}

$blobPath = $BlobSasUrl.Split('?')[0]

Write-Info "Source mailbox : $SourceMailbox"
Write-Info "Dest mailbox   : $DestMailbox"
Write-Info "Target folder  : $TargetFolder"
Write-Info "Export job     : $ExportJobName"
Write-Info "Import job     : $ImportJobName"
Write-Info "Blob path      : $blobPath"

# ---------------------------------------------------------------------------
# Step 2: Connect to Exchange Online
# ---------------------------------------------------------------------------

Write-Step "Connecting to [Client] Exchange Online"
Write-Info "Open https://microsoft.com/devicelogin and enter the code shown below."
Write-Info "Sign in with a [Client] Exchange Administrator or Global Administrator account."

Connect-ExchangeOnline -Device -ShowBanner:$false

Write-Info "Connected."

# ---------------------------------------------------------------------------
# Step 3: Check for stale jobs from a previous run on the same date
# ---------------------------------------------------------------------------

Write-Step "Checking for pre-existing jobs"

$existingExport = Get-MailboxExportRequest -Name $ExportJobName -ErrorAction SilentlyContinue
if ($existingExport) {
    Write-Warn "Export job '$ExportJobName' already exists (Status: $($existingExport.Status))."
    $answer = Read-Host "    Remove the existing export job and continue? (y/N)"
    if ($answer -ieq 'y') {
        Remove-MailboxExportRequest -Identity "$SourceMailbox\$ExportJobName" -Confirm:$false
        Write-Info "Removed stale export job."
    } else {
        throw "Aborted -- remove or rename the stale job manually and re-run."
    }
}

$existingImport = Get-MailboxImportRequest -Name $ImportJobName -ErrorAction SilentlyContinue
if ($existingImport) {
    Write-Warn "Import job '$ImportJobName' already exists (Status: $($existingImport.Status))."
    $answer = Read-Host "    Remove the existing import job and continue? (y/N)"
    if ($answer -ieq 'y') {
        Remove-MailboxImportRequest -Identity "$DestMailbox\$ImportJobName" -Confirm:$false
        Write-Info "Removed stale import job."
    } else {
        throw "Aborted -- remove or rename the stale job manually and re-run."
    }
}

Write-Info "No conflicting jobs found."

# ---------------------------------------------------------------------------
# Step 4: Phase 1 -- Export source mailbox to PST in Azure Blob
# ---------------------------------------------------------------------------

Write-Step "Phase 1: Exporting $SourceMailbox to PST"
Write-Info "Submitting export job. This may take 30-90 min for ~1.2 GB."

New-MailboxExportRequest `
    -Mailbox      $SourceMailbox `
    -FilePath     $BlobSasUrl `
    -Name         $ExportJobName `
    -BadItemLimit 50 | Out-Null

Write-Info "Export job submitted. Polling every $PollIntervalSec seconds -- do not close this window..."

do {
    Start-Sleep -Seconds $PollIntervalSec
    $stats = Get-MailboxExportRequest -Name $ExportJobName |
             Get-MailboxExportRequestStatistics
    $pct   = if ($null -ne $stats.PercentComplete) { $stats.PercentComplete } else { 0 }
    Write-Info ("[{0}]  Status: {1,-22}  Progress: {2,3}%  Items: {3}" -f `
        (Get-Date -Format 'HH:mm:ss'), $stats.Status, $pct, $stats.ItemsTransferred)
} while ($stats.Status -notin $TerminalStates)

if ($stats.Status -notin @('Completed', 'CompletedWithWarning')) {
    throw ("Export job ended with status '$($stats.Status)'.`n" +
           "Run: Get-MailboxExportRequestStatistics -Identity '$SourceMailbox\$ExportJobName' -IncludeReport | Select-Object -ExpandProperty Report")
}

Write-Host "`n    Export COMPLETE - $($stats.ItemsTransferred) items transferred (Status: $($stats.Status))." -ForegroundColor Green

# ---------------------------------------------------------------------------
# Step 5: Phase 2 -- Import PST into destination folder
# ---------------------------------------------------------------------------

Write-Step "Phase 2: Importing PST into $DestMailbox\$TargetFolder"

New-MailboxImportRequest `
    -Mailbox          $DestMailbox `
    -FilePath         $BlobSasUrl `
    -TargetRootFolder $TargetFolder `
    -Name             $ImportJobName `
    -BadItemLimit     50 | Out-Null

Write-Info "Import job submitted. Polling every $PollIntervalSec seconds -- do not close this window..."

do {
    Start-Sleep -Seconds $PollIntervalSec
    $stats = Get-MailboxImportRequest -Name $ImportJobName |
             Get-MailboxImportRequestStatistics
    $pct   = if ($null -ne $stats.PercentComplete) { $stats.PercentComplete } else { 0 }
    Write-Info ("[{0}]  Status: {1,-22}  Progress: {2,3}%  Items: {3}" -f `
        (Get-Date -Format 'HH:mm:ss'), $stats.Status, $pct, $stats.ItemsTransferred)
} while ($stats.Status -notin $TerminalStates)

if ($stats.Status -notin @('Completed', 'CompletedWithWarning')) {
    throw ("Import job ended with status '$($stats.Status)'.`n" +
           "Run: Get-MailboxImportRequestStatistics -Identity '$DestMailbox\$ImportJobName' -IncludeReport | Select-Object -ExpandProperty Report")
}

Write-Host "`n    Import COMPLETE - $($stats.ItemsTransferred) items transferred (Status: $($stats.Status))." -ForegroundColor Green

# ---------------------------------------------------------------------------
# Step 6: Verify destination folder
# ---------------------------------------------------------------------------

Write-Step "Verifying destination folder"

$folderStats = Get-MailboxFolderStatistics -Identity $DestMailbox |
               Where-Object { $_.Name -eq $TargetFolder }

if ($folderStats) {
    Write-Info "Folder found   : $($folderStats.FolderPath)"
    Write-Info "Items          : $($folderStats.ItemsInFolder)"
    Write-Info "Size           : $($folderStats.FolderSize)"
} else {
    Write-Warn "Folder '$TargetFolder' not found in statistics -- may take a few minutes to appear."
    Write-Warn "Verify manually in Outlook Web: open $DestMailbox and look for '$TargetFolder'."
}

# ---------------------------------------------------------------------------
# Step 7: Cleanup prompt
# ---------------------------------------------------------------------------

Write-Step "Cleanup"

$removeJobs = Read-Host "    Remove completed EXO export and import jobs? (y/N)"
if ($removeJobs -ieq 'y') {
    Remove-MailboxExportRequest -Identity "$SourceMailbox\$ExportJobName" -Confirm:$false
    Remove-MailboxImportRequest -Identity "$DestMailbox\$ImportJobName" -Confirm:$false
    Write-Info "Jobs removed."
} else {
    Write-Info "Jobs retained. Remove them when ready:"
    Write-Info "  Remove-MailboxExportRequest -Identity '$SourceMailbox\$ExportJobName' -Confirm:`$false"
    Write-Info "  Remove-MailboxImportRequest -Identity '$DestMailbox\$ImportJobName' -Confirm:`$false"
}

# ---------------------------------------------------------------------------
# Disconnect
# ---------------------------------------------------------------------------

try { Disconnect-ExchangeOnline -Confirm:$false } catch { <# ignore cleanup errors #> }

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------

Write-Host @"

==============================================================
  Copy-DstSharedMailboxContent complete
==============================================================
  Source  : $SourceMailbox
  Dest    : $DestMailbox
  Folder  : $TargetFolder

  !! ACTION REQUIRED:
     Delete the staging PST blob from Azure Blob Storage.
     The blob contains a full copy of live mailbox data.
     Blob: $blobPath

  To verify import via PowerShell:
    Connect-ExchangeOnline -Device -ShowBanner:`$false
    Get-MailboxFolderStatistics -Identity '$DestMailbox' |
        Where-Object { `$_.Name -eq '$TargetFolder' } |
        Select-Object Name, ItemsInFolder, FolderSize
==============================================================
"@
