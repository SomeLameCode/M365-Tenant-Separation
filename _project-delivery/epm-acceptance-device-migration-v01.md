# Acceptance Criteria — EPM Device Migration

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Migration (EPM) |
| **Scope** | Windows Autopilot device transition — [Source Tenant] → [Client] |
| **SOW reference** | [Provider] SOW Section 5.4 — Acceptance Criteria (23 Feb 2026) |
| **Requirements register** | [`requirements.md`](../_project-management/requirements.md) |
| **Validation record** | [`epm-validation-device-migration-v01.md`](epm-validation-device-migration-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

This document records the SOW acceptance criteria that the EPM workstream is responsible for or contributes to, the EPM deliverable that satisfies each criterion, and the current status. Customer sign-off against these criteria is required before the engagement is considered complete.

---

## Acceptance Criteria

### Device Enrollment and Configuration

| REQ ID | Acceptance Criterion | EPM Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-003 | User accounts created with correct UPN format and licensing applied | 63 accounts created via `Import-DstUsers.ps1`; M365 Business Premium assigned via group membership | Done | 3 users departed post-headcount; 63 in scope |
| — | All in-scope devices enrolled in [Client] Intune via Autopilot | ~66 devices reset and enrolled via `AP-[Client]-UserDriven`; device name pattern `STAR-<serial>` | Done | Completed 31 March 2026 in a single rollout wave (no pilot separation — see test execution deviations) |
| — | All enrolled devices show Compliant status in Intune | All assigned policies apply without errors; compliance policy returns Compliant | Done | Confirmed post-rollout — all devices compliant |
| — | All assigned Intune policies show Succeeded on enrolled devices | `SEC-[Client]-Baseline`, `SEC-[Client]-BitLocker`, `SEC-[Client]-LAPS`, `SEC-[Client]-AccountProtect`, `SEC-[Client]-WHfB`, `DEF-[Client]-EDR`, `DEF-[Client]-AV`, `DEF-[Client]-ASR`, `CFG-[Client]-OneDrive`, `CFG-[Client]-VPN-AzureGateway`, `CFG-[Client]-KerberosTGT`, `CFG-[Client]-WinUpdate`, `CFG-[Client]-DeviceRestrict` | Done | All policies applied and confirmed post-rollout |

---

### OneDrive Access

| REQ ID | Acceptance Criterion | EPM Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-011 | Users can access their OneDrive from a test endpoint post-cutover | Per-device hard gate: OneDrive migration confirmed 100% complete (MigrationWiz) + written user acknowledgement before each device reset; `CFG-[Client]-OneDrive` profile (KFM, silent sign-in, Files on Demand) assigned to enrolled devices | Done with deviation | `CFG-[Client]-OneDrive` assigned and confirmed post go-live. BitTitan migration completed (mopup required post-rollout). Written acknowledgement gate was NOT enforced — a formal process deviation (D08). |
| REQ-035 | Users can access Teams, SharePoint, and OneDrive as applicable | M365 Apps installed via ESP (`APP-[Client]-M365Apps`); OneDrive profile auto-signs-in on enrolled devices | Done | OneDrive silent sign-in confirmed on enrolled devices. SharePoint and Teams: M365 workstream outcome. |

---

### ERP Access via VPN

| REQ ID | Acceptance Criterion | EPM Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-024 | Users can successfully authenticate to the ERP environment via designated access method | `CFG-[Client]-VPN-AzureGateway` — Always On Azure VPN Gateway profile; VPNv2 CSP format; Entra ID auth; TrustedNetworkDetection; deployed to All Users | Open | VPN profile deployed and error-free (I16 resolved 2026-03-20). ERP V2V migration not yet complete — VPN connectivity cannot be end-to-end validated until ERP servers are live in Azure |
| REQ-036 | Users can access the ERP system (login only; functional checks are customer responsibility) | VPN profile active on enrolled devices; routing from enrolled devices to Azure ERP subnet confirmed via `CFG-[Client]-VPN-AzureGateway` | Open | ERP V2V migration pending; VPN tunnel endpoint is ready on device side |

---

### Azure File Share Access

| REQ ID | Acceptance Criterion | EPM Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-029 | Test accounts can access the Azure file share from a test endpoint | `CFG-[Client]-KerberosTGT` — custom OMA-URI profile configured for Kerberos TGT acquisition against Azure Files; deployed to All Devices | Open | **Blocker (I03):** AADKERB not yet configured on storage account `[storage-account-1]`. Profile is deployed to devices but TGT acquisition will fail until AADKERB is enabled on the storage account |
| REQ-037 | Users can access Azure file shares | `CFG-[Client]-KerberosTGT` profile applied to all enrolled devices | Open | Depends on I03 resolution (AADKERB on `[storage-account-1]`) and file migration completion |

---

### Documentation

| REQ ID | Acceptance Criterion | EPM Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-039 | Migration Design Document updated with all as-built changes | `epm-design-autopilot-v01.md` — final Autopilot design; `epm-config-intune-v01.md` — all policies as deployed with settings and rationale | Done | Final as-built pass completed 2026-04-09 |
| REQ-040 | As-built documentation covering device migration outcomes delivered | `epm-config-intune-v01.md`, `epm-config-profile-vpn-v01.md`, `epm-config-profile-onedrive-v01.md`, `epm-runbook-autopilot-v01.md`, `epm-validation-device-migration-v01.md` | Done | Finalised 2026-04-09 post-rollout |

---

### Handover and Sign-Off

| REQ ID | Acceptance Criterion | EPM Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-041 | All high and critical issues resolved, or agreed workaround in place | Open EPM issues: I03 (AADKERB); D08 (written acknowledgement gate not enforced — process deviation recorded) | Open | I03 (AADKERB) pending resolution. D08 is a recorded deviation — gate was not enforced pre-reset |
| REQ-042 | Customer validates systems operational and signs off formally | All EPM acceptance criteria above met; customer confirms devices operational, VPN accessible, file shares accessible | Open | Pending customer formal sign-off |

---

## Outstanding Actions Before Sign-Off

| # | Action | Owner | Status |
|---|--------|-------|--------|
| 1 | Assign `CFG-[Client]-OneDrive` to `GRP-[Client]-AutopilotDevices` in Intune portal | [Provider] | Done ✅ (post go-live) |
| 2 | Complete production device rollout (~66 devices) via Autopilot | [Provider] + Customer | Done ✅ (31 March 2026 — single wave, no pilot separation) |
| 3 | Configure AADKERB on `[storage-account-1]` storage account | [Provider] | Open — I03 pending |
| 4 | Obtain per-device written acknowledgements (D08) | [Provider] + Customer | Not done ❌ — gate not enforced; recorded as process deviation |
| 5 | Validate ERP access via VPN after ERP V2V migration completes | [Provider] | Pending ERP workstream completion |
| 6 | Final as-built pass on EPM design and config docs | [Provider] | Done ✅ (2026-04-09) |
| 7 | Review DEF-[Client]-ASR Defender audit report; confirm no false positives before promoting to Block | [Provider] | Done ✅ — no false positives; rules remain in Audit mode |

---

## Sign-Off

| Role | Name | Signature | Date |
|------|------|-----------|------|
| Project Manager — [Provider] | | | |
| Technical Lead — [Provider] | | | |
| Authorised Representative — [Client] | | | |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — EPM acceptance criteria mapped from requirements.md; pilot complete; production rollout pending |
| v01 | 2026-04-09 | [Admin 2] | Post go-live update — production rollout confirmed; status updated per actual outcomes; deviations (D08, no pilot) recorded; outstanding items (I03, ERP, sign-off) carried forward |
