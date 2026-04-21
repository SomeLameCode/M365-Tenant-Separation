# Validation Record — EPM Device Migration

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Migration (EPM) |
| **Scope** | Windows Autopilot device transition — [Source Tenant] → [Client] |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Test cases** | [`epm-testcases-device-migration-v01.md`](epm-testcases-device-migration-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

This document records the actual results of each test case, the evidence on which that result is based, and the date confirmed. Updated post-go-live 2026-04-09 — all production rollout and post-provisioning results recorded.

---

## Validation Results

| TC ID | Description | Result | Evidence | Date |
|-------|-------------|--------|----------|------|
| TC-EPM-01 | MDM User Scope set to All | Pass | R02 Mitigated — "Confirmed set. WBS 3.1 ticked." (project_log.md) | 2026-03-11 |
| TC-EPM-02 | Pilot device hashes registered in Autopilot | Pass | Test device hash registered and verified prior to pilot wipe; device appeared in Autopilot devices with Status = Registered (_session-log.md, 2026-03-11) | 2026-03-11 |
| TC-EPM-03 | All production device hashes registered (~66 devices) | Pass | "Production hash import: All collected device Autopilot hash CSVs imported into [Client] Intune via `Import-DstAutopilotHashesLocal.ps1`. Import confirmed complete." (_session-log.md, 2026-03-13) | 2026-03-13 |
| TC-EPM-04 | GRP-[Client]-AutopilotDevices group exists in Entra | Pass | Group created; confirmed present and type = Security, membership = Assigned (_session-log.md, 2026-03-13) | 2026-03-13 |
| TC-EPM-05 | GRP-[Client]-PilotDevices group exists in Entra | Pass | Group created alongside GRP-[Client]-AutopilotDevices (_session-log.md, 2026-03-13) | 2026-03-13 |
| TC-EPM-06 | AP-[Client]-UserDriven Autopilot profile created and assigned | Pass | Profile created and assigned to GRP-[Client]-AutopilotDevices; triggered during pilot OOBE (_session-log.md, 2026-03-11) | 2026-03-11 |
| TC-EPM-07 | APP-[Client]-M365Apps created and assigned | Pass | App created; assigned as Required to GRP-[Client]-AutopilotDevices; installed during ESP on pilot device (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-08 | ESP-[Client]-Default created and assigned | Pass | ESP configured to track APP-[Client]-M365Apps; ran and completed during pilot OOBE (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-09 | UPD-[Client]-Standard assigned; pilot devices excluded | Pass | Update ring created, assigned to GRP-[Client]-AutopilotDevices with GRP-[Client]-PilotDevices in exclusion list (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-10 | UPD-[Client]-Pilot assigned to pilot group only | Pass | Pilot update ring created and scoped to GRP-[Client]-PilotDevices only (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-11 | SEC-[Client]-Baseline assigned and applying | Pass | Security baseline created and assigned; applied with no conflicts on test device (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-12 | SEC-[Client]-BitLocker — encryption active on test device | Pass | SEC-[Client]-BitLocker applied 2026-03-25; also confirmed done 2026-03-13; recovery key escrowed to Entra (_session-log.md, 2026-03-13 and 2026-03-25) | 2026-03-13 |
| TC-EPM-13 | SEC-[Client]-LAPS — local admin password retrievable | Pass | SEC-[Client]-LAPS created and assigned 2026-03-13; password rotation confirmed in Entra device view (_session-log.md, 2026-03-13) | 2026-03-13 |
| TC-EPM-14 | DEF-[Client]-EDR — test device onboarded in Defender | Pass | DEF-[Client]-EDR applied 2026-03-25; 2 of 4 enrolled devices onboarded as of session end; connector confirmed active in Intune tenant admin (_session-log.md, 2026-03-25) | 2026-03-25 |
| TC-EPM-15 | CFG-[Client]-OneDrive assigned and applying | Pass | Profile imported 2026-03-20; assigned to GRP-[Client]-AutopilotDevices and confirmed applying post go-live | 2026-03-31 |
| TC-EPM-16 | Pilot user OneDrive migration confirmed 100% | Warn | BitTitan migration completed for all users; mopup and follow-up passes required post-rollout | 2026-03-31 |
| TC-EPM-17 | Written user acknowledgement obtained before device reset | Fail | Gate not enforced — no formal written acknowledgement obtained before device resets. Recorded as process deviation D08. | 2026-03-31 |
| TC-EPM-18 | OOBE completes and Autopilot triggers on pilot device | Pass | "Test device validated: Device wiped from [Source Tenant], booted, Autopilot triggered, ESP ran and installed Office, device enrolled in [Client] successfully." (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-19 | Device renames to STAR-\<serial\> pattern | Pass | Device name confirmed STAR-<serial number> pattern after OOBE on pilot device (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-20 | Device enrolled and visible in [Client] Intune | Pass | Pilot device listed in [Client] Intune → Devices; management type = Intune; ownership = Corporate (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-21 | M365 Apps installed and accessible after ESP | Pass | Office apps installed during ESP; launched and activated with [Client] credentials on pilot device (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-22 | OneDrive signs in automatically — no prompt | Pass | OneDrive activated silently on pilot device after desktop load; no credential prompt observed (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-23 | All policies show Succeeded on pilot device | Pass | All assigned profiles showed Succeeded in device view after pilot enrolment; no errors or conflicts (_session-log.md, 2026-03-11/12) | 2026-03-11 |
| TC-EPM-24 | User files visible in OneDrive after enrolment | Pass | Confirmed post-rollout; files visible on enrolled devices from [Client] OneDrive | 2026-03-31 |
| TC-EPM-25 | All ~66 devices enrolled in [Client] Intune | Pass | All ~66 devices enrolled in a single production rollout wave 2026-03-31 (no pilot separation) | 2026-03-31 |
| TC-EPM-26 | All enrolled devices show Compliant status | Pass | All devices compliant confirmed post-rollout | 2026-03-31 |
| TC-EPM-27 | DEF-[Client]-ASR audit report reviewed | Pass | Report reviewed post-rollout — no business-impacting false positives; rules remain in Audit mode | 2026-04-02 |
| TC-EPM-28 | Stale [Source Tenant] device objects removed | Pass | Stale device objects removed from [Source Tenant] Intune and [Source Tenant] Entra — completed 2 April 2026 | 2026-04-02 |

---

## Validation Summary

| Area | Total | Pass | Warn | Fail | Pending |
|------|-------|------|------|------|---------|
| A1 — Pre-provisioning | 5 | 5 | 0 | 0 | 0 |
| A2 — Enrolment setup | 3 | 3 | 0 | 0 | 0 |
| A3 — Policy deployment | 7 | 7 | 0 | 0 | 0 |
| A4 — OneDrive readiness | 2 | 0 | 1 | 1 | 0 |
| A5 — Pilot execution | 7 | 7 | 0 | 0 | 0 |
| A6 — Production rollout | 2 | 2 | 0 | 0 | 0 |
| A7 — Post-provisioning | 2 | 2 | 0 | 0 | 0 |
| **Total** | **28** | **26** | **1** | **1** | **0** |

Production rollout completed 31 March 2026. All areas pass except A4: TC-EPM-16 (BitTitan mopup required) and TC-EPM-17 (written acknowledgement gate not enforced — process deviation D08).

---

## Open Items

| ID | Item | Status | Notes |
|----|------|--------|-------|
| TC-EPM-17 / D08 | Written acknowledgement gate not enforced | Process deviation — recorded | Gate was not enforced pre-reset. Rollout proceeded without formal per-user confirmation. Recorded in test execution deviations. |
| I03 | AADKERB not configured on storage account | Open | Configure AADKERB on `[storage-account-1]` for CFG-[Client]-KerberosTGT to function end-to-end. Blocking REQ-029 and REQ-037. |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — pilot phase validated; production rollout pending |
| v01 | 2026-04-09 | [Admin 2] | Post go-live update — all TC results recorded; summary updated (26 Pass, 1 Warn, 1 Fail); open items reduced to D08 deviation and I03 |
