<#
.SYNOPSIS
    Download per-device Autopilot hash CSVs from Azure Blob Storage and bulk-import
    them into the [Client] Intune tenant via Microsoft Graph.

.DESCRIPTION
    Deployment : Run manually by the migration admin (once-off).
    Run context: Any workstation with PowerShell 5.1+ and internet access.

    Step 1 — Prerequisite check
        Verifies that the Microsoft.Graph.Authentication module is installed.
        Prompts to install if missing.

    Step 2 — List blobs
        Calls the Azure Blob Storage List Blobs REST API using the supplied SAS token
        (must have Read + List permissions on the container).

    Step 3 — Download CSVs
        Downloads each .csv blob to a temp folder ($env:TEMP\DstAutopilotImport\).

    Step 4 — Merge and deduplicate
        Reads all CSVs, deduplicates by 'Device Serial Number' (last-seen wins),
        validates serial and hash presence, and optionally applies a Group Tag.

    Step 5 — Authenticate
        Runs Connect-MgGraph interactively against the [Client] tenant.
        Requires DeviceManagementServiceConfig.ReadWrite.All scope.
        The signing-in account must be an Intune Administrator or Global Administrator
        in the [Client] tenant.

    Step 6 — Import
        POSTs device identities to:
          POST /v1.0/deviceManagement/importedWindowsAutopilotDeviceIdentities/import
        Sent in batches of 500 (Graph API limit per call).

    Step 7 — Poll
        Polls imported device records every 30 seconds (up to 15 minutes) until all
        reach a terminal state (complete / error / unknown).

    Step 8 — Report
        Writes a summary to the console and saves a CSV report to the working directory.

    Step 9 — Cleanup
        Removes temp CSV files.

.PARAMETER StorageAccountName
    Azure Storage account name. Default: intunecollection

.PARAMETER ContainerName
    Blob container name. Default:

.PARAMETER SasToken
    SAS token with Read + List permissions on the container (include leading '?').
    NOTE: The SAS used by Get-SrcDeviceHash.ps1 is write-only (PUT).
    Generate a separate Read + List SAS in the [Source Tenant] Azure portal:
      Storage account -> Containers -> hashes -> Generate SAS
      Permissions: Read, List   Expiry: set appropriately

.PARAMETER DstTenantId
    Entra tenant ID (GUID) of the [Client] tenant.

.PARAMETER GroupTag
    Optional Autopilot group tag applied to all imported devices. Leave blank to keep
    whatever value is already in the CSV (usually blank).

.PARAMETER DryRun
    Download and merge CSVs but skip Graph authentication and import.
    Use to verify blob access and CSV content before committing.

.EXAMPLE
    .\Import-DstAutopilotHashes.ps1 `
        -SasToken "<SAS-TOKEN-REDACTED>" `
        -TenantId "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

.EXAMPLE
    .\Import-DstAutopilotHashes.ps1 `
        -SasToken "<SAS-TOKEN-REDACTED>" `
        -TenantId "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx" `
        -GroupTag "[client]" `
        -DryRun

.NOTES
    Prerequisites:
      Install-Module Microsoft.Graph.Authentication -Scope CurrentUser

    Graph permission required:
      DeviceManagementServiceConfig.ReadWrite.All

    After successful import, assign an Autopilot deployment profile to the devices:
      Intune admin centre -> Devices -> Windows -> Windows enrollment ->
      Deployment profiles -> Assign
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $StorageAccountName = "",
    [string] $ContainerName      = "",

    [Parameter(Mandatory)]
    [string] $SasToken,          

    [Parameter(Mandatory)]
    [string] $DstTenantId,      # [Client] Entra tenant GUID

    [string] $GroupTag = "",

    [switch] $DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ── helpers ──────────────────────────────────────────────────────────────────

function Write-Step ([string]$msg) {
    Write-Host "`n==> $msg" -ForegroundColor Cyan
}

function Write-Info ([string]$msg) {
    Write-Host "    $msg"
}

function Write-Warn ([string]$msg) {
    Write-Warning "    $msg"
}

# ── Step 1: Prerequisites ─────────────────────────────────────────────────────

Write-Step "Checking prerequisites"

if (-not (Get-Module -ListAvailable -Name Microsoft.Graph.Authentication)) {
    Write-Warn "Microsoft.Graph.Authentication not found."
    Write-Info "Run:  Install-Module Microsoft.Graph -Scope CurrentUser"
    if (-not $DryRun) {
        throw "Microsoft.Graph.Authentication is required. Install it and re-run."
    }
} else {
    Write-Info "Microsoft.Graph.Authentication: OK"
}

# ── Step 2: List blobs ────────────────────────────────────────────────────────

Write-Step "Listing blobs in container [$ContainerName]"

$baseUrl  = "https://$StorageAccountName.blob.core.windows.net/$ContainerName"
$listUrl  = "$baseUrl`?restype=container&comp=list&$($SasToken.TrimStart('?'))"

try {
    $xmlRaw = Invoke-RestMethod -Method Get -Uri $listUrl -ErrorAction Stop
} catch {
    throw "Failed to list blobs. Check SAS token has Read+List permissions. Details: $($_.Exception.Message)"
}

# Invoke-RestMethod auto-parses XML when Content-Type is application/xml
$blobs = @()
if ($xmlRaw -is [xml]) {
    $blobs = $xmlRaw.EnumerationResults.Blobs.Blob | Where-Object { $_.Name -like "*.csv" }
} else {
    # Fallback: parse raw string
    [xml]$xmlParsed = $xmlRaw
    $blobs = $xmlParsed.EnumerationResults.Blobs.Blob | Where-Object { $_.Name -like "*.csv" }
}

if (-not $blobs -or $blobs.Count -eq 0) {
    throw "No .csv blobs found in container [$ContainerName]. Nothing to import."
}

Write-Info "Found $($blobs.Count) CSV blob(s)."

# ── Step 3: Download CSVs ─────────────────────────────────────────────────────

Write-Step "Downloading CSVs to temp folder"

$tempDir = Join-Path $env:TEMP "DstAutopilotImport"
New-Item -Path $tempDir -ItemType Directory -Force | Out-Null

$downloadedFiles = [System.Collections.Generic.List[string]]::new()

foreach ($blob in $blobs) {
    $blobName   = $blob.Name
    $safeName   = $blobName -replace '[/\\]', '_'   # flatten any path separators
    $destFile   = Join-Path $tempDir $safeName
    $downloadUri = "$baseUrl/$blobName`?$($SasToken.TrimStart('?'))"

    try {
        Invoke-RestMethod -Method Get -Uri $downloadUri -OutFile $destFile -ErrorAction Stop
        $downloadedFiles.Add($destFile)
        Write-Info "Downloaded: $blobName"
    } catch {
        Write-Warn "Failed to download blob [$blobName]: $($_.Exception.Message) — skipping."
    }
}

if ($downloadedFiles.Count -eq 0) {
    throw "No blobs downloaded successfully. Aborting."
}

Write-Info "$($downloadedFiles.Count) file(s) downloaded."

# ── Step 4: Merge and deduplicate ─────────────────────────────────────────────

Write-Step "Merging and deduplicating CSV rows"

$deviceMap   = [System.Collections.Generic.Dictionary[string, pscustomobject]]::new()
$skippedRows = 0

foreach ($file in $downloadedFiles) {
    $rows = Import-Csv -Path $file -Encoding UTF8

    foreach ($row in $rows) {
        $serial = ($row.'Device Serial Number').Trim()
        $hash   = ($row.'Hardware Hash').Trim()

        if ([string]::IsNullOrWhiteSpace($serial)) {
            $skippedRows++
            Write-Warn "Skipping row with empty serial number in: $(Split-Path $file -Leaf)"
            continue
        }
        if ([string]::IsNullOrWhiteSpace($hash) -or $hash.Length -lt 100) {
            $skippedRows++
            Write-Warn "Skipping serial [$serial] — hardware hash missing or too short."
            continue
        }
        if ($deviceMap.ContainsKey($serial)) {
            Write-Warn "Duplicate serial [$serial] — overwriting with latest entry."
        }

        # Apply group tag override if supplied
        if ($GroupTag) { $row.'Group Tag' = $GroupTag }

        $deviceMap[$serial] = $row
    }
}

$devices = @($deviceMap.Values)

Write-Info "Unique valid devices: $($devices.Count)"
if ($skippedRows -gt 0) { Write-Warn "$skippedRows row(s) skipped (invalid data)." }

if ($devices.Count -eq 0) {
    throw "No valid device records after validation. Aborting."
}

if ($DryRun) {
    Write-Host "`n[DRY RUN] Skipping Graph authentication and import." -ForegroundColor Yellow
    Write-Host "[DRY RUN] Devices that would be imported:" -ForegroundColor Yellow
    $devices | Select-Object 'Device Serial Number', 'Group Tag' | Format-Table -AutoSize
    Write-Host "[DRY RUN] Complete. Re-run without -DryRun to perform the actual import." -ForegroundColor Yellow
    exit 0
}

# ── Step 5: Authenticate ──────────────────────────────────────────────────────

Write-Step "Authenticating to [Client] tenant ($DstTenantId)"
Write-Info "A browser window will open for interactive sign-in."
Write-Info "Sign in with an Intune Administrator or Global Administrator account."

Import-Module Microsoft.Graph.Authentication -ErrorAction Stop

Connect-MgGraph `
    -TenantId $DstTenantId `
    -Scopes   "DeviceManagementServiceConfig.ReadWrite.All" `
    -NoWelcome -UseDeviceAuthentication

$ctx = Get-MgContext
Write-Info "Signed in as: $($ctx.Account)  |  Tenant: $($ctx.TenantId)"

if ($ctx.TenantId -ne $DstTenantId) {
    throw "Authenticated tenant [$($ctx.TenantId)] does not match expected DstTenantId [$DstTenantId]. Aborting."
}

# ── Step 6: Bulk import ───────────────────────────────────────────────────────

Write-Step "Importing $($devices.Count) device(s) into Intune Autopilot"

$importEndpoint = "https://graph.microsoft.com/v1.0/deviceManagement/importedWindowsAutopilotDeviceIdentities/import"
$batchSize      = 500
$totalSubmitted = 0

for ($i = 0; $i -lt $devices.Count; $i += $batchSize) {
    $batch = $devices[$i .. [Math]::Min($i + $batchSize - 1, $devices.Count - 1)]

    $body = @{
        importedWindowsAutopilotDeviceIdentities = @(
            $batch | ForEach-Object {
                @{
                    "@odata.type"        = "#microsoft.graph.importedWindowsAutopilotDeviceIdentity"
                    serialNumber         = $_.'Device Serial Number'
                    hardwareIdentifier   = $_.'Hardware Hash'
                    groupTag             = $_.'Group Tag'
                    assignedUserPrincipalName = $_.'Assigned User'
                    state = @{
                        "@odata.type"       = "microsoft.graph.importedWindowsAutopilotDeviceIdentityState"
                        deviceImportStatus  = "pending"
                        deviceRegistrationId = ""
                        deviceErrorCode     = 0
                        deviceErrorName     = ""
                    }
                }
            }
        )
    }

    $json = $body | ConvertTo-Json -Depth 10 -Compress

    try {
        Invoke-MgGraphRequest -Method POST -Uri $importEndpoint -Body $json -ContentType "application/json" | Out-Null
        $totalSubmitted += $batch.Count
        Write-Info "Submitted batch: $($i + 1)–$($i + $batch.Count) of $($devices.Count)"
    } catch {
        Write-Warn "Batch $($i + 1)–$($i + $batch.Count) failed: $($_.Exception.Message)"
    }
}

Write-Info "Total submitted: $totalSubmitted"

# ── Step 7: Poll for completion ───────────────────────────────────────────────

Write-Step "Polling import status (up to 15 minutes)"

$pollUrl    = "https://graph.microsoft.com/v1.0/deviceManagement/importedWindowsAutopilotDeviceIdentities"
$deadline   = (Get-Date).AddMinutes(15)
$termStates = @("complete", "error", "unknown")

do {
    Start-Sleep -Seconds 30
    Write-Info "Checking status at $(Get-Date -Format 'HH:mm:ss') ..."

    $response = Invoke-MgGraphRequest -Method GET -Uri $pollUrl
    $records  = $response.value

    $pending = @($records | Where-Object { $_.state.deviceImportStatus -notin $termStates })
    Write-Info "  Pending: $($pending.Count) / $($records.Count)"

} while ($pending.Count -gt 0 -and (Get-Date) -lt $deadline)

if ($pending.Count -gt 0) {
    Write-Warn "Timed out — $($pending.Count) device(s) still pending. Re-check Intune admin centre manually."
}

# ── Step 8: Report ────────────────────────────────────────────────────────────

Write-Step "Import results"

$completed = @($records | Where-Object { $_.state.deviceImportStatus -eq "complete" })
$errors    = @($records | Where-Object { $_.state.deviceImportStatus -eq "error" })
$still     = @($records | Where-Object { $_.state.deviceImportStatus -notin $termStates })

Write-Host ""
Write-Host "  Submitted : $totalSubmitted" -ForegroundColor White
Write-Host "  Complete  : $($completed.Count)" -ForegroundColor Green
Write-Host "  Error     : $($errors.Count)"    -ForegroundColor $(if ($errors.Count -gt 0) { "Red" } else { "White" })
Write-Host "  Pending   : $($still.Count)"     -ForegroundColor $(if ($still.Count   -gt 0) { "Yellow" } else { "White" })

if ($errors.Count -gt 0) {
    Write-Host "`n  Error details:" -ForegroundColor Red
    $errors | ForEach-Object {
        Write-Host ("    Serial: {0}  |  Code: {1}  |  {2}" -f `
            $_.serialNumber, $_.state.deviceErrorCode, $_.state.deviceErrorName) -ForegroundColor Red
    }
}

# Save report CSV
$reportPath = Join-Path (Get-Location) ("AutopilotImportReport_{0}.csv" -f (Get-Date -Format "yyyyMMdd_HHmmss"))
$records | Select-Object serialNumber, groupTag,
    @{N="Status";   E={ $_.state.deviceImportStatus }},
    @{N="ErrorCode";E={ $_.state.deviceErrorCode }},
    @{N="ErrorName";E={ $_.state.deviceErrorName }} |
    Export-Csv -Path $reportPath -NoTypeInformation -Encoding UTF8

Write-Info "Report saved: $reportPath"

Write-Host "`nNext step: Assign an Autopilot deployment profile in Intune admin centre:" -ForegroundColor Cyan
Write-Host "  Devices -> Windows -> Windows enrollment -> Deployment profiles -> Assign" -ForegroundColor Cyan

# ── Step 9: Cleanup ───────────────────────────────────────────────────────────

Write-Step "Cleaning up temp files"
Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Info "Temp folder removed: $tempDir"

Write-Host "`nDone." -ForegroundColor Green
