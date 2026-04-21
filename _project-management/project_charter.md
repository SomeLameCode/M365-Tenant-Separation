# Project Charter — [Client] M365 Tenant Separation

---

## 1. Project Overview

**Project Name:** [Client] M365 Tenant Separation

**Business Problem / Opportunity**

[Client] Scaffolding ([Client] Pty Ltd) is being legally and operationally separated from [Source Tenant]. Approximately 60–70 [Client] Scaffolding users currently share [Source Tenant]'s Microsoft 365 tenant, using [Source Tenant]-managed email addresses, devices, and cloud services. The business separation requires those users to operate on a fully independent M365 estate — with their own email domain, identities, mailboxes, OneDrive data, and managed devices — before the go-live date of 31 March 2026.

**Background**

[Client] is a greenfield Microsoft 365 deployment. There is no on-premises Active Directory and no AD Connect — all identity is cloud-only via Entra ID. The primary domain (`[client-domain]`) is currently held in the [Source Tenant] tenant and must be released and re-delegated to [Client] as part of this engagement. The `.onmicrosoft.com` domain provisioned for [Client] is `[destination-tenant].onmicrosoft.com` (the intended name `[client].onmicrosoft.com` was unavailable at tenant creation).

Delivery is managed by [Provider] (Peter Loader), engaged by [Client] (Chris Smith, General Manager) under a Statement of Work dated 23 February 2026. Three parallel workstreams run through the engagement: M365 tenant and email migration, Windows device transition via Autopilot, and Azure infrastructure migration for the ERP/file server platform.

---

## 2. Objectives

- Establish a fully functional, independent Microsoft 365 tenant for [Client] (cloud-only Entra ID, Exchange Online, Intune, EOP)
- Migrate all ~60–70 in-scope user mailboxes from [Source Tenant] Exchange Online to [Client] Exchange Online via BitTitan Office-to-Office
- Transition all in-scope Windows devices to [Client] Entra ID and Intune via Windows Autopilot (full OOBE device reset; clean managed state)
- Migrate all in-scope user OneDrive data from [Source Tenant] to [Client] via BitTitan MigrationWiz — the sole data preservation path; local device data is not preserved
- Release and re-delegate the `[client-domain]` domain to [Client] and complete MX DNS cutover before go-live

---

## 3. High-Level Scope

### Included

- [Client] M365 tenant provisioning (Entra ID, Exchange Online, Intune, EOP mail hygiene)
- User identity creation and licence assignment (~60–70 users)
- Email domain transfer and DNS cutover (`[client-domain]`)
- BitTitan Office-to-Office mailbox migration (two-pass: Pre-Stage then Full Migration at cutover)
- BitTitan MigrationWiz OneDrive-to-OneDrive migration (two-pass: Pre-Stage then Full Migration)
- Windows Autopilot device provisioning (full OOBE reset, Entra Join, Intune auto-enrolment)
- Autopilot hardware hash collection via Intune-deployed script and import into [Client] Intune
- MFA configuration for all users (SMS-based; Registration Campaign enforced at first sign-in)
- Shared mailbox recreation in [Client]
- Distribution group recreation in [Client]
- Mailbox permission re-application post-migration (1,214 entries via automation script)
- Migration runbook authoring and execution (master chronological sequence across all tracks)
- PowerShell automation scripts for inventory, provisioning, hash collection/import, and MFA configuration
- SharePoint site migration (Communication and Team sites; 15 identified line items)
- Azure infrastructure migration for ERP and file server platform (separate parallel track)

### Excluded

- Known Folder Move (KFM) — deferred; out of scope for this engagement
- Conditional Access policy enforcement — CA policy created in report-only mode only; enforcement is out of scope
- Microsoft Purview — out of scope
- Teams Telephony — out of scope
- On-premises Active Directory / AD Connect — not applicable; cloud-only target tenant
- Local device data preservation — explicitly excluded; Windows Autopilot full reset destroys local data by design
- Admin / break-glass account provisioning — separate team owns [Client] identity provisioning
- Mimecast — [Source Tenant] tenant control; not present in [Client]; EOP is the target mail hygiene platform

---

## 4. Deliverables

| Deliverable | Description |
|---|---|
| [Client] M365 tenant | Provisioned Entra ID, Exchange Online, Intune, EOP; initial domain `[destination-tenant].onmicrosoft.com` |
| User accounts | ~60–70 Entra accounts created, licensed (M365 Business Premium), MFA-configured |
| Migrated mailboxes | All in-scope user mailboxes copied to [Client] Exchange Online; shared mailboxes and distribution groups recreated |
| Migrated OneDrive data | All in-scope user OneDrive libraries copied and validated in [Client] |
| Enrolled devices | All in-scope Windows devices reset via Autopilot and enrolled in [Client] Intune and Entra ID |
| `[client-domain]` domain | Released from [Source Tenant] tenant, delegated to [Client], DNS cutover complete (MX, SPF, DKIM, DMARC) |
| Mailbox permissions | 1,214 Full Access / Send As / Send on Behalf entries re-applied to [Client] mailboxes |
| Migration runbook | `yy_[client]-master-runbook.md` — master execution sequence across 6 colour-coded tracks |
| Automation scripts | PowerShell scripts in `src/` covering inventory, user import, hash collection/import, MFA configuration, mailbox permissions |
| Design documents | `ww_*` (device migration), `zz_*` (M365 tenant/email), `yy_*` (runbooks and as-built) in `wako-vault/` |
| Azure ERP / file server | Migrated Azure infrastructure for ERP and file server workloads (separate [Provider]-led track) |

---

## 5. High-Level Timeline

**Start:** 2026-02-23
**Target Finish:** 2026-03-31

| Milestone | Target Date | Description |
|---|---|---|
| M0 — Engagement initiation | 2026-02-23 | SOW received; source documents ingested; vault and repo established |
| M1 — Design baselined | 2026-03-07 | M365 design (v0.4) and device design (v0.5) baselined; Autopilot method selected |
| M2 — Design finalised | 2026-03-09 | Designs finalised (M365 v0.11, device v0.9); method comparison documented |
| M3 — Inventory and scripts complete | 2026-03-10 | [Source Tenant] tenant fully inventoried; [Client] provisioning scripts authored and tested |
| M4 — Autopilot hash collection live | 2026-03-14 | Hash collection script deployed via Intune; hashes uploading to Azure Blob staging |
| M5 — Pilot migration | 2026-03-17 | 5–10 pilot users: mailbox migrated, OneDrive migrated and validated, device reset |
| M6 — Cutover day | 2026-03-31 | MX DNS cutover on go-live day; delta passes completed 26–30 Mar; change champions supporting users |
| M7 — Go-live | 2026-03-31 | All users live on [Client]; domain active; all devices enrolled; engagement complete |

---

## 6. Assumptions

- `[client-domain]` domain will be released from the [Source Tenant] tenant in time for MX DNS cutover — client informed 2026-03-25; TTL reducing this weekend; domain release being actioned (on track for 31 March)
- MDM User Scope will be set to `All` in [Client] Entra (`Devices > Mobility > Microsoft Intune`) before any device Entra-joins or Autopilot provisioning begins; if not set, devices join Entra but do not auto-enrol into Intune
- All users will have migrated locally-stored files to their [Source Tenant] OneDrive before device reset; no local data recovery will be performed after reset
- All in-scope users will provide written acknowledgement that local device data will not be preserved before their device is reset
- [Client] Azure tenant and subscriptions are already provisioned; admin and break-glass account provisioning is handled by a separate team
- MFA will be SMS-based; users may not have smartphones or corporate Authenticator-capable devices during the transition window
- BitTitan MigrationWiz licences are available and configured for all in-scope mailbox and OneDrive migrations
- Client (Chris Smith) will enforce a change freeze on the [Source Tenant] tenant during the cutover window to limit delta data
- [Provider] (Peter Loader) will provide timely access to [Source Tenant] tenant admin credentials and coordinate third-party dependencies
- Client (Chris Smith) will provide named change champions to support [Client] Scaffolding users through the transition period
- One week of post-cutover support is available to assist users and resolve any cutover issues

---

## 7. Risks & Constraints

| Risk / Constraint | Likelihood | Impact | Mitigation |
|---|---|---|---|
| `[client-domain]` domain not released from [Source Tenant] in time | Medium | High | Track as critical-path; escalate to client early; pre-stage passes can proceed while domain is still in [Source Tenant] |
| MDM User Scope not set to `All` before first device join | Medium | High | Hard gate documented in runbook; validate in [Client] Entra portal before any Autopilot provisioning |
| Per-user OneDrive migration not 100% validated before device reset authorised | Medium | High | Hard gate enforced per user; written validation sign-off required; no exceptions |
| BitTitan Office-to-Office does not migrate mailbox permissions | Certain | Medium | 1,214 entries pre-collected to `mailbox-permissions.csv`; re-applied via script post-cutover |
| Users lose local device data at reset (by design — Autopilot full OOBE reset) | Certain | Medium | Written user consent mandatory before reset; KFM out of scope explicitly acknowledged |
| Pilot week exposes a design gap requiring remediation before full rollout | Medium | Medium | Pilot limited to 5–10 users to contain blast radius; one week buffer before rollout |
| [Source Tenant] change freeze not enforced; new data arrives after pre-stage pass | Low | Medium | Delta pass during migration week captures post-pre-stage changes; client responsibility |
| `[destination-tenant].onmicrosoft.com` domain name is verbose | Certain | Low | Cosmetic only; `[client-domain]` is the primary visible domain post-cutover |
| Constraint: Go-live fixed at 31 March 2026 | — | High | All migration waves, hard gates, and remediation must complete within this window |

---

## 8. Success Criteria

The project is considered complete when ALL of the following are true:

1. All ~60–70 in-scope users can sign in to [Client] M365 services using their `@[client-domain]` address
2. All in-scope user mailboxes are accessible in [Client] Exchange Online; no email items are missing or inaccessible
3. The MX DNS record for `[client-domain]` points to [Client] EOP; inbound mail routes correctly; SPF, DKIM, and DMARC are configured
4. All in-scope OneDrive data is accessible in [Client] OneDrive, with per-user validation completed before device reset
5. All in-scope Windows devices are enrolled in [Client] Intune and Entra ID; [Source Tenant] MDM profiles are removed
6. All shared mailbox permissions (1,214 entries) are re-applied and verified in [Client]
7. No P1 or blocking issues remain open in the project RAID log
8. The master migration runbook is fully executed; all six tracks are marked complete
