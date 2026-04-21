# Design — EPM Device Migration (Autopilot)

| Field | Value |
|-------|-------|
| **Workstream** | Endpoint / Device Migration (EPM) |
| **Scope** | Windows Autopilot device transition — [Source Tenant] → [Client] |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Target go-live** | 31 March 2026 |
| **Go-live status** | Completed 31 March 2026 |
| **Config reference** | [`epm-config-intune-v01.md`](epm-config-intune-v01.md) |
| **Runbook reference** | [`epm-runbook-autopilot-v01.md`](epm-runbook-autopilot-v01.md) |
| **Last updated** | 2026-04-09 |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| 0.1 | 2026-02-25 | [Admin 2] | Document creation (draft for review) |
| 0.6 | 2026-03-02 | [Admin 2] | Corrected MigrationWiz pass behaviour to reflect OD-to-OD tenant-to-tenant migration; removed on-premises-migration assumptions not applicable to this scenario |
| 0.7 | 2026-03-02 | [Admin 2] | Updated device transition model from manual disjoin-rejoin to Windows Autopilot; updated all references; reinforced OneDrive data migration as sole data preservation mechanism |
| 0.8 | 2026-03-02 | [Admin 2] | Removed device rebuild/re-image from Out of Scope ([Provider] responsibility per SOW); removed Conditional Access and Microsoft Purview references (out of scope) |
| 0.9 | 2026-03-02 | [Admin 2] | Full consistency review: corrected terminology; standardised AU English spelling; fixed assumption numbering gap (A4 was missing); updated dependency table framing |
| v01 delivery | 2026-03-26 | [Admin 2] | Reformatted to delivery template; removed placeholder sections and boilerplate |

---

## Executive Summary

This design defines the end-to-end approach to migrate approximately 63 [Client] users from [Source Tenant] OneDrive for Business to [Client] OneDrive for Business in a cloud-only Microsoft 365 tenant.

BitTitan MigrationWiz is the sole mechanism for user data preservation and is central to the success of this migration. It performs an OneDrive-to-OneDrive migration, executing a Pre-Stage pass ahead of cutover and a Full Migration pass at cutover. The client is responsible for moving any on-premises user profile data into [Source Tenant] OneDrive for Business prior to migration — only data present in [Source Tenant] OneDrive at migration time will be in scope. **Because local device data will not be preserved through the device transition, successful completion of the OneDrive migration before device reset is a critical prerequisite. OneDrive for Business is the sole mechanism for user data continuity.**

Devices transition to Microsoft Entra joined and Intune-managed state using **Windows Autopilot**. The Autopilot process performs a full device reset, after which the device is automatically provisioned into the [Client] tenant. Local user profile data (Desktop, Documents, Downloads, and all on-device content) is not preserved through this process. Hardware hash (HID) import into the [Client] Autopilot registry and assignment of an Autopilot deployment profile are hard prerequisites that must be completed before any device reset begins. Intune auto-enrolment occurs automatically during Autopilot provisioning, provided the MDM User Scope is correctly pre-configured in the [Client] tenant — this is a hard prerequisite.

The solution emphasises OneDrive data completeness before device reset, structured cutover with a pilot wave, and well-defined validation, rollback, and post-cutover support steps.

---

## Objectives

| ID | Objective | Description |
|----|-----------|-------------|
| OBJ1 | Separation from [Source Tenant] | Establish a new, independent Microsoft 365 and Azure tenant to host [Client]' users and data |
| OBJ2 | Transition users into [Client] | Migrate ~63 users into the new tenant using an automated, light-touch migration approach |
| OBJ3 | Migrate user profile data to OneDrive | Synchronise content from users' [Source Tenant] OneDrive for Business into their [Client] OneDrive for Business. **This is the sole mechanism for user data preservation — local device data will not be retained through the Autopilot device reset.** |
| OBJ4 | Ensure business continuity | Maintain access to critical services and minimise disruption |
| OBJ5 | Structured cutover, validation, and support | Deliver controlled cutover, validation, post-cutover checks, and support |

---

## Scope

### In Scope

- Migration of user data from **[Source Tenant] OneDrive for Business** into [Client] OneDrive for Business using BitTitan MigrationWiz (OneDrive-to-OneDrive). The client is responsible for populating [Source Tenant] OneDrive with any on-premises data they wish to migrate prior to [Provider] commencing migration. **This is the only data preservation path — local device data will not survive the Autopilot device reset.**
- Device transition to **Microsoft Entra joined** and Intune-managed state via **Windows Autopilot** (full device reset → Autopilot provisioning → Entra join → Intune auto-enrolment), including hardware hash (HID) import and Autopilot profile assignment.
- Pilot and staged cutover (~63 users), including validation, issue remediation, and post-cutover support.

### Out of Scope

- Migration of non-user datasets (e.g., legacy archives/PSTs) unless explicitly approved
- Recovery of local device data not uploaded to [Source Tenant] OneDrive prior to device reset
- OneDrive folder redirection (Known Folder Move) — deferred; profile is deployed and ready but activation is out of scope for this engagement

---

## Dependencies

| # | Component | Description | Responsibility |
|---|-----------|-------------|----------------|
| 1 | Tenant Readiness | Target M365 tenant created; domains added/verified; baseline settings applied | [Client] / [Provider] |
| 2 | Licensing | M365 Business Premium assigned for all users; BitTitan licences procured | [Client] / [Provider] |
| 3 | BitTitan Access | Admin consent in source/target tenants; required credentials and mappings provided | [Client] / [Provider] |
| 4 | DNS Updates | MX/SPF/DKIM/DMARC updates and verification within maintenance windows | [Client] / [Provider] |
| 5 | Endpoint Connectivity | User devices have internet access and can reach M365 endpoints; OneDrive client installed/updated | [Client] / [Provider] |
| 6 | OneDrive Data Completeness | **Critical:** All data users wish to retain must be present in [Source Tenant] OneDrive for Business and fully synced **before** device reset begins. Local device data is permanently deleted during the Autopilot reset. This is a hard gate that must be confirmed for each user before their device enters the Autopilot process. | [Client] / [Provider] |
| 7 | Autopilot HID Import | Hardware hashes (HIDs) for all in-scope devices must be exported and imported into the [Client] Autopilot registry, and an Autopilot deployment profile must be assigned, **before** any device reset begins. | [Client] / [Provider] |
| 8 | Intune MDM User Scope | The MDM User Scope in the [Client] Intune/Entra admin centre **must** be configured to **All** before any Autopilot provisioning begins. Without this, devices will complete Autopilot provisioning and Entra join successfully but will **not** auto-enrol into Intune. | [Client] / [Provider] |

---

## Assumptions

| # | Assumption | Description |
|---|------------|-------------|
| A1 | Target tenant is cloud-only and fully accessible | No on-prem AD dependency for design scope |
| A2 | OneDrive provisioned for all in-scope users | Licences assigned and storage available |
| A3 | BitTitan licensing and connectivity | Licences available and throttling acceptable within timelines |
| A4 | Devices will be Intune-managed via Windows Autopilot (Microsoft Entra Joined) | Endpoints transitioned via full device reset → Autopilot provisioning → Entra join → Intune auto-enrolment. HID import and Autopilot profile assignment required before any device reset. MDM User Scope confirmed as All before provisioning begins. |
| A5 | Local device data will not be preserved | Local user profile data (Desktop, Documents, Downloads, all on-device content) will **not** be preserved through the Autopilot reset. **OneDrive for Business is the sole data preservation mechanism.** The client accepts full responsibility for ensuring all data is in [Source Tenant] OneDrive before device reset. Data not in [Source Tenant] OneDrive at that time will be permanently lost. |

---

## Constraints

| # | Constraint | Description |
|---|------------|-------------|
| C1 | Variable endpoint bandwidth | Remote user connectivity may extend migration durations and require additional passes |
| C2 | No prior OneDrive usage | Initial provisioning/sync and user education required |
| C3 | Limited cutover windows | Out-of-hours scheduling may be required for minimal disruption |
| C4 | Short timeframe limits pre-migration preparation | Accelerated timeline limits detailed endpoint readiness activities; increases risk of data loss at device reset time |
| C5 | Windows Autopilot — local device data not preserved | Full device wipe. All data users wish to retain must be in [Source Tenant] OneDrive **before** device reset. HID import is a hard prerequisite. |

---

## Risks

| # | Risk | Impact | Mitigation |
|---|------|--------|------------|
| R1 | Service throttling by Microsoft/BitTitan | M | Batch scheduling; off-peak windows for Pre-Stage and Full Migration passes; monitoring and retries |
| R2 | Unsupported/locked files | L | Pre-scan and remediate file name/path issues; exclude temp/system files; user guidance |
| R3 | User behaviour change | M | Comms and training; post-cutover floorwalking support; quick reference guides |
| R4 | Data not in OneDrive at time of device reset | **H** | **User data not present in [Source Tenant] OneDrive before device reset will be permanently lost.** Enforce per-user OneDrive data completeness gate as a hard prerequisite before any device enters the Autopilot process. Validate OneDrive sync status per user prior to approving device reset. Provide clear written communication to all users well in advance of cutover. |

---

## Functional Requirements

| # | Requirement | Description |
|---|-------------|-------------|
| FR1 | OneDrive Data Migration | Migrate user data from [Source Tenant] OneDrive for Business to [Client] OneDrive for Business using BitTitan MigrationWiz. **Sole mechanism for user data preservation. Must be completed and validated for each user before their device enters the Autopilot reset process.** |
| FR2 | Device Autopilot Provisioning and Intune Enrolment | Transition devices to Microsoft Entra joined and Intune-managed state via Windows Autopilot. HID import and Autopilot profile assignment required before any device reset. |
| FR3 | Reporting | Provide per-user migration status and error logs from BitTitan. |
| FR4 | Pre-Stage and Full Migration Pass Strategy | Execute a Pre-Stage pass to migrate the bulk of data ahead of cutover, followed by a Full Migration pass at cutover. In an OneDrive-to-OneDrive (tenant-to-tenant) migration, MigrationWiz delta passes capture changed and new items from the source — users may continue working in [Source Tenant] OneDrive during the Pre-Stage period. |
| FR5 | Local Data Non-Preservation Gate | Local device profile data will not be preserved through the Autopilot reset. A per-user OneDrive data completeness check **must** be confirmed and recorded before any device is approved for reset. |

---

## Non-Functional Requirements

| # | Requirement | Description |
|---|-------------|-------------|
| A | Migration Performance | Migration must be executed within the agreed timeframe and window, taking into account throttling, bandwidth variability, and off-peak scheduling for remote users |
| B | Service Availability | Microsoft 365 and BitTitan SaaS services must be available during migration windows per their standard service SLAs |
| C | Data Integrity | Migration processes must maintain file fidelity (names, timestamps, content) and ensure no corruption or loss during transfer. Any failures must be visible through tooling and remediated before cutover. Local device data is explicitly out of scope for data integrity assurance — it will not be preserved through the Autopilot reset. |
| D | Minimal User Impact | Migration must be executed with minimal disruption using staged waves, off-peak transfers, and clear communication. Users must receive advance written notice that local device data will not be preserved. |

---

## Operational Requirements

| # | Requirement | Description |
|---|-------------|-------------|
| A | Migration Monitoring | The solution must provide visibility into migration progress and errors through standard SaaS-based reporting tools |
| B | Operational Handover | The solution must deliver runbooks, updated documentation, and post-cutover guidance. Runbooks must include a per-user OneDrive data completeness verification step as a gate before device reset. |
| C | User Support | The solution must provide structured support during pilot and cutover waves. Support must include clear communication to users that local device data will not be recoverable after device reset. |

---

## Design Inputs

| Solution Area | Details |
|---------------|---------|
| Users in scope | ~63 users (66 original headcount; 3 departed) |
| Data scope | User data present in [Source Tenant] OneDrive for Business at time of migration. **This is the only data that will be available after device reset.** |
| Migration pass strategy | Pre-Stage pass (bulk of data, prior to cutover) + Full Migration pass (remaining items, at cutover) |
| Bandwidth policy | Throttle to <70% available link utilisation where applicable |
| Endpoint readiness | Hardware hashes imported into [Client] Autopilot registry; Autopilot profile assigned; MDM User Scope = All confirmed; OneDrive migration confirmed per user; devices provisioned via Autopilot reset → Entra join → Intune auto-enrolment |

### Product Technology

| Product | Version | Rationale |
|---------|---------|-----------|
| BitTitan MigrationWiz | Current (SaaS) | OneDrive-to-OneDrive migration; Pre-Stage and Full Migration passes with per-user reporting. **Sole mechanism for user data preservation.** |
| Microsoft OneDrive for Business | Service | Target storage for all migrated user content in [Client] |
| Microsoft 365 Business Premium | Subscription | User licensing; OneDrive entitlement; Intune; security features |
| Windows Autopilot | Service (M365) | Automated device provisioning; full device reset; provisions device into [Client] Entra ID and Intune. Requires HID pre-import. |

---

## Solution Architecture

### Architecture Summary

| Area | Summary |
|------|---------|
| Migration Approach | BitTitan MigrationWiz — Pre-Stage pass (bulk ahead of cutover) + Full Migration pass (remaining and changed items at cutover). **OneDrive migration is the sole data preservation mechanism; all data must be in [Source Tenant] OneDrive and fully migrated before device reset begins.** |
| Target Platform | [Client] Microsoft 365 tenant; OneDrive for Business as the primary user data repository |
| Device Transition Model | **Windows Autopilot:** full device reset → Autopilot provisioning → Microsoft Entra join → Intune auto-enrolment. HID import and Autopilot profile assignment required before reset. Local device profile data is not preserved. |
| User Experience | Minimal disruption through staged waves, pilot testing, and off-peak data migration. Users explicitly informed of local data non-preservation. |
| Security and Compliance | Entra ID MFA, baseline M365 security, controlled sharing settings, and least-privilege administration |
| Reporting and Validation | MigrationWiz dashboards/logs + per-user OneDrive completeness gate before device reset + post-cutover validation checks and OneDrive sync verification |
| Operations | Runbooks covering Pre-Stage pass, Full Migration pass, per-user data completeness verification, Autopilot provisioning, cutover, validation, and rollback |

### Environments

This solution operates exclusively within the production Microsoft 365 tenants ([Source Tenant] as source, [Client] as destination). No non-production environments are required — BitTitan MigrationWiz is a SaaS tool that operates directly against both tenants. All validation activities are performed using pilot users in the production tenant before proceeding to full migration waves.

### Logical Architecture — User Profile Data Migration

The end-to-end data migration approach:

1. **Source: [Source Tenant] OneDrive for Business**

   The migration source is each user's [Source Tenant] OneDrive for Business account. The client is responsible for moving any on-premises user profile data (Desktop, Documents, Pictures, Home Drive content) into [Source Tenant] OneDrive prior to migration. **Data not present in [Source Tenant] OneDrive at the time of migration will not be migrated by BitTitan, and will be permanently lost when the device is reset via Autopilot. There is no recovery path for local data after device reset.**

   Prior to migration, OneDrive source locations are validated for accessibility, permissions, and file health to ensure BitTitan can read and transfer content without errors.

2. **Migration Tool: BitTitan MigrationWiz (Pre-Stage pass + Full Migration pass)**

   BitTitan MigrationWiz performs a **Pre-Stage pass** to migrate the bulk of user data ahead of the cutover window, minimising data transfer at cutover. This is followed by a **Full Migration pass** at cutover to capture any items added or modified since the Pre-Stage pass.

   In an OneDrive-to-OneDrive (tenant-to-tenant) migration, MigrationWiz delta passes capture items added or modified in the source since the previous pass. Users may continue working in [Source Tenant] OneDrive during the Pre-Stage period.

   **A per-user validation of OneDrive migration completeness must be confirmed before any device is approved to enter the Autopilot reset process.**

3. **Target: [Client] OneDrive for Business**

   All migrated content is placed into the corresponding user's OneDrive in [Client]. OneDrive must be pre-provisioned and licensed for all in-scope users. Data migrated into OneDrive preserves file names, timestamps, and folder hierarchy where possible. Users access all their data exclusively through the OneDrive sync client or via the Microsoft 365 portal after device reset.

4. **Reporting/Validation**

   MigrationWiz provides per-user migration status, detailed logs, and error reporting. After each migration wave, validation checks confirm file counts, folder structure alignment, and OneDrive availability. **Migration completeness for each user must be confirmed and signed off before their device is authorised for Autopilot reset.**

   Post-cutover validation includes confirming that users can sign into [Client], that OneDrive is accessible and syncing, and that their migrated data is fully available.

---

## Device Transition

This section defines the process for transitioning Windows devices from Hybrid Joined ([Source Tenant] AD/Azure AD) to Microsoft Entra Joined under [Client] via **Windows Autopilot**. The Autopilot process performs a full device reset and automatically provisions the device into the [Client] tenant with Intune management enabled.

**Local user profile data is not preserved through this process.** All data users wish to retain must be present in [Client] OneDrive for Business (having been migrated by BitTitan from [Source Tenant] OneDrive) before any device reset commences.

### Overview

| Topic | Details |
|-------|---------|
| Purpose | Provision [Source Tenant] devices into [Client] Microsoft Entra Joined and Intune-managed state via Windows Autopilot |
| Outcome | Device fully reset; trust established with [Client] tenant; modern management enabled through Intune from first boot |
| User Data | **Local user data is not preserved.** The device is fully reset. Users access all their data exclusively through OneDrive for Business post-provisioning. |
| Pre-conditions | Devices currently joined to [Source Tenant] AD + Azure AD (Hybrid Joined); HID imported to [Client] Autopilot registry; Autopilot profile assigned; BitTitan OneDrive migration completed and validated for the user; user acknowledges local data non-preservation |
| MDM Scope Pre-condition | **Critical:** MDM User Scope must be set to **All** in [Client] Entra admin centre before any Autopilot provisioning begins. If not configured, device will complete Autopilot provisioning and Entra join but will **not** auto-enrol into Intune — resulting in an unmanaged device with no policies applied. |

### Identity State (Before Transition)

| Identity Binding | Details |
|-----------------|---------|
| [Source Tenant] On-Prem AD | Device domain-joined to the legacy [Source Tenant] environment |
| [Source Tenant] Azure AD | Device cloud-registered via Hybrid join |
| Required Changes | Device is fully reset via Autopilot; all prior identity bindings are removed. The device boots into Autopilot OOBE and joins [Client] Entra ID as a new device object. |

### Pre-Provisioning Requirements

All of the following must be confirmed complete for a given user/device before the device reset is initiated:

| # | Requirement | Verified By |
|---|-------------|-------------|
| P1 | BitTitan OneDrive migration completed and validated for this user (file count, folder structure, sync status confirmed) | [Provider] / [Client] |
| P2 | User has acknowledged in writing that local device data will not be preserved | [Client] |
| P3 | Hardware hash (HID) exported from device and imported into [Client] Autopilot registry | [Client] / [Provider] |
| P4 | Autopilot deployment profile assigned to device or device group | [Client] / [Provider] |
| P5 | MDM User Scope confirmed as **All** in [Client] Intune/Entra admin centre | [Client] / [Provider] |
| P6 | User M365 Business Premium licence assigned in [Client] tenant | [Client] |

### Technical Migration Phases

| Phase | Technical Output |
|-------|-----------------|
| Pre-Provisioning | All P1–P6 requirements verified and signed off. BitTitan migration confirmed complete for the user. HID imported; Autopilot profile assigned; MDM User Scope confirmed. |
| Device Reset | Device reset initiated via Autopilot (full wipe). Local user profiles and all on-device data are permanently deleted. |
| Autopilot Provisioning | Device boots into Autopilot OOBE; Autopilot profile applied; device joins [Client] Entra ID; user authenticates with [Client] credentials and completes MFA. |
| Intune Auto-Enrolment | Intune enrolment triggered automatically during Autopilot provisioning (requires MDM User Scope pre-condition to be met). Compliance and configuration policies applied. |
| Post-Provisioning Setup | User signs in with [Client] credentials; OneDrive sync client initiates sync of previously migrated content; M365 apps activated and configured. Note: Known Folder Move is not in scope for this phase. |

### MDM User Scope — Critical Pre-Condition for Intune Auto-Enrolment

Microsoft Entra join and Intune auto-enrolment are **two separate operations**. A device can successfully complete the Autopilot provisioning and Entra join and still not enrol into Intune if the MDM User Scope is not correctly configured beforehand.

| Item | Detail |
|------|--------|
| Setting location | Microsoft Entra admin centre → Devices → Mobility (MDM and MAM) → Microsoft Intune |
| Required value | MDM User Scope = **All** |
| Who configures | [Client] / [Provider] — must be verified **before** any Autopilot device reset activity |
| If not configured | Device completes Autopilot provisioning and Entra join successfully but lands as **unmanaged**: no Intune enrolment, no policy enforcement, no OneDrive sync enforcement |
| Verification command | Run `dsregcmd /status` on the device post-provisioning and confirm `MDMUrl` is populated. An empty `MDMUrl` means MDM enrolment did not trigger. |
| Licence requirement | Intune licence must be assigned to the user (included in M365 Business Premium) |

> **Note:** Group Policy is not supported on Microsoft Entra joined devices. Intune (MDM) is the sole management plane. All configuration policies depend entirely on successful Intune enrolment.

### User Impact

| Area | Technical Note |
|------|---------------|
| Sign-in | Credentials change to [Client] UPN + MFA |
| Profile | Entirely new profile created from Autopilot provisioning; no prior profile content exists on the device |
| Data | **Not preserved locally.** All user data is accessed exclusively via OneDrive for Business sync after provisioning. Data availability depends entirely on the BitTitan migration having been completed and validated before device reset. |
| Downtime | Full device reset + Autopilot provisioning time (typically 20–60 minutes depending on policy and app deployment scope) + OneDrive initial sync time depending on data volume |

### Post-Provisioning Technical Configuration

| Component | Technical Result |
|-----------|-----------------|
| Windows Hello for Business | New PIN/keys registered for Entra ID |
| Intune Enrolment | Auto-enrolment occurs during Autopilot provisioning, provided MDM User Scope was configured before device reset. If not configured, device will be unmanaged and require manual remediation via Settings → Accounts → Access work or school. |
| OneDrive Sync | OneDrive sync client launched on first sign-in; initiates sync of previously migrated [Client] OneDrive content. No local data is recovered — all user data comes exclusively from OneDrive. |
| M365 Apps | Authenticate and activate M365 apps (Office, Outlook, OneDrive) against [Client] tenant |

---

## Appendix

### Glossary

| Term | Definition |
|------|------------|
| HID | Hardware ID (hardware hash used for Autopilot device registration) |
| MDM | Mobile Device Management |
| OOBE | Out-of-Box Experience (Windows Autopilot provisioning flow) |
| KFM | Known Folder Move (OneDrive folder redirection — deferred/out of scope) |
| ESP | Enrollment Status Page (Intune — blocks device use until required apps are installed) |

### Key Architectural Design Decisions

| Decision | Options Considered | Decision and Rationale |
|----------|--------------------|------------------------|
| A — Migration Tooling | BitTitan MigrationWiz; Native M365 cross-tenant scripts; Manual file copy | **BitTitan MigrationWiz** — mature SaaS tool with reporting, retries, and multi-pass support (Pre-Stage + Full Migration) for OneDrive-to-OneDrive migrations. As the sole data preservation mechanism, BitTitan migration completeness is critical before any device reset. |
| B — OneDrive Folder Redirection (KFM) | Intune device configuration; Group Policy; Manual; Deferred | **Deferred** — out of scope for this migration phase. `CFG-[Client]-OneDrive` profile is deployed and ready; KFM activates automatically once the profile is assigned. To be activated in a subsequent policy deployment phase. |
| C — Sharing and Retention Defaults | Open external sharing; internal-only; limited external by approval | **Internal by default; external per policy and approval** — balances collaboration with compliance and data protection |
| D — Device Transition Method | Manual disjoin-rejoin (no wipe, local data retained); Windows Autopilot (full device reset, local data not preserved) | **Windows Autopilot** — selected per client requirement that local device data is not to be preserved. Provides a clean, automated, and repeatable provisioning experience with full Intune management from first boot. HID import is required as a pre-condition. |

### Software and Licence Summary

| Product | Count | Description |
|---------|-------|-------------|
| M365 Business Premium | 63 | User licensing incl. OneDrive, Intune, Autopilot, security |
| BitTitan MigrationWiz | 63 | Project migration licences (one-time; user and shared mailbox migrations) |
