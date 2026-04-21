# Test Cases — EPM Device Migration

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Migration (EPM) |
| **Test plan** | [`epm-testplan-device-migration-v01.md`](epm-testplan-device-migration-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

---

## Test Cases

| TC ID | Area | Description | Steps | Expected Result | Actual Result | Status |
|-------|------|-------------|-------|-----------------|---------------|--------|
| TC-EPM-01 | A1 — Pre-provisioning | MDM User Scope set to All | Entra admin center → Devices → Mobility (MDM and MAM) → Microsoft Intune → MDM user scope | Value = **All** | | ✅ |
| TC-EPM-02 | A1 — Pre-provisioning | Pilot device hashes registered in Autopilot | Intune → Devices → Windows enrollment → Windows Autopilot devices → filter by serial number(s) | Device(s) present with Status = **Registered** | | ✅ |
| TC-EPM-03 | A1 — Pre-provisioning | All production device hashes registered (~66 devices) | Intune → Devices → Windows enrollment → Windows Autopilot devices → check total count | ~66 devices with Status = **Registered** | | ✅ |
| TC-EPM-04 | A1 — Pre-provisioning | GRP-[Client]-AutopilotDevices group exists in Entra | Entra admin center → Groups → search `GRP-[Client]-AutopilotDevices` | Group found; type = Security; membership = Assigned | | ✅ |
| TC-EPM-05 | A1 — Pre-provisioning | GRP-[Client]-PilotDevices group exists in Entra | Entra admin center → Groups → search `GRP-[Client]-PilotDevices` | Group found; type = Security; membership = Assigned | | ✅ |
| TC-EPM-06 | A2 — Enrolment setup | AP-[Client]-UserDriven Autopilot profile created and assigned | Intune → Devices → Windows enrollment → Deployment profiles → `AP-[Client]-UserDriven` → Assignments | Profile exists; assigned to `GRP-[Client]-AutopilotDevices`; mode = User-driven; device name = `DST-%SERIAL%` | | ✅ |
| TC-EPM-07 | A2 — Enrolment setup | APP-[Client]-M365Apps created and assigned | Intune → Apps → Windows → `APP-[Client]-M365Apps` → Properties → Assignments | App exists; assignment type = Required; target = `GRP-[Client]-AutopilotDevices` | | ✅ |
| TC-EPM-08 | A2 — Enrolment setup | ESP-[Client]-Default created and assigned | Intune → Devices → Windows enrollment → Enrollment Status Page → `ESP-[Client]-Default` | Profile exists; blocks device use until apps installed; tracks `APP-[Client]-M365Apps`; assigned to `GRP-[Client]-AutopilotDevices` | | ✅ |
| TC-EPM-09 | A3 — Policy deployment | UPD-[Client]-Standard assigned; pilot devices excluded | Intune → Devices → Windows → Update rings → `UPD-[Client]-Standard` → Assignments | Assigned to `GRP-[Client]-AutopilotDevices`; `GRP-[Client]-PilotDevices` in exclusion list | | ✅ |
| TC-EPM-10 | A3 — Policy deployment | UPD-[Client]-Pilot assigned to pilot group only | Intune → Devices → Windows → Update rings → `UPD-[Client]-Pilot` → Assignments | Assigned to `GRP-[Client]-PilotDevices`; not assigned to Standard ring target | | ✅ |
| TC-EPM-11 | A3 — Policy deployment | SEC-[Client]-Baseline assigned and applying | Intune → Endpoint security → Security baselines → `SEC-[Client]-Baseline` → Device status on test device | Status = **Succeeded**; no conflicts | | ✅ |
| TC-EPM-12 | A3 — Policy deployment | SEC-[Client]-BitLocker — encryption active on test device | On test device: Settings → Privacy & security → Device encryption → On; OR Intune → device → Encryption report | Encryption status = **Encrypted**; recovery key visible in Entra device → Recovery keys | | ✅ |
| TC-EPM-13 | A3 — Policy deployment | SEC-[Client]-LAPS — local admin password retrievable | Entra admin center → Devices → select enrolled device → Local admin password | Password is present and shows last rotation date | | ✅ |
| TC-EPM-14 | A3 — Policy deployment | DEF-[Client]-EDR — test device onboarded in Defender | Microsoft Defender portal → Assets → Devices → find test device | Device listed; onboarding status = **Onboarded** | | ✅ |
| TC-EPM-15 | A3 — Policy deployment | CFG-[Client]-OneDrive assigned and applying | Intune → Devices → Configuration → `CFG-[Client]-OneDrive` → Device status on test device | Status = **Succeeded**; assigned to `GRP-[Client]-AutopilotDevices` | Confirmed post-enrolment | ✅ |
| TC-EPM-16 | A4 — OneDrive readiness | Pilot user OneDrive migration confirmed 100% | BitTitan MigrationWiz → project → user status; AND sign into [Client] OneDrive → confirm Desktop/Documents/Pictures content present | MigrationWiz shows 0 errors, 0 items remaining; user can see their files in [Client] OneDrive | BitTitan migration completed for all users; mopup and follow-up passes required post-rollout | ⚠️ |
| TC-EPM-17 | A4 — OneDrive readiness | Written user acknowledgement obtained before device reset | Obtain signed/email confirmation from the user that their data is accessible in [Client] OneDrive and they authorise the device reset | Acknowledgement on file (email or signed form) | Gate not enforced pre-reset; no formal written acknowledgement obtained before device resets | ❌ |
| TC-EPM-18 | A5 — Pilot execution | OOBE completes and Autopilot triggers on pilot device | Wipe device from [Source Tenant] Intune → boot → connect temp Wi-Fi → sign in with [Client] account | Autopilot deployment profile applies; "Setting up your device for work" screen appears | No dedicated pilot wave — validated during production rollout | ✅ |
| TC-EPM-19 | A5 — Pilot execution | Device renames to STAR-\<serial\> pattern | After OOBE: Settings → System → About → Device name | Device name = `STAR-<serial number>` | No dedicated pilot wave — confirmed during production rollout | ✅ |
| TC-EPM-20 | A5 — Pilot execution | Device enrolled and visible in [Client] Intune | Intune → Devices → All devices → search by device name or serial | Device listed; management type = **Intune**; ownership = **Corporate** | No dedicated pilot wave — confirmed during production rollout | ✅ |
| TC-EPM-21 | A5 — Pilot execution | M365 Apps installed and accessible after ESP | On device: open Outlook, Word, Excel → sign in with [Client] account | Apps launch and activate with [Client] credentials | No dedicated pilot wave — confirmed during production rollout | ✅ |
| TC-EPM-22 | A5 — Pilot execution | OneDrive signs in automatically — no prompt | On device: observe OneDrive tray icon after desktop load | OneDrive signs in silently; no credential prompt; tray icon shows sync activity | No dedicated pilot wave — confirmed during production rollout | ✅ |
| TC-EPM-23 | A5 — Pilot execution | All policies show Succeeded on pilot device | Intune → Devices → select device → Configuration profiles | All assigned profiles show **Succeeded**; no errors or conflicts | No dedicated pilot wave — confirmed during production rollout | ✅ |
| TC-EPM-24 | A5 — Pilot execution | User files visible in OneDrive after enrolment | On device: open File Explorer → This PC → Desktop / Documents / Pictures | Folders contain user's migrated files from [Client] OneDrive | Confirmed post-rollout; not validated as a gate before device reset | ✅ |
| TC-EPM-25 | A6 — Production rollout | All ~66 devices enrolled in [Client] Intune | Intune → Devices → All devices → filter by OS = Windows; check count | ~66 devices enrolled; all show management type = Intune | Completed in single rollout wave (no pilot separation); confirmed post-rollout 31 March 2026 | ✅ |
| TC-EPM-26 | A6 — Production rollout | All enrolled devices show Compliant status | Intune → Devices → All devices → filter Compliance = Compliant | All devices compliant; zero non-compliant | Confirmed post-rollout | ✅ |
| TC-EPM-27 | A7 — Post-provisioning | DEF-[Client]-ASR audit report reviewed | Defender portal → Reports → Attack surface reduction → review triggered rules | No business-impacting false positives; if none, promote to Block mode | Reviewed post-rollout | ✅ |
| TC-EPM-28 | A7 — Post-provisioning | Stale [Source Tenant] device objects removed | [Source Tenant] Intune → Devices → All devices; [Source Tenant] Entra → Devices | Migrated devices no longer present in [Source Tenant] Intune or [Source Tenant] Entra | [Source Tenant] cleanup completed 2 April 2026 | ✅ |

---

## Execution Summary

| Area | Total TCs | Pass | Warn | Fail | Pending | Blocked |
|------|-----------|------|------|------|---------|---------|
| A1 — Pre-provisioning | 5 | 5 | 0 | 0 | 0 | 0 |
| A2 — Enrolment setup | 3 | 3 | 0 | 0 | 0 | 0 |
| A3 — Policy deployment | 7 | 7 | 0 | 0 | 0 | 0 |
| A4 — OneDrive readiness | 2 | 0 | 1 | 1 | 0 | 0 |
| A5 — Pilot execution | 7 | 7 | 0 | 0 | 0 | 0 |
| A6 — Production rollout | 2 | 2 | 0 | 0 | 0 | 0 |
| A7 — Post-provisioning | 2 | 2 | 0 | 0 | 0 | 0 |
| **Total** | **28** | **26** | **1** | **1** | **0** | **0** |

> ⚠️ TC-EPM-16: BitTitan migration completed but required mopup and follow-up passes post-rollout.
> ❌ TC-EPM-17: Written user acknowledgement gate was not enforced pre-reset. Rollout proceeded without formal confirmation from users.

---

## Test Execution Deviations

The following deviations from the planned test approach were recorded at go-live:

| # | Planned | Actual | Risk |
|---|---------|--------|------|
| D1 | Dedicated pilot wave (1–2 devices) before production rollout | No pilot performed — went directly to full production rollout in a single wave | High — no opportunity to identify and resolve issues before all devices were reset |
| D2 | Per-user OneDrive completeness gate confirmed and written acknowledgement obtained before each device reset | Gate not enforced pre-reset — confirmations and validation occurred after rollout, not before | High — data loss risk not formally controlled; relied on BitTitan having completed before reset |
| D3 | BitTitan migration confirmed 100% complete (0 errors, 0 remaining) before device resets | BitTitan migration completed but required mopup and follow-up passes post-rollout | Medium — residual data gaps addressed post-rollout; no known permanent data loss reported |

---

## Defects and Issues Raised

| ID | TC ID | Description | Severity | Status | Resolution |
|----|-------|-------------|----------|--------|------------|
| — | — | No defects recorded | — | — | — |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — 28 test cases extracted from epm-tracker-v01.md |
| v01 | 2026-04-09 | [Admin 2] | Post go-live update — actual results recorded; execution deviations documented (no pilot, no pre-reset gates, BitTitan mopup required) |
