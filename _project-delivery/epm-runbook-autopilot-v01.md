# EPM Deployment Runbook — Autopilot & Intune Setup

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Migration (EPM) |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Audience** | Engineer executing the device migration |
| **Config reference** | [`epm-config-intune-v01.md`](epm-config-intune-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

This runbook covers the full device transition from zero to enrolled — from initial Intune setup through production device resets. Work through phases in sequence. The config guide (`epm-config-intune-v01.md`) contains all settings tables and rationale; this runbook tells you what to do and in what order.

---

## Prerequisites (confirm before starting Phase 1)

- [x] [Client] M365 tenant is provisioned and accessible
- [x] Admin account has Global Admin or Intune Admin + Entra Admin roles in [Client]
- [x] MDM user scope is set to **All** — Entra admin center → Mobility (MDM and MAM) → Microsoft Intune → MDM user scope → **All** → Save
- [x] At least one test device hardware hash is registered in Intune (Devices → Windows enrollment → Windows Autopilot devices → Status = `Registered`)
- [x] Temporary Wi-Fi credentials are confirmed with the client (SSID, password, WPA2 PSK — no certificate required)

> **MDM scope is the highest-risk config item.** Without it set to All, devices will not auto-enrol during Autopilot OOBE. Confirm this setting is active before wiping any device.

---

## Phase 1 — Minimum Viable Setup

**Goal:** Everything needed before the first test device reset.
**Estimated duration:** 30–45 minutes.

### Step 1 — Create Entra device groups

Create both groups now; the pilot group is needed for Phase 2 update rings.

| Group | Type | Membership | Purpose |
|-------|------|------------|---------|
| `GRP-[Client]-AutopilotDevices` | Security | Assigned | All enrolled devices — primary assignment target |
| `GRP-[Client]-PilotDevices` | Security | Assigned | Pilot/test devices — accelerated update ring |

**Where:** Entra admin center → Groups → New group

Add test device(s) to `GRP-[Client]-AutopilotDevices` manually after their Autopilot hash is registered. Add 1–2 devices to `GRP-[Client]-PilotDevices` for the pilot phase.

**Status: Done** ✅

---

### Step 2 — Create Autopilot deployment profile

**Where:** Intune → Devices → Windows enrollment → Deployment profiles → Create profile → Windows PC

Profile name: `AP-[Client]-UserDriven` | Assignment: `GRP-[Client]-AutopilotDevices`

For full settings see `epm-config-intune-v01.md` → AP-[Client]-UserDriven.

**Status: Done** ✅

---

### Step 3 — Add Microsoft 365 Apps

**Where:** Intune → Apps → Windows → Add → Microsoft 365 Apps for Windows 10 and later

App name: `APP-[Client]-M365Apps` | Assignment: Required → `GRP-[Client]-AutopilotDevices`

For full settings see `epm-config-intune-v01.md` → APP-[Client]-M365Apps.

**Status: Done** ✅

---

### Step 4 — Create Enrollment Status Page

**Where:** Intune → Devices → Windows enrollment → Enrollment Status Page → Create

Profile name: `ESP-[Client]-Default` | Tracks: `APP-[Client]-M365Apps` | Assignment: `GRP-[Client]-AutopilotDevices`

For full settings see `epm-config-intune-v01.md` → ESP-[Client]-Default.

**Status: Done** ✅

---

### Phase 1 checkpoint

Before proceeding to Phase 2, confirm on a test device:

- [x] Device appears in Intune Autopilot devices with status `Registered`
- [x] `GRP-[Client]-AutopilotDevices` contains the test device
- [x] `AP-[Client]-UserDriven` profile shows assigned to the group
- [x] `APP-[Client]-M365Apps` shows assigned as Required

---

## Phase 2 — Policy Deployment

**Goal:** Deploy all security, Defender, and configuration policies before production rollout.
**Estimated duration:** 2–3 hours (create and assign all policies).
**Order matters:** Apply security baseline first. Layer individual policies on top.

For all settings, values, and rationale see `epm-config-intune-v01.md`.

---

### 2a — Windows Update Rings

**Where:** Intune → Devices → Windows → Update rings for Windows 10 and later → Create

| Policy | Assignment | Status |
|--------|------------|--------|
| `UPD-[Client]-Standard` | `GRP-[Client]-AutopilotDevices` (exclude `GRP-[Client]-PilotDevices`) | Done ✅ |
| `UPD-[Client]-Pilot` | `GRP-[Client]-PilotDevices` only | Done ✅ |

> Exclude pilot devices from `UPD-[Client]-Standard` to avoid duplicate ring assignment.

---

### 2b — Security Policies

**Where:** Intune → Endpoint security

Apply in this order:

| # | Policy | Type | Assignment | Status |
|---|--------|------|------------|--------|
| 1 | `SEC-[Client]-Baseline` | Security baseline (Windows 11 24H2) | `All Devices` | Done ✅ |
| 2 | `SEC-[Client]-BitLocker` | Disk encryption — Settings Catalog | `GRP-[Client]-AutopilotDevices` | Done ✅ |
| 3 | `SEC-[Client]-LAPS` | Local admin password solution | `All Devices` | Done ✅ |
| 4 | `SEC-[Client]-AccountProtect` | Account protection (Credential Guard) | `All Devices` | Done ✅ |
| 5 | `SEC-[Client]-WHfB` | Account protection (Windows Hello) | `All Devices` | Done ✅ |
| 6 | `SEC-[Client]-Firewall` | Firewall — Settings Catalog | `GRP-[Client]-AutopilotDevices` | Not deployed ❌ |

> **Baseline override:** Min Device Password Length is set to 8 (default is higher). See config guide for full override table.
>
> **BitLocker note:** TPM must be present and enabled in device firmware. Confirm on test device before rolling out. Recovery keys are escrowed to Entra ID automatically.
>
> **SEC-[Client]-Firewall** was not deployed post go-live — deferred due to risk of disruption without structured testing. Settings remain in the config guide if needed in future.

---

### 2c — Microsoft Defender

**Where:** Intune → Endpoint security

| # | Policy | Type | Assignment | Status |
|---|--------|------|------------|--------|
| 1 | `DEF-[Client]-EDR` | Endpoint detection & response | `All Devices` | Done ✅ |
| 2 | `DEF-[Client]-AV` | Antivirus | `All Devices` | Done ✅ |
| 3 | `DEF-[Client]-ASR` | Attack surface reduction | `All Devices` | Done ✅ |

> **EDR prerequisite (once-off):** Connect Microsoft Defender for Endpoint to Intune before creating the EDR policy. Defender portal → Settings → Endpoints → Advanced features → Microsoft Intune connection → On. Confirm in Intune → Tenant administration → Connectors → Microsoft Defender for Endpoint → Connected.
>
> **ASR rules are in Audit mode.** Review the ASR report in Defender portal → Reports → Attack surface reduction before switching any rule to Block. Two rules commonly generate false positives — see config guide for details.

---

### 2d — Configuration Profiles

**Where:** Intune → Devices → Configuration → Create

| Policy | Type | Assignment | Status |
|--------|------|------------|--------|
| `CFG-[Client]-KerberosTGT` | Custom OMA-URI | `All Devices` | Done ✅ |
| `CFG-[Client]-OneDrive` | Settings Catalog | `GRP-[Client]-AutopilotDevices` | Done ✅ (scope creep — initially out of scope; assigned and applied post go-live) |
| `CFG-[Client]-VPN-AzureGateway` | Custom OMA-URI (VPNv2 CSP) | `All Users` | Done ✅ |
| `CFG-[Client]-WinUpdate` | Delivery Optimisation | `All Devices` | Done ✅ |
| `CFG-[Client]-DeviceRestrict` | Device restrictions | `GRP-[Client]-AutopilotDevices` | Done ✅ |
| `CFG-[Client]-WiFiCert` | Wi-Fi | `GRP-[Client]-AutopilotDevices` | Not deployed — alternative Wi-Fi profile implemented instead |

> **CFG-[Client]-OneDrive:** Profile assigned to `GRP-[Client]-AutopilotDevices` and confirmed applying post go-live. See [`epm-config-profile-onedrive-v01.md`](epm-config-profile-onedrive-v01.md) for settings reference.
>
> **CFG-[Client]-VPN-AzureGateway:** Intune requires the VPNv2 CSP wrapper XML — the raw Azure export cannot be uploaded directly. See [`epm-config-profile-vpn-v01.md`](epm-config-profile-vpn-v01.md) for full XML and deployment steps.
>
> **CFG-[Client]-WiFiCert** was not deployed — an alternative Wi-Fi profile was implemented at go-live instead. Certificate-based Wi-Fi remains deferred pending PKI/SCEP confirmation.

---

### Phase 2 checkpoint

Before proceeding to Phase 3:

- [x] All ✅ policies above show assigned in Intune
- [x] Test device check-in (Intune → Devices → select device → Sync) — confirm no policy errors
- [x] Defender portal shows test device onboarded under EDR
- [x] `CFG-[Client]-OneDrive` is assigned to `GRP-[Client]-AutopilotDevices`

---

## Phase 3 — Device Reset and Enrolment

**Goal:** Wipe and re-enrol devices from [Source Tenant] into [Client] via Autopilot OOBE.
**Estimated duration:** 60–90 minutes per batch (device OOBE + ESP + policy application).

> **This phase is irreversible.** Once a device is wiped from [Source Tenant] Intune, the [Source Tenant]-side Intune MDM record, local user profile, and all locally-stored data are gone. Confirm OneDrive sync is complete on each device before wiping.

### Pre-device checklist (repeat for each device)

- [x] Confirm user's OneDrive is fully synced on this device (OneDrive tray icon = green tick, no pending uploads)
- [x] Note the device serial number (needed to find it in Autopilot after reset)
- [x] Confirm device hardware hash is registered in [Client] Intune Autopilot devices
- [x] Add device to `GRP-[Client]-AutopilotDevices` in Entra (if not already a member)
- [x] Have temporary Wi-Fi SSID and password available

### Wipe from [Source Tenant] Intune

1. Sign in to [Source Tenant] Intune admin center with a [Source Tenant] admin account
2. Devices → Windows → select the target device
3. **Wipe** → tick **Remove everything** → **Wipe**
4. Wait for wipe confirmation — device will restart into OOBE

> **Rollback note:** There is no rollback once the wipe is confirmed. If the Autopilot enrolment fails after wipe, the device must be manually re-enrolled using the bootstrap procedure or reimaged. Ensure at least one IT admin is available on-site during the first batch.

### OOBE and Autopilot enrolment

1. Boot device — it will land on the Windows OOBE screen
2. Select region and keyboard layout
3. Connect to temporary Wi-Fi (Autopilot requires internet at this stage — no internet = no Autopilot trigger)
4. Sign in with the user's **[Client] work account** (`user@[client-domain]` or `@[destination-tenant].onmicrosoft.com`)
5. Autopilot triggers automatically — device renames to `STAR-<serial>` and begins applying the profile
6. ESP (Enrollment Status Page) runs — Office installs. **Do not skip or close** — wait for completion
7. User reaches the desktop

### Post-enrolment verification

- [x] Device appears in [Client] Intune → Devices → Windows with status **Enrolled**
- [x] Device name matches `STAR-<serial>` pattern
- [x] Policies show **Succeeded** under device → Configuration profiles
- [x] `APP-[Client]-M365Apps` shows **Installed** under device → Apps
- [x] OneDrive opens automatically and signs in without prompting
- [x] Connect to production Wi-Fi and confirm internet access
- [x] Confirm Azure VPN Client shows the `[client]VPN` connection

---

## Phase 4 — Pending / Deferred

| Item | Status | Notes |
|------|--------|-------|
| `SEC-[Client]-Firewall` | Not deployed ❌ | Deferred post go-live — too risky without structured testing. Settings remain in config guide if needed in future. |
| `CFG-[Client]-WiFiCert` | Not deployed — alternative used | Cert-based Wi-Fi (PKI/SCEP) not implemented. An alternative Wi-Fi profile was deployed at go-live. Certificate-based Wi-Fi remains deferred. |
| KFM activation | Deferred / out of scope | `CFG-[Client]-OneDrive` is assigned — KFM activates automatically once profile is applied. Deferred by client decision. |

---

## Phase 5 — Post-Provisioning

Run after production rollout is complete.

- [x] Assign `CFG-[Client]-OneDrive` to `GRP-[Client]-AutopilotDevices` in Intune portal (done post go-live)
- [x] Review Intune compliance dashboard — confirm all devices show **Compliant** (Intune → Devices → Monitor → Device compliance)
- [x] Review `DEF-[Client]-ASR` audit report — no business-impacting false positives identified; rules remain in Audit mode
- [x] Remove stale device objects from [Source Tenant] Intune — completed 2 April 2026
- [x] Remove stale device objects from [Source Tenant] Entra — completed 2 April 2026
- [ ] Certificate-based Wi-Fi (`CFG-[Client]-WiFiCert`) — deferred; alternative Wi-Fi profile used at go-live; cert-based implementation pending PKI/SCEP confirmation

---

## Risks

| # | Risk | Mitigation | Status |
|---|------|------------|--------|
| R1 | OneDrive incomplete before device reset — irreversible data loss | Hard gate: per-device OneDrive confirmation + written user acknowledgement required before each wipe | ❌ Gate not enforced — no written acknowledgement obtained before device resets; rollout proceeded without formal per-user confirmation |
| R2 | MDM User Scope not `All` — Entra join succeeds but Intune auto-enrolment skipped | Confirmed set (2026-03-11); re-verify if any enrolment failure occurs (`dsregcmd /status` — `MDMUrl` must be populated) | ✅ Mitigated |
| R3 | Hardware hash not imported before wipe — device orphaned, manual recovery required | Verify hash present in Autopilot registry (Status = Registered) before each device reset | ✅ Completed — all hashes verified before rollout |
| R4 | TPM absent or disabled in firmware — BitLocker policy cannot apply | Confirmed on pilot device; check TPM status in firmware if BitLocker fails on any production device | ✅ Confirmed on pilot |
| R5 | `CFG-[Client]-WiFiCert` PKI dependency unresolved — certificate-based Wi-Fi deferred | Temporary Wi-Fi used at OOBE; alternative Wi-Fi profile deployed at go-live; cert-based profile deferred | ⚠️ Deferred |
| R6 | ASR rules cause application failures if promoted to enforce without review | Deployed in Audit mode (all 19 rules); review Defender ASR report before switching any rule to Block | ✅ Reviewed post-rollout — no business-impacting false positives; rules remain in Audit mode |

---

## Rollback Notes

| Scenario | Recovery |
|----------|----------|
| Autopilot profile not found at OOBE | Confirm device hash is registered and device is in `GRP-[Client]-AutopilotDevices`; retry via Settings → Update & Security → Windows Update → Check for updates |
| ESP fails to complete | Check Intune → device → App install status. Common cause: network issue during Office download. Retry via Company Portal or re-enrol |
| Policy conflict reported in Intune | Check Intune → device → Configuration profiles for the conflicting policy. The Security Baseline and individual security policies can conflict if the same setting appears in both; the individual policy wins by design |
| Device enrolled in wrong tenant | Wipe the device again (this time from [Client] Intune) and re-enrol. Confirm the correct tenant credentials are used at OOBE sign-in |

---

## Related Documents

| Document | Purpose |
|----------|---------|
| [`epm-config-intune-v01.md`](epm-config-intune-v01.md) | Full settings tables and rationale for every policy and profile |
| [`epm-config-profile-onedrive-v01.md`](epm-config-profile-onedrive-v01.md) | OneDrive profile config — assignment steps and verification |
| [`epm-config-profile-vpn-v01.md`](epm-config-profile-vpn-v01.md) | VPN profile config — full XML, deployment steps, troubleshooting |
| [`epm-ref-script-devicehash-v01.md`](epm-ref-script-devicehash-v01.md) | Get-SrcDeviceHash.ps1 — collects and uploads hardware hashes |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version |
| v01 | 2026-04-09 | [Admin 2] | Post go-live update — actual status recorded for all policies and risks; SEC-[Client]-Firewall and CFG-[Client]-WiFiCert deferred items updated; CFG-[Client]-DeviceRestrict confirmed done; CFG-[Client]-OneDrive noted as scope creep; risk outcomes and Phase 5 completions confirmed |
