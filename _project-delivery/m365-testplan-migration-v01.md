# Test Plan — M365 Tenant Migration

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Scope** | [Client] M365 tenant setup and email/data migration — [Source Tenant] → [Client] |
| **Target go-live** | 31 March 2026 |
| **Go-live status** | Completed 31 March 2026 |
| **Source tenant** | [Source Tenant] (`[client-domain]`) |
| **Destination tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Design reference** | [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) |
| **Runbooks** | [`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md) · [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) · [`m365-runbook-bittitan-onedrive-prestage-v02.md`](m365-runbook-bittitan-onedrive-prestage-v02.md) · [`m365-runbook-bittitan-sharepoint-prestage-v02.md`](m365-runbook-bittitan-sharepoint-prestage-v02.md) |
| **Test cases** | [`m365-testcases-migration-v01.md`](m365-testcases-migration-v01.md) |
| **Last updated** | 2026-04-09 |

---

## Scope

### In scope

- Identity and tenant setup — [Client] tenant provisioning, user accounts, licencing, MFA
- BitTitan MigrationWiz setup — EWS configuration, Entra app registrations, endpoints, mailbox size limits
- User mailbox pre-stage — all ~63 user mailboxes
- Shared mailbox migration — 23 shared mailboxes; creation, pre-stage, permission re-application
- OneDrive for Business pre-stage — all ~63 user OneDrive accounts; hard gate before device reset
- SharePoint Online migration — 13 sites, 15 library line items (add-on workstream confirmed 2026-03-23)
- DNS and domain cutover — domain release, MX/SPF/DKIM/DMARC, pilot validation
- Post-migration validation — per-user checks, mailbox permissions, ERP relay, Mimecast decommission, mail hygiene

### Out of scope

- Teams chat and channel content migration — new Teams instances only; no content carried across
- Communication site content (deferred) — document libraries in Comm sites are in scope; page content is not
- ERP server migration (Azure V2V) — covered separately
- File server (Azure Files) — covered separately
- Outlook desktop client configuration — browser-only access during transition period
- Conditional Access hardening and PIM — handled separately

---

## Test Approach

**Wave 1 — Configuration validation (no cutover):**
Verify all tenant objects, BitTitan endpoints, app registrations, and pre-stage passes are complete and error-free. Performed against live configuration via portals and runbook checklist verification. Confirms the migration tooling and tenant are ready before any cutover activities begin.

**Wave 2 — Pilot migration:**
5–10 pilot users (IT staff and early adopters) run through the full user migration sequence: mailbox delta pass, OneDrive delta pass, login to [Client], MFA SMS enrolment, email send/receive, calendar, contacts, and OneDrive validation. Pilot sign-off required before production rollout begins.

**Production cutover:**
MX record switched to [Client] EOP on Day 1 of rollout week. All remaining users migrated in daily batches (mailbox + OneDrive delta passes). Per-user validation performed per batch. Forwarding rule in [Source Tenant] covers unmigrated users during the rollout window.

---

## Test Areas

| Area | Description | Phase |
|------|-------------|-------|
| A1 — Identity and tenant setup | Tenant provisioning, Entra user accounts, licencing, MFA configuration | Phase 0–1 |
| A2 — BitTitan setup and connectivity | EWS, Entra app registrations, MigrationWiz project and endpoints, mailbox size limits | Phase 2 |
| A3 — Mailbox pre-stage | User mailbox pre-stage (all ~63 users); shared mailbox creation + pre-stage (23 mailboxes) | Phase 3 |
| A4 — OneDrive pre-stage | OneDrive provisioning, source site unlock, pre-stage pass, per-user validation hard gate | Phase 3 |
| A5 — SharePoint pre-stage | Site creation, SC Admin permissions, Shared Document licences, MigrationWiz passes | Add-on |
| A6 — DNS and domain cutover | Pilot migration, DNS changes, domain release, MX switch, delta passes, forwarding rule | Phases 4–6 |
| A7 — Post-migration validation | Per-user validation, mailbox permissions, ERP relay, Mimecast decommission, mail hygiene | Phase 7 |

---

## Entry and Exit Criteria

### A1 — Identity and Tenant Setup

**Entry criteria:** [Client] tenant provisioned; global admin access available.

**Exit criteria:**
- ~63 cloud-only user accounts created in [Client] Entra
- M365 Business Premium licence assigned to all users via group-based licensing
- MFA methods enabled: SMS and voice call available in Authentication Methods Policy
- Registration Campaign active with snooze duration = 0
- CA policy "Require MFA" created (report-only mode initially)
- All user accounts enabled (`AccountEnabled = true`)

---

### A2 — BitTitan Setup and Connectivity

**Entry criteria:** A1 exit criteria met.

**Exit criteria:**
- EWS enabled at org level in both [Source Tenant] source and [Client] destination tenants
- Entra app registrations created and admin-consented on both tenants (`full_access_as_app` + `EWS.AccessAsUser.All`)
- Source and destination endpoints configured and test passes successfully in MigrationWiz
- Mailbox size limits raised to 150 MB on all [Client] mailboxes and 66 in-scope [Source Tenant] mailboxes
- EWS throttling relief applied on [Client] tenant (90-day window)
- Mailbox and OneDrive migration items created for all ~63 users

---

### A3 — Mailbox Pre-Stage

**Entry criteria:** A2 exit criteria met.

**Exit criteria:**
- User mailbox pre-stage pass completed for all 63 users — 0 failed, overall error rate < 5%
- All 23 shared mailboxes created in [Client] Exchange Online
- Shared mailbox pre-stage completed for 21/23 mailboxes; Operations1 and Operations1 [State-1] completed (deferred)
- Spot-check: 3–5 mailboxes validated in OWA — expected emails present in destination

---

### A4 — OneDrive Pre-Stage

**Entry criteria:** [Client] user accounts enabled; A2 exit criteria met.

**Exit criteria:**
- All ~63 user OneDrive sites provisioned in [Client]
- All 66 source [Source Tenant] OneDrive sites confirmed unlocked; BitTitan admin pre-added
- OneDrive pre-stage pass completed for all users — 0 failed, overall error rate < 5%
- Per-user hard gate: OneDrive migration confirmed 100% complete + written user acknowledgement before any device reset is authorised

---

### A5 — SharePoint Pre-Stage

**Entry criteria:** Destination sites created; BitTitan Shared Document licences active.

**Exit criteria:**
- All 11 Team sites + 2 Communication destination sites created in [Client] SPO
- Migration admin account added as Site Collection Admin on all source and destination sites in scope
- 15 × Shared Document 50 GB licences active in BitTitan account
- Credentials verified successfully for all 15 MigrationWiz line items (no licence consumed)
- Pre-stage pass completed for all 15 library line items — errors reviewed and resolved
- Full (cutover) migration pass completed on cutover day

---

### A6 — DNS and Domain Cutover

**Entry criteria:** A3 and A4 exit criteria met; pilot sign-off obtained; MX TTL reduced at least 48h before cutover.

**Exit criteria:**
- Pilot users validated: login, MFA SMS, email send/receive, calendar, contacts, OneDrive, shared mailboxes
- Pilot sign-off obtained from client
- `[client-domain]` domain released from [Source Tenant] tenant and verified in [Client]
- User UPNs updated to `@[client-domain]`
- MX record updated to [Client] EOP endpoint (`[client]-com-au.mail.protection.outlook.com`)
- SPF record updated; DKIM selectors published; DMARC record published
- All users migrated and validated by end of rollout week
- Forwarding rule active in [Source Tenant] for unmigrated users during rollout week

---

### A7 — Post-Migration Validation

**Entry criteria:** A6 exit criteria met; all users migrated.

**Exit criteria:**
- Per-user validation completed for all ~63 users (login, MFA, email, calendar, contacts, OneDrive, Teams, shared mailboxes)
- Mailbox permissions recreated — all 1,214 entries from `src/output/mailbox-permissions.csv`
- ERP SMTP relay repointed to [Client] SMTP endpoint
- Forwarding rule removed from [Source Tenant] tenant
- Mimecast decommissioned ([Source Tenant]-side mail gateway)
- DKIM/SPF/DMARC validated externally (MXToolbox or equivalent)
- Mail hygiene monitoring active (EOP + Defender for Office 365 Plan 1) — confirmed for at least 7 days post-cutover
- User and management sign-off obtained

---

## Risks

| # | Risk | Mitigation |
|---|------|------------|
| R1 | Domain release delayed — gates custom domain addition to [Client] and all cutover DNS steps | Begin coordination at project kick-off; use `.onmicrosoft.com` as interim; escalate to [Client] GM if delayed |
| R2 | Mailbox permissions (1,214 entries) not recreated post-cutover — shared access broken | Schedule as a discrete task before rollout week; use `Set-DstSharedMailboxPermissions.ps1` pipeline |
| R3 | MX TTL not reduced before cutover — mail delivery failure window extends | Reduce to ≤300s at Netregistry at least 48h before rollout Day 1; verify before proceeding |
| R4 | Per-user OneDrive incomplete before device reset — irreversible data loss | Hard gate enforced: OneDrive 100% confirmed + written user acknowledgement required per device reset |
| R5 | ERP SMTP relay not updated post-cutover — ERP email integration failure | Identify all SMTP relay and integration points before cutover; repoint before MX switch |
| R6 | Mobile numbers missing for SMS MFA enrolment — users locked out at first login | Collect mobile numbers before go-live; brief helpdesk; SSPR enabled as recovery path |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — derived from m365-tracker-v01.md phases and design doc |
