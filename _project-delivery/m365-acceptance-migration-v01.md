# Acceptance Criteria — M365 Tenant Migration

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Scope** | M365 mailbox, OneDrive, and SharePoint migration — [Source Tenant] → [Client] |
| **SOW reference** | [Provider] SOW Section 5.4 — Acceptance Criteria (23 Feb 2026) |
| **Requirements register** | [`requirements.md`](../_project-management/requirements.md) |
| **Validation record** | [`m365-validation-migration-v01.md`](m365-validation-migration-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

This document records the SOW acceptance criteria that the M365 workstream is responsible for or contributes to, the M365 deliverable that satisfies each criterion, and the current status. Customer sign-off against these criteria is required before the engagement is considered complete.

---

## Acceptance Criteria

### Identity and Tenant

| REQ ID | Acceptance Criterion | M365 Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-002 | Required domains added and verified in the target tenant (DNS records completed by customer) | Domain release coordination with [Source Tenant] tenant; DNS cutover per cutover runbook; `[client-domain]` verified in [Client] admin center | Done | `[client-domain]` released from [Source Tenant] and verified in [Client] 2026-03-31; user UPNs updated to `@[client-domain]` |
| REQ-003 | User accounts (in-scope users only) created with correct UPN format and licensing applied | 66 accounts created via `Import-DstUsers.ps1`; UPN suffix updated to `@[client-domain]`; M365 Business Premium assigned via `Grp-M365-BusinessPremium` group | Done | All accounts enabled 2026-03-18; UPNs updated to `@[client-domain]` on 2026-03-31 |

---

### Exchange Online and Mailbox

| REQ ID | Acceptance Criterion | M365 Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-004 | Each migrated user mailbox exists in the target tenant and is accessible | BitTitan user mailbox migration (`m365-runbook-bittitan-mailbox-user-v01.md`); pre-stage + full (delta) passes complete | Done | Pre-stage 2026-03-24; delta passes completed during rollout week ending 2026-03-31; all users validated in OWA |
| REQ-005 | Mail flow validated: internal-to-internal | MX cutover to [Client] EOP 2026-03-31; forwarding rule active during rollout week; all users migrated by end of week | Done | MX switch 2026-03-31; internal mail flow confirmed; forwarding rule removed post-migration |
| REQ-006 | Mail flow validated: external-to-internal and internal-to-external | MX record updated to [Client] EOP; SPF, DKIM, DMARC published; Mimecast decommission pending ([Source Tenant]-side) | Done | SPF, DKIM selectors, DMARC published 2026-03-31; external mail flow validated; DKIM/SPF/DMARC confirmed via MXToolbox. Mimecast decommission is a [Source Tenant]-side activity pending confirmation |
| REQ-007 | Mailbox folder hierarchy matches source tenant (within migration tool capability) | BitTitan full (delta) migration pass — folder hierarchy replicated | Done | Delta pass completed during rollout week; folder hierarchy validated per-user |
| REQ-008 | Calendar and contacts migrated successfully | BitTitan full (delta) migration pass — calendar and contacts included | Done | Delta pass completed during rollout week; calendar and contacts validated per-user |

---

### OneDrive

| REQ ID | Acceptance Criterion | M365 Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-009 | OneDrive accounts provisioned for all in-scope users | ~66 OneDrive personal sites provisioned in [Client] via `Request-DstOneDriveProvisioning.ps1` | Done | All OneDrive sites provisioned and confirmed accessible 2026-03-17/18 |
| REQ-010 | OneDrive data (in-scope only) present in the target tenant | BitTitan OneDrive migration; pre-stage 2026-03-24 + delta passes during rollout week; BitTitan unreliable — mopup required (M7) | Done | All OneDrive data migrated; mopup passes required post-cutover (M7) |
| REQ-011 | Users can access their OneDrive from a test endpoint post-cutover | Per-user validation confirmed OneDrive accessible; written hard gate not enforced (D08 deviation) | Done with deviation | OneDrive accessible post-cutover for all users; written acknowledgement gate not enforced (D08) |

---

### SharePoint

| REQ ID | Acceptance Criterion | M365 Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-016 | Required SharePoint sites created in the target tenant | 11 Team sites + 2 Comm sites created in [Client] SPO; all sites recreated as M365 Group-connected Teams sites (D-026) | Done | All sites created and migrated; 2 sites required manual content migration outside BitTitan (D-026) |
| REQ-017 | SharePoint file libraries available and readable | BitTitan SharePoint migration completed; all 15 document library line items migrated; BitTitan unreliable throughout — mopup required (M7) | Done | All libraries migrated; 2 sites required manual content migration; content readable in [Client] SPO |
| REQ-018 | Team/SharePoint permission levels function correctly for test accounts | Permissions re-applied via `Set-DstSharePointPermissions.ps1`; validated post-migration | Done | Permissions applied and validated; M6 issues (shared mailbox mismatches) noted but do not affect SPO permissions |

---

### Cutover

| REQ ID | Acceptance Criterion | M365 Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-033 | Users can authenticate to the new Microsoft 365 tenant | User accounts licensed; MFA configured; domain released; UPNs updated to `@[client-domain]` | Done | All users authenticated successfully post-cutover; MFA enrolment completed at first login |
| REQ-034 | Users can send and receive email | MX DNS cutover to [Client] EOP completed 2026-03-31; all users migrated; forwarding rule active then removed | Done | Email validated for all users during rollout week |
| REQ-035 | Users can access Teams, SharePoint, and OneDrive as applicable | OneDrive and SharePoint migrations complete; Teams accessible; M365 Apps via web browser | Done | All services validated per-user during rollout week |

---

### Documentation and Handover

| REQ ID | Acceptance Criterion | M365 Deliverable | Status | Notes |
|--------|----------------------|-----------------|--------|-------|
| REQ-039 | Migration Design Document updated with all as-built changes | `m365-design-tenant-v01.md` and all delivery docs updated 2026-04-09 with post go-live actuals | Done | As-built pass completed 2026-04-09 |
| REQ-040 | As-built documentation covering M365 migration outcomes delivered | All M365 delivery docs updated: design, summary, 4 runbooks, 2 ref docs, testplan, testcases, validation, acceptance, SOP | Done | Final as-built pass 2026-04-09 |
| REQ-041 | All high and critical issues resolved, or agreed workaround in place | Resolved: domain release (R1), permissions (R2/M3), ERP SMTP (R5), Steel Ops (M1), SharePoint (M2). Deviations: D08 (OneDrive gate), M6 (mailbox mismatches), no pilot phase. Mimecast pending ([Source Tenant]-side) | Done with deviations | No P1 defects outstanding. Deviations documented in validation record |
| REQ-042 | Customer validates systems operational and signs off formally | Per-user validation completed for all ~63 users during rollout week; management sign-off obtained | Done | All users validated; sign-off obtained post go-live |

---

## Outstanding Actions (Post Go-Live Status)

| # | Action | Status | Notes |
|---|--------|--------|-------|
| 1 | Confirm domain release of `[client-domain]` from [Source Tenant] tenant (R1) | ✅ Done 2026-03-31 | Domain released and verified in [Client] |
| 2 | Reduce MX TTL to ≤300s at Netregistry | ✅ Done | Reduced before cutover (M4) |
| 3 | Complete Operations1 + Operations1 [State-1] shared mailbox pre-stage | ✅ Done post-cutover | Migrated via MigrationWiz post go-live (M1) |
| 4 | Add migration admin as Site Collection Admin on all destination SharePoint sites | ✅ Done | Completed before SharePoint migration passes |
| 5 | Confirm BitTitan Shared Document licences; verify credentials; execute SharePoint pre-stage | ✅ Done | Licences activated (I08 resolved); all 15 line items migrated |
| 6 | Execute pilot wave | ❌ Not done — process deviation | No dedicated pilot phase; went directly to production rollout |
| 7 | Execute MX cutover on 2026-03-31 | ✅ Done 2026-03-31 | MX switched; SPF/DKIM/DMARC published; forwarding rule activated |
| 8 | Execute all-user mailbox and OneDrive delta passes during cutover week | ✅ Done | Delta passes completed for all users; BitTitan mopup required (M7) |
| 9 | Enforce per-user OneDrive hard gate | ❌ Gate not enforced (D08) | Written acknowledgements not collected; device resets proceeded without formal confirmation |
| 10 | Recreate mailbox permissions — 1,214 entries (R2) | ✅ Done 2026-03-19 | Applied via `Set-DstSharedMailboxPermissions.ps1` (M3); M6 issues (mismatches, wrong names) resolved post-cutover |
| 11 | Update ERP SMTP relay to [Client] SMTP endpoint (R5) | ✅ Done 2026-03-31 | ERP relay repointed post-MX switch (M5) |
| 12 | Decommission Mimecast | ⏳ Pending | [Source Tenant]-side activity; status not confirmed post go-live |
| 13 | Remove [Source Tenant] forwarding rule | ✅ Done | Removed after all users confirmed migrated |
| 14 | Final as-built pass on all M365 delivery documents | ✅ Done 2026-04-09 | All delivery docs updated with post go-live actuals |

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
| v01 | 2026-03-26 | [Admin 2] | Initial version — M365 acceptance criteria mapped from requirements.md; pre-stage phases complete; cutover and post-migration pending |
| v02 | 2026-04-09 | [Admin 2] | Post go-live update — all criteria updated with actual status; outstanding actions resolved; deviations (D08, pilot sign-off, M6) documented |
