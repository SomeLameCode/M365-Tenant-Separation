# SOP — [Client] Device Management (Post Go-Live)

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Management (EPM) |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Audience** | IT administrator responsible for ongoing device management |
| **Config reference** | [`epm-config-intune-v01.md`](epm-config-intune-v01.md) |
| **Runbook reference** | [`epm-runbook-autopilot-v01.md`](epm-runbook-autopilot-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

This SOP covers day-to-day and periodic device management operations for [Client] following go-live. It assumes all devices are enrolled in [Client] Intune via Windows Autopilot and all baseline policies are applied.

---

## Quick Reference — Key Objects

| Object | Type | Purpose |
|--------|------|---------|
| `GRP-[Client]-AutopilotDevices` | Entra Security Group | All enrolled devices — primary policy assignment target |
| `GRP-[Client]-PilotDevices` | Entra Security Group | Pilot/test devices — accelerated update ring |
| `AP-[Client]-UserDriven` | Autopilot Profile | Applied during OOBE; names device `STAR-<serial>` |
| `ESP-[Client]-Default` | Enrollment Status Page | Blocks desktop until `APP-[Client]-M365Apps` is installed |
| `APP-[Client]-M365Apps` | App — Required | Microsoft 365 Apps; tracked by ESP |
| `UPD-[Client]-Standard` | Update Ring | Production devices; excludes `GRP-[Client]-PilotDevices` |
| `UPD-[Client]-Pilot` | Update Ring | Pilot devices only; faster deferral |
| `SEC-[Client]-LAPS` | Security Policy | Rotates local admin password; escrowed to Entra |
| `SEC-[Client]-BitLocker` | Security Policy | BitLocker encryption; recovery key escrowed to Entra |
| `DEF-[Client]-EDR` | Defender Policy | Endpoint detection and response; requires Defender-Intune connector |
| `DEF-[Client]-ASR` | Defender Policy | Attack surface reduction — **Audit mode** until review complete |
| `CFG-[Client]-OneDrive` | Config Profile | OneDrive silent sign-in, KFM, Files on Demand |
| `CFG-[Client]-VPN-AzureGateway` | Config Profile | Always On Azure VPN; assigned to All Users |
| `CFG-[Client]-KerberosTGT` | Config Profile | Kerberos TGT for Azure Files (requires AADKERB on storage account) |

---

## 1. New Device Onboarding

Use this procedure for every new device — new hire, hardware replacement, or device refresh.

### 1.1 Pre-steps (before handing device to user)

- [ ] Confirm user account exists in [Client] Entra with M365 Business Premium licence assigned
- [ ] Confirm user's OneDrive is provisioned (`Get-DstOneDriveProvisioningStatus.ps1` or Intune portal)
- [ ] Collect the device hardware hash (serial number) and import into Intune Autopilot:
  - **New device (never enrolled anywhere):** Use `Get-SrcDeviceHash.ps1` deployed via Intune policy on the old device, or collect via PowerShell on the new device before reset
  - **Replacement device:** Run the hash collection script locally before wiping the old device
  - Import via `Import-DstAutopilotHashesLocal.ps1` or directly in Intune → Devices → Windows enrollment → Windows Autopilot devices → Import
- [ ] Add device to `GRP-[Client]-AutopilotDevices` in Entra (if hash was just imported, verify it appears with Status = Registered before adding to the group)
- [ ] If this is a pilot/test device, also add to `GRP-[Client]-PilotDevices`

### 1.2 OOBE enrolment

1. Boot device — it will land on the Windows OOBE screen
2. Select region and keyboard layout
3. Connect to Wi-Fi (internet required for Autopilot to trigger)
4. Sign in with the user's **[Client] work account** (`user@[client-domain]`)
5. Autopilot triggers automatically — device renames to `STAR-<serial>` and begins applying the profile
6. ESP (Enrollment Status Page) runs — M365 Apps install. **Do not skip or close.** Wait for completion.
7. User reaches the desktop

### 1.3 Post-enrolment checks

- [ ] Device appears in Intune → Devices → Windows — Status = **Enrolled**, Management = **Intune**, Ownership = **Corporate**
- [ ] Device name = `STAR-<serial>`
- [ ] Intune → device → Configuration profiles — all profiles show **Succeeded**
- [ ] OneDrive opens automatically and signs in without prompting
- [ ] Azure VPN Client shows the `[client]VPN` connection
- [ ] Sync device from Intune (device → Sync) and re-check policy status after 15 minutes if any show Pending

---

## 2. Device Offboarding (User Departure or Device Retirement)

### 2.1 Confirm data is preserved

Before wiping, confirm whether the user's OneDrive data needs to be retained or transferred. OneDrive content is accessible to Global Admins after the account is disabled.

- [ ] Note the user's OneDrive URL for reference
- [ ] Confirm with the manager or project sponsor whether data should be retained, shared, or deleted

### 2.2 Disable the user account

Entra admin centre → Users → select user → Edit properties → Block sign-in → Yes → Save

This immediately prevents sign-in. The device will lose access at the next policy refresh cycle (typically within 8 hours).

### 2.3 Wipe the device from Intune

Intune → Devices → Windows → select device → **Wipe** → tick **Remove everything** → **Wipe**

> **This is irreversible.** The device will be fully reset. All local data is permanently deleted.

After the wipe completes, the device will restart into OOBE. If the device is being retired (not reassigned), you can leave it at OOBE or power it off.

### 2.4 Remove the device from Entra and Intune

- Intune → Devices → Windows → select device → **Delete** (removes the Intune record)
- Entra admin centre → Devices → select device → **Delete** (removes the Entra device object)
- Remove the device from `GRP-[Client]-AutopilotDevices` and `GRP-[Client]-PilotDevices` if applicable
- Intune → Devices → Windows enrollment → Windows Autopilot devices → delete the device's Autopilot record

### 2.5 Handle the user account

- Remove the user from all groups
- Remove the M365 Business Premium licence assignment (this frees the licence for reassignment)
- Delete or retain the user account per retention policy; if deleting, set a 30-day soft-delete retention window

---

## 3. Retrieving a BitLocker Recovery Key

Use when a device is locked and the user cannot sign in (e.g., after a failed PIN entry, TPM issue, or firmware change).

**Where:** Entra admin centre → Devices → select the device → **Recovery keys** tab

The recovery key is escrowed to Entra automatically when `SEC-[Client]-BitLocker` applies. The key ID displayed on the locked device matches the key stored in Entra.

> If no recovery key appears for a device, check:
> - The device is enrolled (not just Entra joined without Intune)
> - `SEC-[Client]-BitLocker` shows **Succeeded** on the device in Intune
> - The drive was encrypted after the policy was applied (pre-existing BitLocker without escrow will not have a key in Entra)

---

## 4. Retrieving a LAPS Password

Use when you need the local administrator account credentials on a device (e.g., for offline troubleshooting or if the user's account is locked out).

**Where:** Entra admin centre → Devices → select the device → **Local administrator password** tab

The password is rotated automatically by `SEC-[Client]-LAPS` on a schedule. The tab shows the current password and the last rotation date. Once you view the password, LAPS rotates it immediately on the next device check-in.

---

## 5. Compliance Monitoring

### 5.1 Daily check — compliance dashboard

Intune → Devices → Monitor → **Device compliance** (or Devices → Overview for a quick summary)

All enrolled devices should show **Compliant**. Non-compliant devices are flagged with the failing policy. Common causes:
- BitLocker not yet active (device needs to check in or TPM issue — see Section 7)
- Windows Update not applied within the deferral window
- Device offline for an extended period

### 5.2 Weekly check — policy errors

Intune → Devices → Windows → select a sample of devices → Configuration profiles

All profiles should show **Succeeded**. Investigate any showing **Error** or **Conflict**. Conflict usually means two policies are setting the same value differently — the individual policy wins over the Security Baseline for overlapping settings by design.

### 5.3 Monthly check — stale devices

Intune → Devices → All devices → filter by **Last check-in** older than 30 days

Devices that have not checked in for 30+ days may be offline, lost, or decommissioned. Contact the assigned user or manager to confirm status. Delete the Intune and Entra records for confirmed decommissioned devices (see Section 2.4).

---

## 6. Defender and Security Operations

### 6.1 Defender for Endpoint — device onboarding status

Microsoft Defender portal (security.microsoft.com) → Assets → Devices

All enrolled devices should appear with onboarding status = **Onboarded**. If a device is not onboarding after enrolment, confirm:
- `DEF-[Client]-EDR` shows **Succeeded** in Intune device view
- The Defender-Intune connector is active: Intune → Tenant administration → Connectors → Microsoft Defender for Endpoint → Connected

### 6.2 ASR rule review and promotion

`DEF-[Client]-ASR` is deployed in **Audit mode** for all 19 rules. The post-rollout ASR report was reviewed — no business-impacting false positives were identified. Rules remain in Audit mode. Before promoting any rule to Block mode:

1. Defender portal → Reports → **Attack surface reduction**
2. Review triggered rules — look for false positives (legitimate business applications being flagged)
3. Two rules commonly generate false positives in Office/LOB environments:
   - "Block Office applications from creating executable content"
   - "Block Office applications from injecting code into other processes"
4. If false positives are found: either exclude the affected application or keep the rule in Audit mode
5. If no business-impacting false positives: update `DEF-[Client]-ASR` in Intune → change Audit → Block for the affected rule(s)

> **Perform this review after production rollout is complete.** Do not promote rules to Block mode before all devices are enrolled and have been in Audit mode for at least 2 weeks.

### 6.3 Antivirus alerts

Defender portal → Incidents and alerts → Alerts — filter by device or severity

For any High or Critical alert on an enrolled device:
1. Isolate the device if active threat confirmed: Defender portal → device → **Isolate device**
2. Remediate the threat
3. Run a full scan before releasing the device from isolation
4. Document in the RAID log if the incident represents a new risk

---

## 7. Troubleshooting Common Issues

### 7.1 Autopilot profile not found at OOBE

**Symptom:** Device proceeds through OOBE as a personal device (no corporate branding, no "Setting up for work" screen)

**Cause:** Device hash not registered in Autopilot, or device not in `GRP-[Client]-AutopilotDevices`

**Fix:**
1. Confirm the device hash is registered: Intune → Devices → Windows enrollment → Windows Autopilot devices → search by serial
2. If hash is missing: import the hash (requires PowerShell on the device or another device with the same serial)
3. If hash is present but device not in the group: add the device to `GRP-[Client]-AutopilotDevices`
4. Retry: on the OOBE screen, press Shift+F10 to open a command prompt, then run `shutdown /r /t 0` to reboot and retry Autopilot

### 7.2 Device enrolled but policies show Pending or Not Applicable

**Cause:** Group membership not yet replicated, or device has not synced since group add

**Fix:**
1. Intune → device → **Sync** to force an immediate check-in
2. Wait 5–10 minutes for policy evaluation
3. Confirm the device is in the correct Entra group (group membership sync can take up to 15 minutes)

### 7.3 Device enrolled but shows as Not Compliant

**Check:** Intune → device → **Device compliance** → expand the non-compliant policy

Common causes and fixes:
| Non-compliant item | Likely cause | Fix |
|-------------------|--------------|-----|
| BitLocker not enabled | TPM disabled in firmware, or policy not yet applied | Check TPM status in device firmware settings; sync device and wait for `SEC-[Client]-BitLocker` to apply |
| Windows Update pending | Device has not installed a required update | Check Windows Update on device; confirm update rings are assigned correctly |
| Antivirus not reporting | `DEF-[Client]-AV` not yet applied | Sync device; confirm `DEF-[Client]-AV` shows Succeeded in device view |

### 7.4 MDM enrolment did not trigger (device is Entra joined but not in Intune)

**Diagnosis:** Run `dsregcmd /status` on the device. If `MDMUrl` is empty, Intune auto-enrolment did not trigger.

**Cause:** MDM User Scope was not set to **All** at the time of Autopilot provisioning, or the user was not in the scoped group.

**Fix:**
1. Confirm MDM User Scope is **All**: Entra admin centre → Devices → Mobility (MDM and MAM) → Microsoft Intune → MDM user scope = All
2. On the device: Settings → Accounts → Access work or school → disconnect the work account → reconnect (triggers a new enrolment attempt)
3. Alternatively, wipe the device from Entra and re-enrol via Autopilot

### 7.5 ESP fails to complete (stuck on "Installing apps")

**Cause:** Network issue during Office download, or `APP-[Client]-M365Apps` assignment has a problem

**Fix:**
1. Intune → device → **App install status** — check `APP-[Client]-M365Apps`
2. If download failed: retry via Company Portal on the device, or re-enrol the device
3. If the ESP timeout has expired: the user can skip the ESP (click Skip in the bottom-right if available). Apps will continue installing in the background.

### 7.6 VPN does not appear or fails to connect

**Symptom:** Azure VPN Client does not show `[client]VPN`, or connection fails

**Check:** Intune → device → Configuration profiles → `CFG-[Client]-VPN-AzureGateway` → Status

- If **Error 0x87d101f4:** XML format issue in the VPN profile. The VPNv2 CSP wrapper is required — the raw Azure VPN XML cannot be uploaded directly. Refer to [`epm-config-profile-vpn-v01.md`](epm-config-profile-vpn-v01.md) for the correct XML format.
- If **Succeeded** but VPN not visible: check that Azure VPN Client is installed on the device (it should be installed via the ESP or Company Portal)
- If connection fails: confirm the Azure VPN Gateway is running and the user's Entra account has access

---

## 8. Update Ring Management

### 8.1 Normal operation

`UPD-[Client]-Standard` applies to all production devices (excludes `GRP-[Client]-PilotDevices`). Devices in the pilot group receive updates via `UPD-[Client]-Pilot` which has shorter deferral periods.

To check update compliance: Intune → Devices → Monitor → **Windows update rings** → select ring → **Device status**

### 8.2 Pausing updates (emergency)

If a Windows update is causing widespread issues:

Intune → Devices → Windows → Update rings → `UPD-[Client]-Standard` → Properties → Pause feature updates or Pause quality updates → Save

> Only pause for the minimum time necessary. Microsoft limits pauses to 35 days for quality updates and 35 days for feature updates.

### 8.3 Moving a device between update rings

To move a device from Standard to Pilot ring (e.g., for testing):
1. Entra admin centre → Groups → `GRP-[Client]-PilotDevices` → Members → Add the device
2. The device will receive the Pilot ring on next check-in

Pilot ring devices are excluded from the Standard ring via the exclusion group on `UPD-[Client]-Standard` — no manual removal needed.

---

## 9. Periodic Maintenance Checklist

### Monthly

- [ ] Review Intune compliance dashboard — all devices Compliant
- [ ] Check for stale devices (last check-in > 30 days) and remove decommissioned records
- [ ] Review Defender portal → Incidents and alerts for any unresolved items
- [ ] Confirm LAPS rotation has occurred for admin-accessed devices (rotation triggers on password view)
- [ ] Review BitLocker encryption report: Intune → Devices → Monitor → **Encryption report** — all devices Encrypted

### Post-production rollout (one-off)

- [x] Review DEF-[Client]-ASR audit report — completed post-rollout; no business-impacting false positives; rules remain in Audit mode (Section 6.2)
- [x] Remove stale [Source Tenant] device objects from [Source Tenant] Intune and [Source Tenant] Entra — completed 2 April 2026
- [x] Assign `CFG-[Client]-OneDrive` to `GRP-[Client]-AutopilotDevices` — done post go-live (scope creep; initially out of scope)
- [ ] Configure AADKERB on `[storage-account-1]` storage account (I03) to enable Azure file share access
- [ ] `SEC-[Client]-Firewall` — deferred post go-live (too risky without structured testing); create when approved
- [ ] `CFG-[Client]-WiFiCert` — not deployed; alternative Wi-Fi profile used at go-live; cert-based Wi-Fi deferred pending PKI/SCEP confirmation

---

## 10. Escalation

| Issue | First contact | Escalate to |
|-------|--------------|-------------|
| Active malware incident | IT admin — isolate device (Section 6.3) | Microsoft Defender incident response / [Provider] |
| Autopilot cannot be resolved locally | [Provider] support | Microsoft Premier Support |
| Azure VPN Gateway issues | IT admin — check gateway health in Azure portal | [Provider] / Azure support |
| Intune or Entra service outage | Check Microsoft 365 Service Health (admin.microsoft.com) | Microsoft support |
| BitLocker key not escrowed | [Provider] | — |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — post go-live operational SOP for [Client] device management |
| v01 | 2026-04-09 | [Admin 2] | Post go-live update — ASR review confirmed, [Source Tenant] cleanup confirmed, CFG-[Client]-OneDrive confirmed, deferred items (Firewall, WiFiCert) updated |
