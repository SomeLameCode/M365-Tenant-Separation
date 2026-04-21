# Get-SrcDeviceHash.ps1 — Synopsis

**Deployment:** Intune script policy, [Source Tenant] tenant
**Run context:** SYSTEM, once per device (idempotent)
**Purpose:** Collect each managed device's Windows Autopilot hardware hash and upload it to a central Azure Blob Storage container, ready for bulk-import into the [Client] Intune/Autopilot tenant.

---

## What it does (step by step)

| Step | Detail |
|------|--------|
| **1. Idempotency check** | Checks for a marker file at `C:\ProgramData\AutopilotHashUpload\uploaded.txt`. If it exists, the script exits cleanly — ensuring it only runs once per device, even if re-deployed by Intune. |
| **2. Collect serial number** | Reads `Win32_BIOS.SerialNumber` via CIM. Aborts if empty. |
| **3. Collect hardware hash** | Queries the MDM WMI bridge (`root\cimv2\mdm\dmmap` → `MDM_DevDetail_Ext01`) to retrieve the base64-encoded Autopilot hardware hash. This is the same value Microsoft's `Get-WindowsAutoPilotInfo` uses. |
| **4. Build Autopilot CSV** | Formats a two-row CSV with the standard Autopilot import headers (`Device Serial Number`, `Windows Product ID`, `Hardware Hash`, `Group Tag`, `Assigned User`). Only serial and hash are populated; the other fields are intentionally blank. |
| **5. Write temp file** | Saves the CSV to `%TEMP%\AutopilotHash_<COMPUTERNAME>_<timestamp>.csv` using UTF-8 encoding. |
| **6. Upload to blob** | HTTP PUTs the CSV to Azure Blob Storage using a pre-signed SAS URL. The blob is named `<COMPUTERNAME>.csv` (one blob per device, overwritten on retry). Retries up to 5 times with a quadratic back-off (capped at 60 s). |
| **7. Write marker file** | Creates the marker file recording the upload timestamp and blob name, preventing future re-runs. |
| **8. Cleanup** | Deletes the temp CSV in the `finally` block regardless of success or failure. |

---

## Blob naming note

The blob name is currently `{COMPUTERNAME}.csv` — the format string has a commented-out, more descriptive pattern that included a date-folder structure, serial number, and timestamp suffix. This was simplified, so blobs are silently overwritten if the script re-runs before the marker file is created (e.g., a race condition on first deployment).

---

## Suggested improvements for a future iteration

1. **Remove the hard-coded SAS token** — store it as an Intune proactive remediation secret, a Key Vault reference, or at minimum an Intune script parameter. Rotating a burned token requires redeploying the script.

2. **Restore richer blob naming** — the commented-out pattern (`yyyy/MM/dd/<serial>_<hostname>_<time>.csv`) prevents silent overwrites and makes the container auditable by date. Consider re-enabling it.

3. **Include the serial number in the blob name** — hostname alone is not guaranteed unique across tenants; serial + hostname is safer for deduplication.

4. **Validate the hash length/format** before upload — a malformed `DeviceHardwareData` will produce a CSV that passes the upload but fails Autopilot import silently.

5. **Structured exit codes** — distinguish "already uploaded" (0), "hash collection failure" (1), "upload failure" (2) so Intune remediation reports can surface the root cause without log diving.

6. **Log to Windows Event Log** — `Write-EventLog` or `New-WinEvent` gives a persistent audit trail on the device, independent of Intune's script output capture.

7. **Test for SYSTEM context** — the MDM WMI bridge (`MDM_DevDetail_Ext01`) only returns data when queried as SYSTEM. A guard at the top (`[System.Security.Principal.WindowsIdentity]::GetCurrent()`) would surface a clear error rather than a cryptic WMI failure if context is wrong.
