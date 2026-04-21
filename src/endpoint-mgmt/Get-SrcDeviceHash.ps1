<#
.SYNOPSIS
    Collect each managed device's Windows Autopilot hardware hash and upload it
    to a central Azure Blob Storage container, ready for bulk-import into the
    [Client] Intune/Autopilot tenant.

.DESCRIPTION
    Deployment : Intune script policy, [Source Tenant] tenant
    Run context: SYSTEM, once per device (idempotent)

    Step 1 — Idempotency check
        Checks for a marker file at C:\ProgramData\AutopilotHashUpload\uploaded.txt.
        If it exists the script exits cleanly, ensuring it only runs once per device
        even if re-deployed by Intune.

    Step 2 — Collect serial number
        Reads Win32_BIOS.SerialNumber via CIM. Aborts if empty.

    Step 3 — Collect hardware hash
        Queries the MDM WMI bridge (root\cimv2\mdm\dmmap -> MDM_DevDetail_Ext01)
        to retrieve the base64-encoded Autopilot hardware hash. This is the same
        value Microsoft's Get-WindowsAutoPilotInfo uses.

    Step 4 — Build Autopilot CSV
        Formats a two-row CSV with the standard Autopilot import headers
        (Device Serial Number, Windows Product ID, Hardware Hash, Group Tag,
        Assigned User). Only serial and hash are populated; other fields are
        intentionally blank.

    Step 5 — Write temp file
        Saves the CSV to %TEMP%\AutopilotHash_<COMPUTERNAME>_<timestamp>.csv
        using UTF-8 encoding.

    Step 6 — Upload to blob
        HTTP PUTs the CSV to Azure Blob Storage using a pre-signed SAS URL.
        The blob is named <COMPUTERNAME>.csv (one blob per device, overwritten on
        retry). Retries up to 5 times with a quadratic back-off capped at 60 s.

        NOTE: The blob name was simplified from a richer commented-out pattern
        (yyyy/MM/dd/<serial>_<hostname>_<time>.csv). Blobs are silently overwritten
        if the script re-runs before the marker file is created.

    Step 7 — Write marker file
        Creates the marker file recording the upload timestamp and blob name,
        preventing future re-runs.

    Step 8 — Cleanup
        Deletes the temp CSV in the finally block regardless of success or failure.

.NOTES
    Future improvements (do not modify prod without testing):
      1. Remove the hard-coded SAS token — use an Intune script parameter, Key Vault
         reference, or proactive remediation secret. Rotating a burned token requires
         redeploying the script.
      2. Restore richer blob naming — the commented-out pattern prevents silent
         overwrites and makes the container auditable by date.
      3. Include the serial number in the blob name — hostname alone is not guaranteed
         unique across tenants; serial + hostname is safer for deduplication.
      4. Validate the hash length/format before upload — a malformed DeviceHardwareData
         produces a CSV that passes upload but fails Autopilot import silently.
      5. Structured exit codes — distinguish already-uploaded (0), hash collection
         failure (1), upload failure (2) for clearer Intune remediation reporting.
      6. Log to Windows Event Log — gives a persistent audit trail on the device,
         independent of Intune's script output capture.
      7. Guard for SYSTEM context — MDM_DevDetail_Ext01 only returns data as SYSTEM;
         an explicit check surfaces a clear error rather than a cryptic WMI failure.
#>
# =========================
# Intune -> Blob uploader
# =========================

# --- CONFIGURE THESE ---
$StorageAccountName = "[storage-account-name]"
$ContainerName      = "[container-name]"
$SasToken           = "<SAS-TOKEN-REDACTED>"  # generate a new SAS token via the Azure portal; keep the leading '?'

# Optional: marker location to prevent repeat uploads
$MarkerDir  = "$env:ProgramData\AutopilotHashUpload"
$MarkerFile = Join-Path $MarkerDir "uploaded.txt"

# --- Helpers ---
function Get-AutopilotHardwareHash {
    # Uses MDM bridge WMI (works on Win10/11 with MDM/Intune management present)
    $ns = "root\cimv2\mdm\dmmap"
    $cls = "MDM_DevDetail_Ext01"
    $filter = "InstanceID='Ext' AND ParentID='./DevDetail'"

    try {
        $dev = Get-CimInstance -Namespace $ns -ClassName $cls -Filter $filter -ErrorAction Stop
        if (-not $dev.DeviceHardwareData) { throw "DeviceHardwareData is empty." }
        return $dev.DeviceHardwareData  # base64 string (Autopilot hardware hash)
    } catch {
        throw "Failed to read hardware hash from MDM WMI bridge. Details: $($_.Exception.Message)"
    }
}

function Upload-BlobPut {
    param(
        [Parameter(Mandatory)] [string] $Uri,
        [Parameter(Mandatory)] [string] $FilePath,
        [string] $ContentType = "text/csv"
    )

    $headers = @{
        "x-ms-blob-type" = "BlockBlob"
        "x-ms-version"   = "2020-10-02"
    }

    $maxRetries = 5
    for ($i = 1; $i -le $maxRetries; $i++) {
        try {
            Invoke-RestMethod -Method Put -Uri $Uri -InFile $FilePath -Headers $headers -ContentType $ContentType -ErrorAction Stop | Out-Null
            return
        } catch {
            if ($i -eq $maxRetries) { throw }
            Start-Sleep -Seconds ([Math]::Min(60, 2 * $i * $i))  # simple backoff
        }
    }
}

# --- Main ---
try {
    if (Test-Path $MarkerFile) {
        Write-Output "Marker exists ($MarkerFile). Skipping upload."
        exit 0
    }

    $serial = (Get-CimInstance Win32_BIOS).SerialNumber
    if (-not $serial) { throw "Serial number not found." }

    $hash = Get-AutopilotHardwareHash

    # Autopilot import CSV headers commonly used:
    # Device Serial Number,Windows Product ID,Hardware Hash,Group Tag,Assigned User
    $csvHeader = "Device Serial Number,Windows Product ID,Hardware Hash,Group Tag,Assigned User"
    $csvLine   = '"' + ($serial -replace '"','""') + '","","' + ($hash -replace '"','""') + '","",""'
    $csvBody   = $csvHeader + "`r`n" + $csvLine + "`r`n"

    $temp = Join-Path $env:TEMP ("AutopilotHash_{0}_{1}.csv" -f $env:COMPUTERNAME, (Get-Date -Format "yyyyMMdd_HHmmss"))
    [System.IO.File]::WriteAllText($temp, $csvBody, [System.Text.Encoding]::UTF8)

    # Blob name (unique + searchable)
#    $blobName = "{0}/{1}_{2}_{3}.csv" -f `
    $blobName = "{0}.csv" -f `
 #       (Get-Date -Format "yyyy/MM/dd"), `
 #       ($serial -replace '[^\w\-]','_'), `
        ($env:COMPUTERNAME -replace '[^\w\-]','_'), `
       ($env:COMPUTERNAME -replace '[^\w\-]','_')		
 #       (Get-Date -Format "HHmmss")

    $uri = "https://{0}.blob.core.windows.net/{1}/{2}{3}" -f $StorageAccountName, $ContainerName, $blobName, $SasToken

    Upload-BlobPut -Uri $uri -FilePath $temp -ContentType "text/csv"

    New-Item -Path $MarkerDir -ItemType Directory -Force | Out-Null
    Set-Content -Path $MarkerFile -Value ("Uploaded {0} -> {1}" -f (Get-Date), $blobName) -Encoding UTF8

    Write-Output "Uploaded Autopilot hash for serial [$serial] to blob [$blobName]."
    exit 0
}
catch {
    Write-Error $_
    exit 1
}
finally {
    if (Test-Path $temp) { Remove-Item $temp -Force -ErrorAction SilentlyContinue }
}