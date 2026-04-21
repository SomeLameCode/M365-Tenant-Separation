# M365 Tenant Setup & Email Migration — Design Summary

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | Quick-reference condensing all key design decisions, constraints, risks, and technical caveats for the [Client] M365 tenant separation |
| **Related docs** | [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

> This document condenses the key design decisions, constraints, risks, and technical caveats from the full design. Not a replacement for [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md).

---

## 1. Scope & Context

- **~63 users** separating from [Source Tenant]'s shared M365 and on-premises environment into a new, independent, **cloud-only Microsoft 365 tenant** under [Client] Pty Ltd.
- **Target domain:** `[client-domain]` (retained from [Source Tenant] — must be released and re-verified in new tenant; critical path dependency).
- **Target go-live:** 31 March 2026 (accelerated timeline).
- **Migration scope:** Exchange Online (email, calendar, contacts) + OneDrive for Business + SharePoint site content (add-on workstream — 11 Team sites confirmed 2026-03-23; see `src/input/SharepointSitesToMigrate.csv`).
- **Out of scope:** Teams history/chat migration, Communication sites (deferred), ERP servers (Azure V2V), file server (Azure Files). Teams will have new instances created — no content carried across.
- **Teams telephony:** Configuration to mirror current [Source Tenant] setup. Full telephony implementation is out of scope — managed by a third party.
- **Delivery partner:** [Provider] using BitTitan MigrationWiz (Office-to-Office).

---

## 2. Migration Method & Strategy

- **Approach:** Pilot followed by a full Rollout week using **BitTitan MigrationWiz Office-to-Office**.
  - Alternatives considered: hybrid migration, native M365 tooling — both rejected given small user count (~63), cloud-only target, and tight timeline.
- **Two-pass migration strategy:**
  - **Pre-Stage pass** — bulk data seeded ahead of cutover for all users (email, calendar, contacts, OneDrive).
  - **Delta pass** — executed per daily batch during the rollout week to capture changes since the pre-stage.
- **Migration phases:**

  | Phase | Users | Target Week | Notes |
  |-------|-------|-------------|-------|
  | Pilot | 5–10 (IT + early adopters) | Week of 17 March 2026 | Validate tooling, DNS, browser access, MFA SMS; sign-off required before rollout |
  | Rollout | All remaining ~58 users | Week of 24 March 2026 (Mon–Fri) | MX switch on Day 1; all users migrated and validated by Friday 28 March |

- **MX switch occurs on Day 1 of the rollout week.** Users not yet migrated during the rollout week are handled via a forwarding rule from the source tenant — this coexistence window is by design.
- BitTitan requires **admin consent and delegated permissions in both source ([Source Tenant]) and destination ([Client]) tenants** — [Source Tenant] IT cooperation is a prerequisite.

---

## 3. Domain & DNS Strategy

- `[client-domain]` currently resides in the [Source Tenant] tenant and **must be released by [Source Tenant] IT before it can be added to the new tenant.** This is a **critical path dependency** — coordination must start at project kick-off.
- **DNS registrar:** Netregistry (`ns1/ns2/ns3.netregistry.net`). Default SOA TTL is 2 days — MX TTL must be explicitly reduced to 300 seconds at least 48 hours before rollout week start.
- **Two-phase UPN approach** to avoid blocking tenant build on domain release:
  - **Phase 1 (Week 1):** All accounts created under `[destination-tenant].onmicrosoft.com` — available immediately, no DNS dependency.
  - **Phase 2 (post-domain release):** All user UPNs bulk-updated to `[client-domain]`. The `.onmicrosoft.com` address is permanently retained as a secondary alias.
- **Current DNS state (as at 3 March 2026):**

  | Record | Current Value | Action Required |
  |--------|---------------|-----------------|
  | MX | Mimecast (`au-smtp-inbound-1/2.mimecast.com`) | Switch to EOP at rollout Day 1 |
  | SPF | Includes Mimecast + Exclaimer | Replace entirely |
  | DMARC | `p=none` — no `rua` tag | Update — add `rua` tag |
  | Autodiscover CNAME | `autodiscover.outlook.com` | ✅ Already correct — verify only |
  | DKIM selector 1 & 2 | Not published (NXDOMAIN) | Create from M365 admin centre |

- **Target DNS records (post-migration):**
  - MX → `[client]-com-au.mail.protection.outlook.com`
  - SPF → `v=spf1 include:spf.protection.outlook.com -all` *(Mimecast and Exclaimer includes removed)*
  - DKIM selectors 1 & 2 → Microsoft-generated CNAMEs from M365 Exchange admin centre
  - DMARC → `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100`
- **DMARC escalation path:** `p=none` (monitoring at go-live) → `p=quarantine` (+2 weeks) → `p=reject` (+4 weeks post-cutover).

---

## 4. Identity Architecture

- **Cloud-only Entra ID is the sole identity provider** for [Client] — no on-premises Active Directory in the new tenant.
- All users must be **recreated as fresh cloud-only identities** in the new tenant. [Source Tenant] Hybrid Azure AD accounts cannot be migrated — they belong to [Source Tenant]'s tenant and sync relationship.
- **UPN format:** `[firstname].[lastname]@[client-domain]`
- **Admin account and break-glass account provisioning** are out of scope for this document — handled by a separate team under a dedicated document.
- No AD Connect, no hybrid sync, no on-premises directory dependency.

---

## 5. Security Baseline

- **MFA:** Required for all users from day one. Method: **SMS text message to registered mobile number**. Users prompted to register mobile on first login.
- **SSPR (Self-Service Password Reset):** Enabled for all users — users advised to reset their temporary password on first login via browser.
- **Exchange Online Protection (EOP):** Baseline anti-spam and anti-malware policies configured during tenant build. EOP replaces Mimecast as the inbound/outbound mail gateway.
- **Defender for Office 365 Plan 1** (included in M365 Business Premium): Provides layered threat protection on top of EOP — Anti-phishing, Safe Links, Safe Attachments. *Must be configured and validated before MX cutover.*
- **Audit logging:** Unified audit log enabled; 90-day retention (standard under Business Premium).
- **SharePoint/OneDrive external sharing:** Disabled by default; enabled per site by exception and approval.
- **Conditional Access and PIM** are out of scope for this document — handled separately.

---

## 6. Mimecast Transition

- **Mimecast is the current MX gateway and outbound smart host relay** for `[client-domain]` in the [Source Tenant] environment — inbound mail does not go directly to Exchange Online today.
- The **new tenant does not use Mimecast.** EOP (included in M365 Business Premium) provides equivalent inbound/outbound protection natively.
- Mimecast decommission is a **post-project activity**, coordinated between [Client] and [Source Tenant] IT after MX cutover is confirmed stable. Key steps: disable Mimecast inbound routes; remove outbound smart host connector from [Source Tenant] source tenant; cancel subscription.

---

## 7. User Access & Transition Communications

- **Browser-only access during transition:** All users access M365 services (Outlook Web, OneDrive, Teams, SharePoint) via browser at `https://office.com`. No Outlook desktop client installation or profile configuration is required.
- **Pre-rollout comms must cover three things for every user:**
  1. **How to access the web app** — `https://office.com`, login with `@[client-domain]` credentials and temporary password
  2. **How to reset their password** — via SSPR on first login; step-by-step instructions provided
  3. **How to enrol for MFA** — prompted on first login to register mobile number for SMS code; step-by-step instructions provided
- Comms must be sent and confirmed **before the rollout week begins**. Support desk must be briefed before each phase.

---

## 8. Coexistence & Mail Routing During Transition

- **Before MX switch (pilot week):** [Source Tenant] tenant continues to receive all inbound mail. Pilot users can receive internal test mail only (via `.onmicrosoft.com`). No external inbound to new tenant yet.
- **At MX switch (rollout week — Day 1):** All external inbound routes to new tenant. A forwarding rule in the source tenant handles mail for users not yet migrated during the rollout week — this coexistence window is intentional and lasts for the duration of the rollout week.
- **Post-rollout:** Once all users are migrated, the forwarding rule is removed and Mimecast decommission activities begin.

---

## 9. Services Enabled in New Tenant

| Service                        | Action                 | Key Note                                                                                              |
| ------------------------------ | ---------------------- | ----------------------------------------------------------------------------------------------------- |
| Exchange Online                | Enable + configure     | Add domains, create mailboxes and shared mailboxes, configure connectors                              |
| EOP                            | Configure policies     | Replaces Mimecast as mail gateway; anti-spam and anti-malware; configure before MX cutover            |
| Defender for Office 365 Plan 1 | Enable + configure     | Advanced threat protection layer on top of EOP; included in M365 Business Premium                     |
| OneDrive for Business          | Enable + pre-provision | All user OneDrive accounts pre-provisioned via PowerShell (`Request-SPOPersonalSite`)                 |
| SharePoint Online              | Enable + migrate       | 11 Team sites migrated via BitTitan (add-on workstream confirmed 2026-03-23); Communication sites deferred |
| Microsoft Teams                | Enable                 | New teams and channels only; no chat or content migration; telephony mirrors [Source Tenant] setup (third party) |
| Intune                         | Enable                 | Entra Join + device policy deployment                                                                 |

---

## 10. Licensing

| Product | Count | Notes |
|---------|-------|-------|
| Microsoft 365 Business Premium | 60 (confirm) | Covers Exchange Online, OneDrive, SharePoint, Teams, Intune, Defender for Office 365 Plan 1, Entra ID P1 (~$33/user/month est.) |
| BitTitan MigrationWiz | 70 (one-time) | Office-to-Office migration (email, calendar, contacts, OneDrive); includes shared mailboxes (~$100/user est.) |

---

## 11. Key Information Gaps (Pre-Implementation Blockers)

> These items are missing from the source vault and **must be resolved before implementation can proceed.**

| # | Gap | Impact |
|---|-----|--------|
| 1 | ~~Full user list (names, email addresses, roles)~~ | ✅ Resolved — 66 in-scope users; accounts created via `Import-DstUsers.ps1` |
| 2 | ~~Individual mailbox sizes~~ | ✅ Resolved — `src/output/m365-related/mailbox-sizes.csv` (758 entries). BitTitan duration/bandwidth estimate still required. |
| 3 | ~~Shared mailbox list (names, addresses, members, sizes)~~ | ✅ Resolved — 23 shared mailboxes exported (`Get-SrcSharedMailboxExport.ps1`); created in [Client] via `Import-DstSharedMailboxes.ps1` |
| 4 | ~~Distribution group / list inventory~~ | ✅ Resolved — 90 distribution groups exported (`Get-SrcMailboxInventory.ps1`) |
| 5 | Email aliases and per-user forwarding rules | Aliases not ported; forwarding not replicated |
| 6 | **Mailbox privileges and permissions** — Send As, Send on Behalf, Full Access; calendar permissions; shared mailbox access permissions | Not migrated by BitTitan — must be manually recreated; missing permissions cause functional issues post-cutover |
| 7 | ~~Source tenant admin access ([Source Tenant] M365 Global Admin or delegated)~~ | ✅ Resolved — source tenant access confirmed; BitTitan source connection configured |
| 8 | Mimecast configuration (connectors, journaling, outbound relay — [Source Tenant] side) | Required for [Source Tenant]-side decommission |
| 9 | Active Teams channels and SharePoint sites inventory | Cannot determine minimum viable instances to recreate |
| 10 | Existing security policies / compliance requirements | May miss regulatory or industry obligations |
| 11 | DNS registrar access — confirmed as **Netregistry** | Credentials / delegated access needed to publish DNS records |
| 12 | **Mobile numbers for MFA SMS enrolment** — all users need a current mobile number on record | Users without a number cannot complete MFA; will be locked out at first login |
| 13 | ERP email address (`erp@[client-domain]`) | Service mailbox may be missed; ERP email integration may break post-cutover |

---

## 12. Risks

| # | Risk | Prob. | Impact | Mitigation |
|---|------|-------|--------|------------|
| R1 | MX cutover causes mail delivery gap | Low | High | Reduce TTL 48 hrs before rollout start; test on `.onmicrosoft.com` before switch; rollback plan ready |
| R2 | BitTitan throttled by Microsoft during migration | Medium | Medium | Off-peak scheduling; monitor dashboard; add retry passes |
| R3 | Users unable to authenticate post-cutover (MFA SMS not registered) | Medium | Medium | Collect mobile numbers before go-live; brief helpdesk; SSPR enabled |
| R4 | Users unable to access M365 via browser (unfamiliarity, login issues) | Medium | Low | Pre-cutover comms include step-by-step browser login guide; helpdesk briefed; SSPR enabled |
| R5 | [Source Tenant] IT delays releasing `[client-domain]` domain | Medium | High | Begin domain release coordination at project kick-off; use `.onmicrosoft.com` as interim |
| R6 | Shared mailboxes / distribution lists missed | Medium | Medium | Full inventory in pre-migration analysis; cross-reference ERP tasks |
| R7 | Mimecast not decommissioned cleanly in [Source Tenant] source post-cutover | Low | Medium | Decommission plan: remove smart host connector immediately after MX switch confirmed; coordinated with [Source Tenant] IT |
| R8 | ERP email integration breaks post-cutover | Medium | High | Identify all SMTP relay and integration points in ERP; repoint to new tenant SMTP before cutover |
| R9 | User change freeze not enforced during migration | Medium | Medium | Formal communication and manager sign-off required before each pilot or rollout phase |
| R10 | Timeline slip beyond 31 March 2026 | Low | Medium | Escalation path via [Client] GM; change control process defined in SoW |

---

## 13. Rollback Plan

| Trigger | Action |
|---------|--------|
| Migration tool failure pre-MX switch | Stop migration, reschedule; source mailboxes unchanged |
| MX switch causes mail flow failure | Revert MX to source tenant (TTL 300s = 5 min propagation); identify root cause |
| User unable to authenticate post-cutover | Reset password and re-issue MFA registration; verify licence assignment |
| Shared mailbox missing post-cutover | Re-create in new tenant; re-run MigrationWiz for that mailbox |

---

## 14. Post-Migration Validation Checklist

Per-user checks performed after cutover (during both pilot and rollout week):

- User can log in to `https://office.com` with `[client-domain]` UPN
- MFA SMS prompt appears and completes (code received on mobile)
- Password reset via SSPR confirmed working
- Email send/receive — internal and external via Outlook Web
- Calendar visible and appointments present
- Contacts migrated and accessible
- OneDrive accessible via portal
- Teams accessible via browser; team membership confirmed
- Shared mailboxes accessible via Outlook Web
- DKIM signature validates (`dkim=pass`) in external email headers
- SPF validates (`spf=pass`) in external email headers
- **Ongoing mail hygiene monitoring** (post-cutover, minimum 2 weeks): actively monitor spam, NDRs, quarantined messages, outbound spam alerts, and mail flow rule effectiveness via Microsoft 365 Defender portal (`security.microsoft.com`)

---

