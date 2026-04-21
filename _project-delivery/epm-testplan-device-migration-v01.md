# Test Plan — EPM Device Migration

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Migration (EPM) |
| **Scope** | Windows Autopilot device transition — [Source Tenant] → [Client] |
| **Target go-live** | 31 March 2026 |
| **Go-live status** | Completed 31 March 2026 |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Design reference** | [`epm-design-autopilot-v01.md`](epm-design-autopilot-v01.md) |
| **Runbook reference** | [`epm-runbook-autopilot-v01.md`](epm-runbook-autopilot-v01.md) |
| **Config reference** | [`epm-config-intune-v01.md`](epm-config-intune-v01.md) |
| **Test cases** | [`epm-testcases-device-migration-v01.md`](epm-testcases-device-migration-v01.md) |
| **Last updated** | 2026-04-09 |

---

## Scope

### In scope

- [Client] Entra and Intune tenant configuration (groups, Autopilot profile, policies, profiles)
- Hardware hash import and Autopilot device registration
- Pilot device reset and Autopilot OOBE enrolment (1–2 devices)
- Production device reset and Autopilot OOBE enrolment (~66 devices)
- OneDrive auto-sign-in, Known Folder Move readiness, and Files on Demand after enrolment
- Security policy and Defender policy application verification
- Post-enrolment device compliance confirmation

### Out of scope

- Certificate-based Wi-Fi (`CFG-[Client]-WiFiCert`) — deferred pending PKI confirmation
- Known Folder Move activation — deferred / out of scope for this engagement (profile is deployed and ready)
- BitTitan MigrationWiz OneDrive data migration — covered by M365 workstream tracker
- Azure infrastructure (VMs, storage, networking) — covered by AZ workstream

---

## Test Approach

Testing is executed in two waves before production rollout begins.

**Wave 1 — Configuration validation (no device wipe):**
Verify all Intune and Entra objects are created, assigned, and reporting no errors. Performed on any enrolled test device or via the Intune portal. Confirms the tenant is ready before any device reset is authorised.

**Wave 2 — Pilot device transition (1–2 devices):**
Full end-to-end test: wipe a device from [Source Tenant] Intune, execute Autopilot OOBE in [Client], confirm all policies apply, confirm OneDrive activates, confirm device is compliant. Issues found here are resolved before production rollout.

**Production rollout:**
Per-device execution following the same pattern as the pilot. A hard gate (OneDrive migration confirmed + written user acknowledgement) is enforced before each device reset. Post-enrolment validation is performed per device.

---

## Test Areas

| Area | Description | Phase |
|------|-------------|-------|
| A1 — Pre-provisioning | MDM scope, hardware hashes, Entra groups | Phase 0 |
| A2 — Enrolment setup | Autopilot profile, M365 Apps, ESP | Phase 1 |
| A3 — Policy deployment | Update rings, security, Defender, config profiles | Phase 2 |
| A4 — OneDrive readiness | Data migration confirmed, user acknowledgement | Phase 3 |
| A5 — Pilot execution | Device wipe, OOBE, enrolment, post-enrolment checks | Phase 4 |
| A6 — Production rollout | Per-device gate checks, enrolment, validation | Phase 5 |
| A7 — Post-provisioning | Cleanup, compliance review, ASR transition | Phase 6 |

---

## Entry and Exit Criteria

### Phase 0 — Pre-Provisioning

**Entry criteria:** [Client] tenant is provisioned; admin accounts are available.

**Exit criteria:**
- MDM user scope confirmed as `All` in Entra
- All production hardware hashes (~66 devices) registered in [Client] Autopilot
- Both Entra device groups exist (`GRP-[Client]-AutopilotDevices`, `GRP-[Client]-PilotDevices`)

---

### Phase 1 — Enrolment Setup

**Entry criteria:** Phase 0 exit criteria met.

**Exit criteria:**
- `AP-[Client]-UserDriven` Autopilot profile created and assigned to `GRP-[Client]-AutopilotDevices`
- `APP-[Client]-M365Apps` created and assigned as Required to `GRP-[Client]-AutopilotDevices`
- `ESP-[Client]-Default` created and assigned to `GRP-[Client]-AutopilotDevices`

---

### Phase 2 — Policy Deployment

**Entry criteria:** Phase 1 exit criteria met.

**Exit criteria:**
- All ✅ policies in `epm-config-intune-v01.md` are created and assigned
- No policy errors on any enrolled test device (check Intune → Devices → Configuration profiles)
- `CFG-[Client]-OneDrive` profile is assigned to `GRP-[Client]-AutopilotDevices`
- `DEF-[Client]-EDR` connector confirmed active in Intune tenant admin

---

### Phase 3 — OneDrive Data Preparation

**Entry criteria:** BitTitan MigrationWiz OneDrive pre-stage pass completed (M365 workstream).

**Exit criteria (per device — hard gate):**
- OneDrive migration confirmed 100% complete for the user
- Written user acknowledgement obtained (user confirms their data is accessible in [Client] OneDrive)
- No device reset proceeds without both items confirmed

---

### Phase 4 — Pilot Execution

**Entry criteria:** Phases 0–3 exit criteria met; temporary Wi-Fi credentials confirmed with client; at least one IT admin on-site.

**Exit criteria:**
- Pilot device(s) enrolled in [Client] Intune with status Enrolled
- Device name matches `STAR-<serial>` pattern
- All assigned policies show Succeeded in device view
- M365 Apps installed and accessible
- OneDrive signs in automatically (no prompt) and user files are visible
- Device is Compliant in Intune

---

### Phase 5 — Production Rollout

**Entry criteria:** Phase 4 exit criteria met with no unresolved issues; per-device OneDrive gate confirmed.

**Exit criteria:**
- All ~66 devices enrolled in [Client] Intune by 31 March 2026
- All devices show Compliant status in Intune
- No outstanding enrolment failures

---

### Phase 6 — Post-Provisioning

**Entry criteria:** Phase 5 exit criteria met.

**Exit criteria:**
- Stale device objects removed from [Source Tenant] Intune and [Source Tenant] Entra
- `DEF-[Client]-ASR` audit report reviewed; no business-impacting false positives identified
- Intune compliance dashboard shows all devices compliant

---

## Risks

| # | Risk | Mitigation |
|---|------|------------|
| R1 | OneDrive incomplete before device reset — irreversible data loss | Hard gate: OneDrive confirmation + written acknowledgement required per device |
| R2 | MDM User Scope not `All` — devices join Entra but skip Intune auto-enrolment | Confirmed in Phase 0; re-verify if any enrolment failure occurs |
| R3 | Hardware hash not imported before wipe — device orphaned, manual recovery required | Verify hash in Autopilot registry before each device reset |
| R4 | TPM absent or disabled in firmware — BitLocker policy cannot apply | Confirm TPM status on test device before production rollout |
| R5 | `CFG-[Client]-WiFiCert` PKI dependency unresolved — certificate-based Wi-Fi deferred | Temporary Wi-Fi used at OOBE; production Wi-Fi (PSK) used until cert profile is deployed |
| R6 | ASR rules cause application failures if promoted to enforce without review | Deploy in audit mode; review Defender ASR report before switching to enforce |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — extracted from epm-tracker-v01.md |
