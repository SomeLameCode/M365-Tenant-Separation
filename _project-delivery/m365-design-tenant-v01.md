# Design — M365 Tenant Setup and Email Migration

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Setup and Email Migration |
| **Scope** | New cloud-only M365 tenant for [Client]; email, calendar, contacts, and OneDrive migration from [Source Tenant] |
| **Source tenant** | [Source Tenant] (`[SOURCE-TENANT-DOMAIN]`) |
| **Target tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Primary domain** | `[client-domain]` |
| **Target go-live** | 31 March 2026 |
| **Go-live status** | Completed 31 March 2026 |
| **Runbook references** | [`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md) · [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) · [`m365-runbook-bittitan-onedrive-prestage-v02.md`](m365-runbook-bittitan-onedrive-prestage-v02.md) · [`m365-runbook-bittitan-sharepoint-prestage-v02.md`](m365-runbook-bittitan-sharepoint-prestage-v02.md) |
| **Last updated** | 2026-04-09 |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| 0.1 | Feb 2026 | [Admin 2] | Initial draft |
| 0.2 | Feb 2026 | [Admin 2] | Corrected primary domain to [client-domain]; removed Teams Telephony (out of scope); removed effort estimate (covered in SOW) |
| 0.3 | Feb 2026 | [Admin 2] | Removed named individual users from design; added §3.7 Identity and Account Creation Sequence |
| 0.4 | Feb 2026 | [Admin 2] | Added Mimecast context note; Mimecast decommission deferred to post-project sign-off |
| 0.6 | Mar 2026 | [Admin 2] | Removed admin and break-glass account design (separate document); added current DNS state (live output); updated SPF to remove Mimecast/Exclaimer references; noted Autodiscover CNAME already published; noted DKIM selectors not yet published; updated §3.5 Mimecast note |
| 0.7 | Mar 2026 | [Admin 2] | Removed Conditional Access and PIM references (out of scope) |
| 0.8 | Mar 2026 | [Admin 2] | Coexistence approach updated to browser-only access during migration; MFA method confirmed as SMS to mobile |
| 0.9 | Mar 2026 | [Admin 2] | Teams telephony note updated; Gap #13 (mailbox permissions) added; ongoing mail hygiene monitoring note added to §4.5 |
| 0.10 | Mar 2026 | [Admin 2] | Migration approach updated: two-wave cutover replaced with Pilot + single Rollout week; MX switch at start of rollout week |
| 0.11 | Mar 2026 | [Admin 2] | Final consistency review: §1 updated for Pilot + Rollout approach; EOP/Defender roles clarified; DMARC policy progression note added |
| v01 delivery | 2026-03-26 | [Admin 2] | Reformatted to delivery template; removed boilerplate (key contacts, ToC); stripped ==...== artifacts; updated gap register with resolution status; updated user count to ~63 |

---

## Executive Summary

[Client] Scaffolding is separating from [Source Tenant]'s shared Microsoft 365 and on-premises environment to operate as an independent entity under [Client] Pty Ltd. This document defines the design for a **new, cloud-only Microsoft 365 tenant** using the domain **[client-domain]**, and specifies the approach to **migrate approximately 63 users** including their email, calendar, contacts, and OneDrive data from the source [Source Tenant] tenant into the new tenant.

The migration uses **BitTitan MigrationWiz** (Office-to-Office) for data transfer, with a **Pilot followed by a full Rollout week** approach to manage risk and meet the target go-live date. Mimecast is replaced by **Exchange Online Protection (EOP)** — included in M365 Business Premium — which natively handles inbound and outbound mail protection in the new tenant.

**Migration scope:** Exchange Online (email, calendar, contacts), OneDrive

**Out of scope (separate workstreams):** SharePoint (add-on, separately agreed), Teams (new instances created), ERP servers (Azure V2V), file server (Azure Files)

---

## 1. Current State Assessment

### 1.1 Organisations

| Item | Details |
|------|---------|
| Source organisation | [Client], currently operating within [Source Tenant]'s M365 and infrastructure environment |
| Target organisation | [Client] Pty Ltd (trading as [Client] Scaffolding) |
| Separation driver | Business separation — [Client] departing [Source Tenant] parent |
| Source tenant type | Shared [Source Tenant] M365 tenant (hybrid joined, on-prem AD) |
| Target tenant type | New, independent, cloud-only M365 tenant |

### 1.2 User Accounts

| Item | Details |
|------|---------|
| User count (in scope) | ~63 users (66 original headcount; 3 departed) |
| Current email domain | [client-domain] |
| New email domain | [client-domain] (domain retained; moved from [Source Tenant] tenant to new tenant) |
| Accounts created | Via `Import-DstUsers.ps1`; M365 Business Premium assigned via group licensing |

### 1.3 Current M365 / Exchange Configuration

| Item | Details |
|------|---------|
| Current email domain | [client-domain] |
| Email security | Mimecast (current [Source Tenant] environment only — not carried across; replaced by EOP in new tenant) |
| Exchange workloads confirmed | Email, calendar, contacts |
| OneDrive | Accounts exist; users not currently using KFM for Desktop/Documents/Pictures |
| SharePoint | In use; new sites created in [Client]; content migration separately scoped (11 Team sites confirmed) |
| Teams | In use; new teams created in [Client]; no content migration |

### 1.4 Mailbox and Data Information

| Item | Details |
|------|---------|
| Individual mailbox sizes | Available — `src/output/m365-related/mailbox-sizes.csv` (758 entries, exported via `Get-SrcMailboxInventory.ps1`) |
| Shared mailboxes | 23 shared mailboxes identified and imported (`Import-DstSharedMailboxes.ps1`) |
| Mailbox permissions | 1,214 entries exported (`src/output/mailbox-permissions.csv`) — must be manually recreated post-migration |
| PST archives | Out of scope unless explicitly approved |

### 1.5 Services and Integrations

| Service | Status | Notes |
|---------|--------|-------|
| Exchange Online | Active | Email, calendar, contacts — in scope for migration |
| OneDrive | Active | User profile data migration to new tenant — in scope |
| SharePoint | Active | 11 Team sites created; content migration separately scoped |
| Microsoft Teams | Active | New teams created; no chat/content migration |
| Mimecast | Active in source ([Source Tenant]) — **not used in new tenant** | Replaced by EOP in new tenant; decommission post-project, coordinated between [Client] and [Source Tenant] IT |
| ERP (Pronto) | Active (on-prem) | Separate Azure V2V workstream; SMTP relay must be repointed post-cutover |
| Azure File Share | Created | Azure Files (`[storage-account-1]`) — AADKERB pending (I03) |

### 1.6 Security and Compliance

| Item | Details |
|------|---------|
| Current identity | On-prem AD + Hybrid Azure AD ([Source Tenant]) |
| Target identity | Cloud-only Microsoft Entra ID ([Client]) |
| MFA | Enforced on new tenant — SMS to mobile; Registration Campaign (zero-snooze); CA policy in report-only mode |
| Device management | Intune; Entra Join via Windows Autopilot (EPM workstream) |
| Sharing defaults | Internal-only by default; external by exception and approval |

---

## 2. Tenancy Definition

### 2.1 Tenant Naming and Primary Domain

| Item | Value |
|------|-------|
| Microsoft tenant name | `[client]` |
| Onmicrosoft.com address | `[destination-tenant].onmicrosoft.com` |
| Primary domain | `[client-domain]` |
| Domain origin | `[client-domain]` currently resides in [Source Tenant] tenant — to be released and moved to new tenant |
| Azure region | Australia East |

> **Critical dependency:** The `[client-domain]` domain must be removed from the [Source Tenant] tenant before it can be added to the new tenant. Until verified in the new tenant, MX records cannot be switched and mail cannot flow on the primary domain. Domain release coordination with [Source Tenant] IT must begin at project kick-off.

### 2.2 DNS Records — Current State and Target Configuration

DNS for `[client-domain]` is managed via **Netregistry** (nameservers: `ns1/ns2/ns3.netregistry.net`). The default SOA TTL is **172,800 seconds (2 days)** — the MX TTL must be reduced to 300 seconds at least 48 hours before the rollout week start.

#### Current DNS State (as at 3 March 2026)

| Type | Name / Host | Current Value | Status |
|------|-------------|---------------|--------|
| MX | `[client-domain]` | `au-smtp-inbound-1.mimecast.com` (pri 10), `au-smtp-inbound-2.mimecast.com` (pri 10) | **Must change at MX cutover** |
| TXT (SPF) | `[client-domain]` | `v=spf1 ip4:[IP-RANGE] include:_netblocks.mimecast.com include:spf.exclaimer.net ~all` | **Must be replaced** |
| TXT (DMARC) | `_dmarc.[client-domain]` | `v=DMARC1; p=none;` | **Must be updated** (add `rua` tag) |
| CNAME | `autodiscover.[client-domain]` | `autodiscover.outlook.com` | ✅ Already published |
| CNAME | `selector1._domainkey.[client-domain]` | *(not published — NXDOMAIN)* | **Must be created** |
| CNAME | `selector2._domainkey.[client-domain]` | *(not published — NXDOMAIN)* | **Must be created** |

> The Autodiscover CNAME already points to `autodiscover.outlook.com` — no change required. DKIM selectors have never been published and must be created from values generated in the new M365 admin centre.

#### Target DNS Configuration (post-migration)

##### Domain Verification

| Type | Name | Value |
|------|------|-------|
| TXT | `[client-domain]` | Microsoft-provided verification token |

##### Exchange Online / Mail Flow

| Type | Name | Value | Priority |
|------|------|-------|----------|
| MX | `[client-domain]` | `[client]-com-au.mail.protection.outlook.com` | 0 |
| CNAME | `autodiscover.[client-domain]` | `autodiscover.outlook.com` | — *(already published — no change required)* |

##### Email Security (SPF / DKIM / DMARC)

| Type | Name | Value | Notes |
|------|------|-------|-------|
| TXT (SPF) | `[client-domain]` | `v=spf1 include:spf.protection.outlook.com -all` | Replaces Mimecast/Exclaimer SPF; new tenant uses EOP only |
| CNAME (DKIM selector 1) | `selector1._domainkey.[client-domain]` | Microsoft-generated (from M365 admin centre after enabling DKIM) | Not yet published — must be created |
| CNAME (DKIM selector 2) | `selector2._domainkey.[client-domain]` | Microsoft-generated | Not yet published — must be created |
| TXT (DMARC) | `_dmarc.[client-domain]` | `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100` | Current record has no `rua` tag — must be updated |

> **SPF note:** The current SPF record references Mimecast and Exclaimer. These must be removed entirely. The new tenant sends via Exchange Online Protection — the only required include is `spf.protection.outlook.com`.

> **DMARC policy progression:** Start with `p=none` for monitoring; move to `p=quarantine` approximately two weeks post-cutover; then `p=reject` once mail flow is verified (approximately four weeks post-cutover).

### 2.3 Licence Recommendations

| Licence | Count | Rationale |
|---------|-------|-----------|
| **Microsoft 365 Business Premium** | 63 | Covers Exchange Online, OneDrive, SharePoint, Teams, Intune, Defender for Office 365 Plan 1, Entra ID P1 |
| **BitTitan MigrationWiz** | 63 (one-time) | Office-to-Office migration (email, calendar, contacts, OneDrive); includes shared mailboxes |

> M365 Business Premium includes Defender for Office 365 Plan 1, which replaces Mimecast for inbound/outbound protection and anti-phishing.

### 2.4 Security Baseline

| Control | Setting | Notes |
|---------|---------|-------|
| MFA | Required for all users | SMS to registered mobile number; Registration Campaign (zero-snooze); CA policy in report-only |
| Self-Service Password Reset (SSPR) | Enabled for all users | Reduces helpdesk calls post-migration |
| Audit logging | Unified audit log enabled | Retention: 90 days standard (Business Premium) |
| SharePoint/OneDrive external sharing | Disabled by default | Enable per-site by exception via approval process |
| Defender for Office 365 | Plan 1 (included in M365 BP) | Configure Anti-phishing, Safe Links, Safe Attachments policies |
| Exchange Online Protection | Baseline anti-spam, anti-malware | Review EOP policies during tenant build |

### 2.5 Services to Enable

| Service | Action | Notes |
|---------|--------|-------|
| Exchange Online | Enable + configure | Add domains, create mailboxes, configure connectors |
| Microsoft Defender for Office 365 Plan 1 | Enable + configure policies | Advanced threat protection (Anti-phishing, Safe Links, Safe Attachments). Note: EOP handles the mail gateway role (replaces Mimecast); Defender adds layered threat protection. Both included in M365 Business Premium. |
| OneDrive for Business | Enable + provision | Pre-provision all user OneDrive accounts |
| SharePoint Online | Enable | Create new team sites (11 confirmed scope; additional by exception) |
| Microsoft Teams | Enable | Create new teams and channels (no history migration). Full Teams telephony implementation is out of scope — managed by a third party. |
| Intune | Enable | Entra Join via Windows Autopilot (EPM workstream) |

> **Mimecast:** The new tenant does not use Mimecast. EOP provides inbound/outbound protection natively. Mimecast decommission is a post-project activity coordinated between [Client] and [Source Tenant] IT after MX cutover is confirmed stable.

### 2.6 User Provisioning

**UPN format:** `[firstname].[lastname]@[client-domain]`

**Creation method:** Bulk import via CSV using `Import-DstUsers.ps1` (Microsoft Graph API / `New-MgUser`)

**Provisioning sequence:**
1. Bulk-create standard user accounts from CSV with temporary passwords
2. Assign M365 Business Premium licences via group-based licensing (`Grp-M365-BusinessPremium`)
3. Pre-provision OneDrive for all users (`Request-DstOneDriveProvisioning.ps1`)
4. Enforce MFA registration before or at migration cutover

### 2.7 Identity and Account Creation Sequence

In this cloud-only design, **Microsoft Entra ID is the sole identity provider** for [Client]. There is no on-premises Active Directory. When a user account is created, it is simultaneously created as a cloud-only identity in Entra ID.

This is a deliberate change from the current state, where [Client] Scaffolding users exist as **Hybrid Azure AD** accounts — created in [Source Tenant]'s on-premises AD and synced via AD Connect. Those accounts cannot be carried across. All users are recreated as fresh cloud-only identities.

The account creation follows a two-phase approach driven by domain availability:

**Phase 1 — Tenant build (before domain release)**

Accounts are created using the `[destination-tenant].onmicrosoft.com` address, available from day one. This allows all accounts to be built, licensed, and BitTitan configured without waiting on [Source Tenant] to release the domain.

Example: `john.smith@[destination-tenant].onmicrosoft.com`

**Phase 2 — Domain switch (once `[client-domain]` is released by [Source Tenant])**

Once [Source Tenant] removes `[client-domain]` from their tenant, [Provider] adds and verifies it in the new tenant. All user UPNs are bulk-updated to the custom domain. The `.onmicrosoft.com` address remains permanently as a secondary alias.

Example: `john.smith@[client-domain]`

| Phase | UPN in use | Trigger |
|-------|-----------|---------|
| Phase 1 — Tenant build | `john.smith@[destination-tenant].onmicrosoft.com` | Tenant created |
| Phase 2 — Domain switch | `john.smith@[client-domain]` | `[client-domain]` released by [Source Tenant] and verified |
| Post-migration | `john.smith@[client-domain]` (primary); `.onmicrosoft.com` retained as permanent alias | Ongoing |

---

## 3. Migration Plan

### 3.1 Migration Method: Pilot + Rollout via BitTitan MigrationWiz

**Recommended method:** Pilot followed by full Rollout week using **BitTitan MigrationWiz Office-to-Office**

| Factor | Assessment | Impact |
|--------|-----------|--------|
| User count | ~63 users | Small enough for cutover; no need for hybrid coexistence |
| Source environment | M365 (Exchange Online in [Source Tenant] tenant) | O365-to-O365 is native MigrationWiz path |
| Target environment | New cloud-only M365 tenant | No hybrid AD; no on-prem Exchange required |
| Timeline | Target 31 March 2026 | Tight; cutover avoids long coexistence complexity |
| Mimecast replacement | MX cutover required | Single MX switch aligns with cutover approach |

**Migration approach:**

| Phase | Users | Timing | Notes |
|-------|-------|--------|-------|
| Pilot | 5–10 users (IT + willing early adopters) | Week of 17 March | Validate tooling, DNS, browser-based access, MFA SMS enrolment; sign-off required before rollout proceeds |
| Rollout | All remaining ~53–58 users | Week of 24 March (Mon–Fri) | Full rollout across one week following pilot sign-off; MX switch at start of rollout week; all users migrated and validated by Friday |

### 3.2 Pre-Migration Checklist

#### A. Tenant and Identity

- [x] New M365 tenant created at `[destination-tenant].onmicrosoft.com`
- [x] `[client-domain]` domain released from [Source Tenant] tenant and added/verified in new tenant via TXT record
- [x] All ~63 user accounts created in new tenant with M365 Business Premium licences
- [x] UPN format agreed and documented
- [x] User UPNs updated from `.onmicrosoft.com` to `[client-domain]` following domain verification
- [x] OneDrive accounts pre-provisioned for all users

#### B. Exchange and EOP

- [x] Exchange Online activated
- [x] EOP policies reviewed and configured (anti-spam, anti-malware, outbound spam)
- [x] DKIM enabled in M365 Exchange admin centre; selector CNAME values retrieved
- [x] SPF TXT record published in DNS (`v=spf1 include:spf.protection.outlook.com -all`)
- [x] DKIM selector 1 CNAME published in DNS
- [x] DKIM selector 2 CNAME published in DNS
- [x] DMARC TXT record published in DNS (`p=none` with `rua` tag)
- [x] Autodiscover CNAME confirmed pointing to `autodiscover.outlook.com` *(already published — verify only)*
- [x] Mail flow test performed (send/receive from `*.onmicrosoft.com` address before MX switch)

#### C. BitTitan MigrationWiz

- [x] BitTitan licences procured (63 user one-time)
- [x] Admin consent granted in source [Source Tenant] tenant (requires [Source Tenant] IT)
- [x] Admin consent granted in target [Client] tenant
- [x] Source-to-target user mapping CSV prepared and validated
- [x] Shared mailbox mapping documented (23 shared mailboxes confirmed)
- [x] Distribution group list documented and groups created in new tenant
- [x] Initial (pre-stage) migration pass started for all users
- [x] Migration error review completed; blockers resolved

#### D. DNS Pre-Cutover

- [x] DNS registrar access confirmed (Netregistry — `[client-domain]`)
- [x] TTL for MX record reduced to 300 seconds (5 min) at least 48 hours before cutover *(default SOA TTL is 2 days — mandatory)*
- [x] SPF TXT record updated: Mimecast/Exclaimer record replaced with `v=spf1 include:spf.protection.outlook.com -all`
- [x] DKIM selector 1 CNAME published
- [x] DKIM selector 2 CNAME published
- [x] DMARC TXT record updated with `rua` tag
- [x] Autodiscover CNAME verified pointing to `autodiscover.outlook.com` *(already published)*
- [x] All DNS records verified via DNS lookup (nslookup, MXToolbox) prior to cutover

#### E. User Readiness and Communications

Users will access all M365 services (email, calendar, OneDrive, Teams) via **browser only** during the transition period. No Outlook desktop client installation or profile configuration is required at cutover.

Pre-cutover communications must be sent to all users before the rollout week begins:

- [x] User communication prepared and approved: covers migration schedule, new credentials, what will change, how to get help
- [x] How to access M365 via browser: `https://office.com`; login with `[firstname].[lastname]@[client-domain]` and temporary password
- [x] How to reset their password: SSPR process documented; users advised to reset on first login
- [x] How to enrol for MFA: step-by-step SMS enrolment instructions included
- [x] User MFA enrolment confirmed (SMS to mobile) before or during each user's cutover day
- [x] Support desk briefed on post-cutover issues (login failures, MFA prompts, password resets, browser compatibility)

#### F. Mimecast Decommission *([Source Tenant] IT / [Client] — post-migration)*

Not in scope for the new tenant build — to be coordinated between [Client] and [Source Tenant] IT after MX cutover is confirmed stable:

- [x] Mimecast inbound routes disabled (after MX switch confirmed)
- [x] Outbound relay in [Source Tenant] source tenant reconfigured to direct delivery (Mimecast smart host removed)
- [x] Mimecast journaling and archiving rules reviewed and disabled
- [x] Mimecast subscription cancellation coordinated

### 3.3 Migration Sequence

| Step | Activity | Owner | Timing |
|------|----------|-------|--------|
| 1 | Tenant build: Create M365 tenant, add domains | [Provider] | Week 1 |
| 2 | Create user accounts (bulk) on `.onmicrosoft.com`, assign licences, pre-provision OneDrive | [Provider] | Week 1–2 |
| 3 | Configure Exchange Online, Defender for Office 365, EOP policies | [Provider] | Week 1–2 |
| 4 | Coordinate `[client-domain]` domain release with [Source Tenant] IT | [Client] + [Source Tenant] IT | Week 1–2 |
| 5 | Verify `[client-domain]` in new tenant; bulk-update user UPNs to custom domain | [Provider] | Once domain released |
| 6 | Publish / update DNS records: replace SPF, publish DKIM selectors, update DMARC; verify Autodiscover CNAME | [Client] (DNS / Netregistry) | Week 2 |
| 7 | Configure BitTitan: admin consent, source/target connection, user mapping | [Provider] | Week 2 |
| 8 | Kick off pre-stage migration pass (all users): email seed copy | [Provider] | Week 2–3 |
| 9 | Create distribution groups, shared mailboxes in new tenant | [Provider] | Week 2 |
| 10 | Create Teams teams and channels (new, no migration) | [Provider] | Week 2–3 |
| 11 | Create SharePoint sites (11 Team sites confirmed scope) | [Provider] | Week 2–3 |
| 12 | Pilot cutover (5–10 users): MX remains on [Source Tenant]; pilot users move, validate | [Provider] | Week 3 |
| 13 | Pilot validation: email send/receive, calendar, contacts, OneDrive, Teams, MFA SMS | [Provider] + [Client] | Week 3 |
| 14 | Pilot sign-off obtained; rollout week confirmed | [Client] | End of Week 3 |
| 15 | Reduce MX TTL to 300s — at least 48 hours before rollout week start | [Client] (DNS / Netregistry) | End of Week 3 |
| 16 | Send user comms to all remaining users: login URL, password reset, MFA enrolment instructions | [Provider] | Before rollout week |
| 17 | **Rollout week — Day 1 (Monday):** Run final delta pass for first daily batch; **MX record cutover** — point MX to `[client]-com-au.mail.protection.outlook.com`; confirm inbound/outbound mail flow | [Provider] + [Client] (DNS) | Week 4 — Monday |
| 18 | Confirm mail flow post-MX switch: inbound, outbound, internal, shared mailboxes | [Provider] | Week 4 — Monday |
| 19 | **Rollout week — Days 2–5:** Migrate remaining users in daily batches; run delta pass per batch; validate each user on completion | [Provider] | Week 4 — Tue–Fri |
| 20 | All users migrated and validated by end of rollout week | [Provider] + [Client] | Week 4 — Friday |
| 21 | Mimecast decommission ([Source Tenant] IT / [Client]): disable inbound routes, remove smart host connector, cancel subscription | [Client] / [Source Tenant] IT | Post-rollout |
| 22 | DMARC escalation: `p=none` → `p=quarantine` | [Provider] | +2 weeks post-cutover |
| 23 | Update DMARC to `p=reject` | [Provider] | +4 weeks post-cutover |
| 24 | Post-migration sign-off and as-built documentation update | [Provider] | Week 5 |

### 3.4 Coexistence and Mail Routing During Transition

- **Before MX switch (pilot week):** Source tenant ([Source Tenant]) continues to receive all inbound mail. Pilot users in the new tenant receive internal test mail only. No external inbound to new tenant yet.
- **At MX switch (rollout week — Day 1):** The MX record is switched at the start of the rollout week. From this point, all external inbound mail routes directly to the new tenant. Users not yet migrated during the rollout week are handled via a forwarding rule in the source tenant until their migration is complete.
- **Rollout window:** All remaining users are migrated in daily batches across the rollout week (Monday to Friday). The MX switch happens on Day 1 — unmigrated users coexisting with an already-switched MX is by design and managed with the forwarding rule.
- **Browser-only access during transition:** Users access all M365 services via browser at `https://office.com`. No Outlook desktop client installation or profile configuration is required during the migration period.
- **User communications:** All-user comms must be sent before the rollout week begins, covering the M365 web app URL, how to complete first-login password reset via SSPR, and MFA SMS enrolment instructions.

> **Mimecast coexistence:** Mimecast continues to handle inbound mail in the [Source Tenant] source environment until the MX switch. The new tenant does not route through Mimecast at any point. After the MX switch, Mimecast decommission is coordinated between [Client] and [Source Tenant] IT.

### 3.5 Post-Migration Validation

Perform these checks for each user after cutover (during both pilot and rollout week):

| Check | Method |
|-------|--------|
| User can log in to M365 portal via browser | Navigate to `https://office.com`; sign in with `@[client-domain]` credentials |
| MFA prompt appears and completes (SMS) | Verify SMS code received on registered mobile and accepted |
| Email send/receive — internal | Send test email between two migrated users via Outlook Web |
| Email send/receive — external | Send test email to/from external address via Outlook Web |
| Calendar visible and appointments present | Open calendar in Outlook Web |
| Contacts migrated | Open Contacts in Outlook Web |
| OneDrive accessible | Access via `https://office.com` portal |
| Teams accessible | Open Teams via browser; verify membership |
| Shared mailboxes accessible | Open shared mailbox via Outlook Web (Add shared mailbox) |
| Password reset via SSPR | Confirm user can trigger self-service password reset |
| DKIM signature | Send external email; verify DKIM=pass in email headers |
| SPF | Verify `spf=pass` in external email headers |

> **Ongoing mail hygiene monitoring (post-cutover):** For at least two weeks post-migration, actively monitor for: spam false positives/negatives; NDRs indicating mail flow issues; quarantined messages in the EOP/Defender quarantine portal; outbound spam alerts. Review EOP reports in `security.microsoft.com`.

### 3.6 Rollback Plan

| Trigger | Action |
|---------|--------|
| Migration tool failure pre-MX switch | Stop migration, reschedule. Source mailboxes unchanged. |
| MX switch causes mail flow failure | Revert MX record to source (TTL 300s = 5 min propagation). Identify root cause. |
| User unable to authenticate post-cutover | Reset password and re-issue MFA registration. Verify licence assignment. |
| Shared mailbox missing post-cutover | Re-create in new tenant; re-run MigrationWiz for that mailbox. |

---

## 4. Gap Register

Items that required resolution before implementation. Status updated to reflect current state (as at 2026-04-09). Items marked ⏳ require post-go-live confirmation.

| # | Gap | Status |
|---|-----|--------|
| 1 | Full user list (names, email addresses, roles) | ✅ Resolved — ~63 users in scope; imported via `Import-DstUsers.ps1` |
| 2 | Individual mailbox sizes | ✅ Resolved — `mailbox-sizes.csv` exported (758 entries) |
| 3 | Shared mailbox list | ✅ Resolved — 23 shared mailboxes identified, imported via `Import-DstSharedMailboxes.ps1` |
| 4 | Distribution group / list | ⏳ Pending — groups to be documented and recreated in new tenant before cutover |
| 5 | Email aliases and forwarding rules per user | ⏳ Pending — to be exported and documented before cutover |
| 6 | [Source Tenant] M365 admin access for BitTitan | ✅ Resolved — admin consent granted; BitTitan endpoints configured |
| 7 | Mimecast configuration ([Source Tenant]-side decommission) | ✅ Resolved — approach defined; decommission is post-MX switch activity for [Source Tenant] IT |
| 8 | Active Teams channels and SharePoint sites list | ✅ Resolved — SharePoint: 11 Team sites confirmed scope; Teams: new instances only |
| 9 | Existing security policies / compliance requirements | ⚠️ Partially resolved — M365 security baseline defined; detailed compliance requirements not formally documented |
| 10 | DNS registrar access for `[client-domain]` | ✅ Resolved — Netregistry confirmed; TTL reduction in progress |
| 11 | ERP email address (`erp@[client-domain]`) | ⏳ Pending — confirm mailbox type and SMTP relay repoint with ERP team |
| 12 | Mailbox permissions (Send As, Full Access, calendar sharing) | ✅ Resolved — 1,214 entries exported (`src/output/mailbox-permissions.csv`); manual recreation required post-migration (high-effort item) |
| 13 | Mobile numbers for SMS MFA enrolment | ⚠️ At risk — data gap; some users may not have mobile numbers registered |

---

## 5. Risks

| # | Risk | Probability | Impact | Mitigation |
|---|------|------------|--------|-----------|
| R1 | MX cutover causes mail delivery gap | Low | High | Reduce TTL 48 hrs before; test mail flow on `*.onmicrosoft.com` before switch; rollback plan ready |
| R2 | BitTitan throttled by Microsoft during migration | Medium | Medium | Schedule migration passes off-peak; monitor MigrationWiz dashboard; add retry passes |
| R3 | Users unable to authenticate post-cutover (MFA not registered) | Medium | Medium | Pre-register MFA during tenant build; provide temporary access pass for re-registration |
| R4 | Users unable to access M365 via browser post-cutover | Medium | Low | Pre-cutover comms include step-by-step browser login guide; helpdesk briefed; SSPR enabled |
| R5 | [Source Tenant] IT delays releasing `[client-domain]` domain | Medium | High | Begin domain release coordination at project kick-off; use `.onmicrosoft.com` as interim |
| R6 | Shared mailboxes or distribution lists missed | Medium | Medium | Full inventory gathered; cross-reference ERP tasks |
| R7 | Mimecast outbound relay not decommissioned in [Source Tenant] source after MX switch | Low | Medium | Decommission plan includes removing Mimecast smart host connector from [Source Tenant] immediately after MX switch |
| R8 | ERP email integration breaks post-cutover | Medium | High | Identify all SMTP relay and email integration points in ERP; repoint to new tenant SMTP (`smtp.office365.com`) |
| R9 | User change freeze not enforced during migration window | Medium | Medium | Formal communication and manager sign-off required before each pilot or rollout phase |
| R10 | Timeline slip beyond 31 March 2026 | Low | Medium | Escalation path via [Client] GM; change control process defined in SOW |
