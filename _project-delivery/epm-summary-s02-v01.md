# Summary — EPM Device Migration Design (Session 2)

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Migration (EPM) |
| **Purpose** | Quick-reference condensed view of the EPM design — key decisions, constraints, risks, and technical caveats |
| **Full design** | [`epm-design-autopilot-v01.md`](epm-design-autopilot-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

---

## 1. Scope and Context

- **~63 users** migrating from [Source Tenant] Kwikform Microsoft 365 tenant to a new, independent **[Client] Microsoft 365 tenant** (cloud-only).
- Migration covers **user profile data only** — OneDrive for Business ([Source Tenant]) → OneDrive for Business ([Client]).
- **Client responsibility boundary (critical):** The client must move any on-premises data (roaming profiles, file server content, Desktop/Documents) into [Source Tenant] OneDrive **before** migration commences. Only data present in [Source Tenant] OneDrive at migration time is in scope for BitTitan to transfer.
- **Local device data will not be preserved** through the Autopilot device reset. OneDrive for Business is the **sole mechanism for user data continuity**. Data not in [Source Tenant] OneDrive before device reset commences will be permanently lost.
- Devices transition from [Source Tenant] Hybrid AD/Entra joined → **Microsoft Entra Joined + Intune-managed** via **Windows Autopilot** ([Client]).

---

## 2. Migration Tool and Strategy

- **BitTitan MigrationWiz** selected as the migration engine (SaaS, OneDrive-to-OneDrive). It is the **sole mechanism for user data preservation** in this solution.
  - Alternatives considered: Native M365 cross-tenant scripts; manual file copy — both rejected due to higher risk and lack of per-user reporting/retry capability.
- **Two-pass migration strategy:**
  - **Pre-Stage pass** — bulk data migrated ahead of cutover window to minimise cutover duration.
  - **Full Migration pass** — executed at cutover to capture any items added or modified since the Pre-Stage pass.
- In an OneDrive-to-OneDrive (tenant-to-tenant) migration, MigrationWiz delta passes capture items added or modified in the source since the previous pass. Users may continue working in [Source Tenant] OneDrive during the Pre-Stage period.
- **A per-user validation of OneDrive migration completeness must be confirmed and recorded before any device is approved to enter the Autopilot reset process.** This is a hard gate.
- MigrationWiz requires **admin consent and delegated permissions** on both source ([Source Tenant]) and destination ([Client]) tenants.
- Preserves file names, timestamps, and folder hierarchy where possible.

---

## 3. Device Transition Model

- **Windows Autopilot** is the device transition method — selected per client requirement that local device data is not to be preserved. Provides a clean, automated, and repeatable provisioning experience with full Intune management from first boot.
- **Full device reset:** Autopilot performs a complete device wipe. Local user profile data (Desktop, Documents, Downloads, roaming profile content) is permanently deleted. There is no recovery path.
- **Autopilot process flow:**
  1. Pre-provisioning requirements verified (P1–P6 — see design doc)
  2. Device reset initiated (full wipe via Autopilot)
  3. Device boots into Autopilot OOBE; Autopilot profile applied
  4. Device joins [Client] Entra ID; user authenticates with [Client] credentials + MFA
  5. Intune auto-enrolment triggered automatically (subject to MDM User Scope pre-condition — see Section 4)
  6. OneDrive sync client initiates sync of previously migrated [Client] OneDrive content
- **Hard prerequisites before any device reset:**
  - BitTitan OneDrive migration completed and validated for the user
  - User has acknowledged in writing that local device data will not be preserved
  - Hardware hash (HID) exported and imported into [Client] Autopilot registry
  - Autopilot deployment profile assigned to device or device group
  - MDM User Scope confirmed as **All** in [Client] Intune/Entra admin centre
  - M365 Business Premium licence assigned to user in [Client] tenant
- Device objects are created during Autopilot provisioning; no pre-existing device record is required.

---

## 4. Critical Pre-Condition: MDM User Scope

> **This is the single highest-risk configuration item in the design.**

- Microsoft Entra join and Intune auto-enrolment are **two separate operations.**
- If **MDM User Scope** is not set to `All` in the [Client] Entra admin centre **before** any Autopilot provisioning begins:
  - The device will complete Autopilot provisioning and Entra join successfully — but will **not** auto-enrol into Intune.
  - Result: unmanaged device — no compliance policies, no OneDrive sync enforcement.
  - Manual remediation required (Settings → Accounts → Access work or school).
- **Setting location:** Microsoft Entra admin centre → Devices → Mobility (MDM and MAM) → Microsoft Intune → MDM User Scope = `All`.
- **Verification:** Run `dsregcmd /status` post-provisioning — `MDMUrl` must be populated. Empty = MDM did not trigger.
- **Licence requirement:** Intune licence must be assigned to the user (included in M365 Business Premium).
- **Responsibility:** [Client] / [Provider] — must be confirmed **before** any Autopilot device reset activity.
- **Note:** Group Policy is **not supported** on Entra joined devices. Intune is the sole management plane.

---

## 5. Out of Scope (Design Phase Exclusions)

- **OneDrive folder redirection / Known Folder Move (KFM)** — explicitly deferred. `CFG-[Client]-OneDrive` profile is deployed and ready; KFM activates once assigned.
- Migration of non-user datasets (legacy archives, PSTs) unless explicitly approved.
- Recovery of local device data not uploaded to [Source Tenant] OneDrive prior to device reset.
- No non-production/staging environment — MigrationWiz operates directly against both production tenants.

---

## 6. Identity and Security Architecture

- **Entra ID** is the cloud-only authoritative identity provider for [Client] — no on-premises AD dependency.
- **MFA enforced** at Autopilot OOBE (Entra join) and post-cutover M365 access.
- **Windows Hello for Business** — new PIN/keys registered against Entra ID post-provisioning.
- **OneDrive sharing posture:** Internal-only by default; external sharing by exception and approval.
- Least-privilege RBAC across administrative functions.
- **Personal OneDrive accounts blocked** on managed devices.

---

## 7. Environments and Infrastructure

- **Production-only** — no dev/test environment. All validation via pilot users in production tenants.
- **Primary Azure region:** Australia East for adjacent services.
- Monitoring: M365 admin centre + OneDrive admin reports for sync/migration health; MigrationWiz dashboards for per-user error review and retry.

---

## 8. Constraints

| ID | Constraint | Implication |
|----|------------|-------------|
| C1 | Variable endpoint bandwidth (remote users) | Extended migration duration; additional passes may be required |
| C2 | No prior OneDrive usage by end users | Initial provisioning, sync, and user education required |
| C3 | Limited cutover windows available | Out-of-hours scheduling likely required |
| C4 | Accelerated delivery timeline | Limited opportunity for detailed endpoint readiness — increases risk of data loss at device reset |
| C5 | Windows Autopilot — local data not preserved | Full device wipe; all data must be in [Source Tenant] OneDrive before reset; HID import is a hard prerequisite |

---

## 9. Risks

| ID | Risk | Impact | Mitigation |
|----|------|--------|------------|
| R1 | Microsoft / BitTitan service throttling | Low | Batch scheduling; off-peak windows; monitoring and retries |
| R2 | Unsupported or locked files | Low | Pre-scan for file name/path issues; exclude temp/system files; user guidance |
| R3 | User behaviour change resistance | Medium | Communications, training, post-cutover floorwalking support. Users must be clearly informed that local device data will not be preserved. |
| R4 | Data not in OneDrive at time of device reset | **High** | User data not in [Source Tenant] OneDrive before device reset will be permanently lost. Enforce per-user OneDrive completeness gate as a hard prerequisite before Autopilot reset. |

---

## 10. Key Architectural Design Decisions

| Decision | Chosen Approach | Rationale |
|----------|-----------------|-----------|
| Migration tooling | BitTitan MigrationWiz | Mature SaaS; multi-pass; per-user reporting and retries. Sole data preservation mechanism. |
| Device transition method | Windows Autopilot (full device reset) | Client requirement: local data not preserved. Cleanest path to fully Intune-managed state. |
| OneDrive folder redirection | Deferred (out of scope) | Addressed in a subsequent policy deployment once device enrolment is stable |
| OneDrive sharing posture | Internal-only by default; external by approval | Balances collaboration with compliance and data protection |

---

## 11. Licensing

| Product | Count | Notes |
|---------|-------|-------|
| Microsoft 365 Business Premium | 63 | Covers OneDrive, Intune, Autopilot, security features |
| BitTitan MigrationWiz | 63 | Per-user migration licences (one-time) |

---

## 12. Operational Readiness

- Runbooks required for: pre-migration checks, Pre-Stage pass, Full Migration pass, per-user OneDrive completeness verification, Autopilot provisioning, cutover, validation, and rollback.
- **Per-user OneDrive completeness gate** must be confirmed and signed off before each device is authorised for Autopilot reset — hard prerequisite, not a best-effort check.
- Post-cutover validation checks: file counts, folder structure, OneDrive accessibility and sync, user sign-in to [Client].
- Pilot wave executed before full rollout — issue remediation occurs between waves.
- As-built documentation and operational handover delivered at project close.
