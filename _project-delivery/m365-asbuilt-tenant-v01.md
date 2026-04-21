# M365 Tenant — As-Built Record
## [Client] (`[destination-tenant].onmicrosoft.com`)

**Document ID:** m365-asbuilt-tenant-v01
**Workstream:** M365 Tenant Setup and Email Migration
**Doctype:** As-Built
**Version:** 1.2
**Status:** DONE
**Go-live date:** 2026-03-31
**Prepared by:** [Provider] ([Admin 2])
**Last updated:** 2026-04-17

---

> **Scope note:** This document records the as-deployed configuration of the [Client] Microsoft 365 tenant following the separation of [Client] Scaffolding from the [Source Tenant] shared M365 environment. It covers tenant identity, Exchange Online, email security, OneDrive, SharePoint, Teams, migration method, and post-go-live status. Intended for customer handover and audit purposes. Source of truth for the deployed state as at 2026-04-17.
>
> **Azure infrastructure** is documented separately in `azr-asbuilt-infrastructure-v01.md`.
> **Device migration (Autopilot/Intune)** is documented separately in the EPM workstream.

---

## Open Items — Post-Go-Live

| ID      | Priority | Item                                                                                                                   | Owner                 | Status                            |
| ------- | -------- | ---------------------------------------------------------------------------------------------------------------------- | --------------------- | --------------------------------- |
| M-OI-01 | Medium   | Mimecast decommission — disable [Source Tenant] inbound routes, remove smart host connector, cancel subscription                  | [Client] / [Source Tenant] IT  | Pending                           |
| M-OI-02 | Medium   | DMARC policy progression — escalate from `p=none` to `p=quarantine` (~2 weeks post-cutover) then `p=reject` (~4 weeks) | [Provider] / [Client] | In progress (see §5.4)            |
| M-OI-03 | Low      | BitTitan mopup passes — OneDrive and SharePoint reliability issues during migration required mopup passes              | [Provider]              | Mopup completed                   |
| M-OI-04 | Low      | MigrationWiz app registrations cleanup — migration complete; remove both app registrations from [Source Tenant] and [Client] tenants to reduce attack surface     | [Client]            | Pending                           |
| M-OI-05 | Low      | Mailbox aliases and forwarding rules — user-level aliases and forwarding rules from [Source Tenant] source not migrated           | [Client]            | Out of scope; action by exception |

---

## 1. Executive Summary

[Client] Scaffolding ([Client] Pty Ltd) has been separated from the [Source Tenant] shared Microsoft 365 environment into a new, independent, cloud-only Microsoft 365 tenant. The separation involved migrating 66 user mailboxes from [Source Tenant], 23 shared mailboxes, OneDrive data for 66 users, and SharePoint content across 13 sites, using BitTitan MigrationWiz as the migration engine. Six additional users from the [Source Tenant] tenant were migrated into [Client] post-go-live following the same process as the go-live cohort, bringing the total licensed user count to 72 as at 2026-04-17. The primary domain `[client-domain]` was released from the [Source Tenant] tenant and transferred to the new tenant on 31 March 2026 — the same day as the MX cutover.

### 1.1 Tenant Overview

| Item | Value |
|------|-------|
| Organisation | [Client] Pty Ltd (trading as [Client] Scaffolding) |
| Tenant name | `[client]` |
| Onmicrosoft.com domain | `[destination-tenant].onmicrosoft.com` |
| Primary domain | `[client-domain]` |
| Azure region | Australia East |
| Identity model | Cloud-only Microsoft Entra ID — no on-premises AD, no AD Connect |
| Licensing | Microsoft 365 Business Premium |
| User count | 72 (M365 Business Premium licences as at 2026-04-17; 66 migrated from [Source Tenant] at go-live, 6 migrated from [Source Tenant] post-go-live via same process) |
| Go-live date | 2026-03-31 |
| Delivery partner | [Provider] |

### 1.2 Go-Live Timeline

| Date | Activity |
|------|----------|
| 2026-03-13 | User accounts created (66) with `.onmicrosoft.com` UPNs; M365 Business Premium assigned |
| 2026-03-16 | BitTitan endpoints configured and tested; MigrationWiz line items created |
| 2026-03-17 to 18 | OneDrive sites provisioned for all 66 users |
| 2026-03-18 | MFA Registration Campaign enabled (zero-snooze); all user accounts enabled |
| 2026-03-19 | Mailbox size limits raised ([Source Tenant] source and [Client]); shared mailbox permissions applied |
| 2026-03-23 | SharePoint Team sites and Communication sites created in [Client] |
| 2026-03-24 | User mailbox and OneDrive pre-stage passes completed |
| 2026-03-25 | Shared mailbox pre-stage completed (21 of 23; Steel Ops deferred) |
| 2026-03-29 | MX TTL reduced to 300s at Netregistry |
| **2026-03-31** | **MX cutover** — domain released from [Source Tenant]; verified in [Client]; user UPNs updated; MX switched to [Client] EOP; all users migrated and validated |
| 2026-04-02 | Shared mailbox display name issues resolved (M6); ERP SMTP relay repointed (M5) |
| 2026-04-09 | All M365 delivery documents updated with post-go-live status |

### 1.3 Migration Summary

| Workload            | Count                                                 | Method                                                                                                                  | Status                                      |
| ------------------- | ----------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | ------------------------------------------- |
| User mailboxes      | 66 (go-live cohort) + 6 (post-go-live) = **72 total** | BitTitan MigrationWiz (O365-to-O365) — same process for all 72; post-go-live users processed individually after cutover | Complete                                    |
| Shared mailboxes    | 23                                                    | BitTitan MigrationWiz + manual creation                                                                                 | Complete (2 post-cutover)                   |
| OneDrive            | 66 (go-live cohort) + 6 (post-go-live) = **72 total** | BitTitan MigrationWiz — same process for all 72; post-go-live users processed individually after cutover                | Complete                                    |
| SharePoint sites    | 13 (11 Team + 2 Comm)                                 | BitTitan MigrationWiz (Document)                                                                                        | Complete (2 sites manual content migration) |
| Distribution groups | 90                                                    | Custom automation                                                                                                       | Complete                                    |
| Mailbox permissions | 1,214 entries                                         | Custom automation                                                                                                       | Complete                                    |

---

## 2. Tenant Configuration

### 2.1 Tenant Identity

| Item | Value |
|------|-------|
| Tenant ID | Available from Entra admin centre → Overview |
| Tenant name | `[client]` |
| Default domain | `[destination-tenant].onmicrosoft.com` |
| Custom domain | `[client-domain]` (primary) |
| Identity provider | Microsoft Entra ID (cloud-only) |
| Hybrid sync | None — no on-premises AD, no AD Connect |
| Previous identity | Hybrid Azure AD ([Source Tenant] on-prem AD + AD Connect) |

> **Note on default domain:** The intended default domain name `[client].onmicrosoft.com` was unavailable at tenant provisioning time. The tenant was provisioned as `[destination-tenant].onmicrosoft.com`. All UPNs retain this `.onmicrosoft.com` address as a permanent secondary alias; `@[client-domain]` is the primary UPN suffix used in production.

### 2.2 Domain and DNS

DNS for `[client-domain]` is managed at **Netregistry** (nameservers: `ns1/ns2/ns3.netregistry.net`).

#### Deployed DNS Records (post-cutover state as at 2026-03-31)

| Type | Name | Value | Notes |
|------|------|-------|-------|
| MX | `[client-domain]` | `[client]-com-au.mail.protection.outlook.com` (priority 0) | Replaced Mimecast MX records |
| TXT (SPF) | `[client-domain]` | `v=spf1 include:spf.protection.outlook.com -all` | Replaced Mimecast/Exclaimer SPF |
| CNAME | `autodiscover.[client-domain]` | `autodiscover.outlook.com` | Pre-existing; no change required |
| CNAME (DKIM) | `selector1._domainkey.[client-domain]` | Microsoft-generated (from Exchange admin centre) | Published 2026-03-31 |
| CNAME (DKIM) | `selector2._domainkey.[client-domain]` | Microsoft-generated (from Exchange admin centre) | Published 2026-03-31 |
| TXT (DMARC) | `_dmarc.[client-domain]` | `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100` | Current policy; see §5.4 for progression plan |

All records validated externally via MXToolbox post-cutover.

### 2.3 Licensing

| Licence                        | Quantity Used | Assigned via                                       | Included services                                                                                                            |
| ------------------------------ | ------------- | -------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Microsoft 365 Business Premium | 72            | Group-based licensing (`Grp-M365-BusinessPremium`) | Exchange Online, OneDrive (1 TB), SharePoint, Teams, Intune, Defender for Office 365 Plan 1, Entra ID P1, Microsoft 365 Apps |

> All users are assigned via the `Grp-M365-BusinessPremium` Entra security group. Adding a user to this group automatically provisions the M365 Business Premium licence.

---

## 3. Identity and User Accounts

### 3.1 User Accounts

| Item                          | Value                                                                                                                                                                          |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Total accounts                | 72 (as at 2026-04-17)                                                                                                                                                          |
| Migrated from [Source Tenant] at go-live | 66 (bulk import via custom automation — Microsoft Graph API)                                                                                                                   |
| Migrated post-go-live         | 6 ([Source Tenant] users placed in scope after go-live — same migration process as go-live cohort, executed individually post-cutover)                                                    |
| Creation method               | Custom automation (Microsoft Graph API) for all accounts; go-live cohort bulk-imported; post-go-live users processed individually via same method                              |
| Source data                   | User list CSV ([Source Tenant] cohort)                                                                                                                                                    |
| Profile attributes populated  | DisplayName, GivenName, Surname, JobTitle, Department, CompanyName, OfficeLocation, BusinessPhone, MobilePhone, StreetAddress, City, State, PostalCode, Country, UsageLocation |

### 3.2 UPN Format and Domain

| Phase                             | UPN suffix                                    | Trigger                              |
| --------------------------------- | --------------------------------------------- | ------------------------------------ |
| Tenant build (pre-domain release) | `@[destination-tenant].onmicrosoft.com` | Tenant created                       |
| Post-domain release (production)  | `@[client-domain]`                       | Domain released from [Source Tenant] 2026-03-31 |

UPN format: `[initial][surname]@[client-domain]` — first letter of given name concatenated with full surname (e.g. `jsmith@[client-domain]`)

All users retain `@[destination-tenant].onmicrosoft.com` as a permanent secondary alias (cannot be removed — permanent `.onmicrosoft.com` alias behaviour in Exchange Online).

Bulk UPN update executed via custom automation on 2026-03-31 after domain verification.

### 3.3 Authentication

| Control            | Configuration                                                                                            | Status                     |
| ------------------ | -------------------------------------------------------------------------------------------------------- | -------------------------- |
| MFA method         | SMS to registered mobile number; Voice call as fallback                                                  | Enabled                    |
| MFA enforcement    | Registration Campaign — `snoozeDurationInDays = 0` (zero-snooze); users required to enrol on first login | Active                     |
| Configured via     | Custom automation (Microsoft Graph API)                                                                  | Completed 2026-03-18       |
| Conditional Access | Policy "Require MFA — All Users" — state: **Report-only** (not enforced)                                 | Created; report-only       |
| CA policy scope    | All users; all cloud apps                                                                                | —                          |
| SSPR               | Self-Service Password Reset enabled for all users                                                        | Active                     |
| SSPR URL           | `https://passwordreset.microsoftonline.com`                                                              | —                          |
| Initial passwords  | Temporary; users forced to reset on first login via SSPR                                                 | All users reset at cutover |

> **Conditional Access note:** The CA policy is in report-only mode. Enforcing MFA via CA policy rather than the Registration Campaign is a recommended post-handover action but was out of scope for this engagement.

### 3.4 Audit Logging

| Item              | Value                                             |
| ----------------- | ------------------------------------------------- |
| Unified audit log | Enabled                                           |
| Retention         | 90 days (Microsoft 365 Business Premium standard) |

---

## 4. Exchange Online

### 4.1 Mailbox Configuration

| Item                | Value                                                                    |
| ------------------- | ------------------------------------------------------------------------ |
| User mailboxes      | 72 (66 migrated from [Source Tenant] at go-live; 6 migrated from [Source Tenant] post-go-live) |
| Shared mailboxes    | 23 (see §4.2)                                                            |
| Distribution groups | 90 (recreated from [Source Tenant] source)                                          |
| MaxSendSize         | 150 MB (all mailboxes)                                                   |
| MaxReceiveSize      | 150 MB (all mailboxes)                                                   |
| Size limits applied | 2026-03-19 via custom automation (90 mailboxes total at time of run)     |
| EWS                 | Enabled at organisation level                                            |
| Autodiscover        | `autodiscover.[client-domain]` → `autodiscover.outlook.com`         |
| ERP SMTP relay      | `smtp.office365.com:587` (STARTTLS); account: `erp@[client-domain]` |

### 4.2 Shared Mailboxes

All 23 shared mailboxes created in [Client] Exchange Online via custom automation. 21 migrated pre-cutover (2026-03-25); Operations1 and Operations1 [State-1] migrated post-cutover via BitTitan (M1).

> **Note:** Shared mailboxes were initially provisioned based on the source churn data from the [Source Tenant] tenant. Following cutover, display names, primary SMTP addresses, aliases, and mail forwarding were adjusted on a per-client-request basis to meet [Client] operational requirements. The table below reflects the current state as at 2026-04-17 and may not match the initial provisioning values.

| #   | Display Name             | Primary SMTP Address                     | Notes                                                     |
| --- | ------------------------ | ---------------------------------------- | --------------------------------------------------------- |
| 1   | Location1 North Branch    | Location1North@[client-domain]       |                                                           |
| 2   | Location1 South Branch    | Location1South@[client-domain]       |                                                           |
| 3   | Location1 South Yard1 | location1s-yard@[client-domain]         |                                                           |
| 4   | Location1 South Wages1    | location1s-wages1@[client-domain]            |                                                           |
| 5   | Location1 South Wages2    | location1s-wages2@[client-domain]            |                                                           |
| 6   | Location1 North Wages     | location1n-wages@[client-domain]             |                                                           |
| 7   | Customers                | Customers@[client-domain]           | Aliases: AccountApplications, accounts, accounts2         |
| 8   | Drafting [Client]  | drafting@[client-domain]            |                                                           |
| 9   | Estimating               | estimating@[client-domain]          | Alias: [client]_estimating                                    |
| 10  | ERP                      | erp@[client-domain]                 | SMTP relay account for Pronto ERP                         |
| 11  | Location2 Branch           | Location2@[client-domain]             | Alias: [client]_Location2                                       |
| 12  | Location3 Branch        | Location3@[client-domain]           |                                                           |
| 13  | Location3 Wages         | location3-wages@[client-domain]             |                                                           |
| 14  | Location4 Branch (legacy) | Location4-old@[client-domain]        | Original Location4 mailbox from [Source Tenant]; retained for archive |
| 15  | Location4 Branch          | Location4@[client-domain]            | New Location4 mailbox; alias: Location7, [client]_Location7    |
| 16  | Operations1         | Operations1@[client-domain]     | Migrated post-cutover (M1)                                |
| 17  | Operations1 [State-1]     | Operations1vic@[client-domain]  | Migrated post-cutover (M1)                                |
| 18  | Location5 Branch    | Location5@[client-domain]       | Alias: [client]_Location5                                 |
| 19  | Location5 Wages     | location5-wages@[client-domain]             |                                                           |
| 20  | Supplier                 | Supplier@[client-domain]            |                                                           |
| 21  | Location6 Branch       | Location6@[client-domain]         |                                                           |
| 22  | Location6 Yard         | location6-yard@[client-domain]     |                                                           |
| 23  | [State-1] Estimating      | estimating.[State-1]@[client-domain] |                                                           |
|     |                          |                                          |                                                           |

### 4.3 Distribution Groups

| Item                 | Value                                                          |
| -------------------- | -------------------------------------------------------------- |
| Total groups created | 90                                                             |
| Source               | [Source Tenant] Exchange Online (exported via custom automation) |
| Creation method      | Custom automation                                              |
| Groups inventory     | 2,331 group records exported from [Source Tenant] source                  |
| Member inventory     | 218,792 membership records exported from [Source Tenant] source           |

### 4.4 Mailbox Permissions

| Item                     | Value                                                                                                                                                       |
| ------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Total permission entries | 1,214                                                                                                                                                       |
| Permission types         | FullAccess, SendAs, SendOnBehalf                                                                                                                            |
| Source                   | `src/m365/output/mailbox-permissions.csv`                                                                                                                   |
| Recreation method        | Custom automation                                                                                                                                           |
| Date applied             | 2026-03-19                                                                                                                                                  |
| Known issue              | Faulty churn data in source CSV caused shared mailbox display name mismatches (M6); corrected via email aliases; affected mailboxes required content resend |

### 4.5 ERP Email Integration

| Item                   | Value                                                  |
| ---------------------- | ------------------------------------------------------ |
| ERP system             | Pronto (on-premises, hosted in Azure ERP subscription) |
| SMTP relay endpoint    | `smtp.office365.com`                                   |
| Port                   | 587                                                    |
| Encryption             | STARTTLS                                               |
| Authenticating account | `erp@[client-domain]`                             |
| Cutover action         | Repointed post-MX switch 2026-03-31 (M5)               |
| Validation             | Test email from ERP confirmed delivered post-cutover   |

---

## 5. Email Security

### 5.1 Exchange Online Protection (EOP)

EOP is included in Microsoft 365 Business Premium and provides the mail gateway function, replacing Mimecast in the new tenant. EOP handles inbound and outbound mail routing, anti-spam, and anti-malware at the perimeter.

| Control | Setting |
|---------|---------|
| Inbound MX | `[client]-com-au.mail.protection.outlook.com` |
| Anti-spam | EOP default policies (reviewed and active) |
| Anti-malware | EOP default policies (reviewed and active) |
| Outbound spam | EOP outbound spam policy active |
| Mimecast | Not used in [Client] tenant — fully replaced by EOP |

### 5.2 Microsoft Defender for Office 365 Plan 1

Included in Microsoft 365 Business Premium. Provides layered threat protection on top of EOP.

| Feature          | Status                   |
| ---------------- | ------------------------ |
| Anti-phishing    | Active (default policy)  |
| Safe Links       | Active (default policy)  |
| Safe Attachments | Active (default policy)  |
| Defender portal  | `security.microsoft.com` |

### 5.3 DNS Email Security Records

All records published and validated via MXToolbox on 2026-03-31.

| Record         | Type  | Value                                                                                | Validated |
| -------------- | ----- | ------------------------------------------------------------------------------------ | --------- |
| SPF            | TXT   | `v=spf1 include:spf.protection.outlook.com -all`                                     | Pass      |
| DKIM selector1 | CNAME | Microsoft-generated (Exchange admin centre → Settings → Email authentication → DKIM) | Pass      |
| DKIM selector2 | CNAME | Microsoft-generated                                                                  | Pass      |
| DMARC          | TXT   | `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100`           | Pass      |

> DKIM: Both selectors enabled in Exchange admin centre. CNAME values are tenant-specific and can be retrieved from Exchange admin centre → Settings → Email authentication → DKIM → `[client-domain]`.

### 5.4 DMARC Progression Plan

| Timing                 | Action               | DNS Value                                                                        | Status                        |
| ---------------------- | -------------------- | -------------------------------------------------------------------------------- | ----------------------------- |
| Go-live (2026-03-31)   | Monitoring           | `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100`       | Active                        |
| +2 weeks (~2026-04-14) | Quarantine — partial | `v=DMARC1; p=quarantine; pct=25; rua=mailto:dmarc-reports@[client-domain]`  | **Pending — action required** |
| +3 weeks (~2026-04-21) | Quarantine — full    | `v=DMARC1; p=quarantine; pct=100; rua=mailto:dmarc-reports@[client-domain]` | Pending                       |
| +4 weeks (~2026-04-28) | Reject               | `v=DMARC1; p=reject; pct=100; rua=mailto:dmarc-reports@[client-domain]`     | Pending                       |

Review DMARC aggregate reports at `dmarc-reports@[client-domain]` before each escalation step to confirm no legitimate mail is affected.

### 5.5 Mimecast Decommission (Pending — [Source Tenant] IT)

Mimecast was in use in the [Source Tenant] source tenant only. The new [Client] tenant has never used Mimecast. Decommission is a [Source Tenant]-side activity:

| Action | Owner | Status |
|--------|-------|--------|
| Disable Mimecast inbound routes | [Source Tenant] IT | Pending |
| Remove Mimecast smart host connector from [Source Tenant] Exchange | [Source Tenant] IT | Pending |
| Disable Mimecast journaling and archiving rules | [Source Tenant] IT | Pending |
| Cancel Mimecast subscription | [Client] / [Source Tenant] IT | Pending |

---

## 6. OneDrive for Business

### 6.1 Provisioning

| Item                   | Value                                                                                                 |
| ---------------------- | ----------------------------------------------------------------------------------------------------- |
| Sites provisioned      | 72 total (66 provisioned at go-live; 6 provisioned post-go-live)                                      |
| Storage quota per user | 1 TB (M365 Business Premium default)                                                                  |
| Provisioning method    | Custom automation (Graph API) — same method for all 72; post-go-live users provisioned individually   |
| Date provisioned       | 2026-03-17 to 2026-03-18 (66 go-live cohort); post-go-live users provisioned at time of migration     |
| Results file           | `src/m365/output/onedrive-provisioning-status.csv` (66 rows; go-live cohort; all status: Provisioned) |
| External sharing       | Disabled by default                                                                                   |

### 6.2 Migration

| Item                                         | Value                                                                                                                       |
| -------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| Migration engine                             | BitTitan MigrationWiz (OneDrive project)                                                                                    |
| Source                                       | [Source Tenant] OneDrive (`[SOURCE-TENANT-DOMAIN]`)                                                                              |
| Source sites unlocked                        | 72 (via custom automation)                                                                                                  |
| Migration admin pre-added as secondary admin | Yes (all 72 source sites; go-live cohort pre-added in bulk; post-go-live users processed individually at time of migration) |
| Pre-stage pass                               | Completed 2026-03-24                                                                                                        |
| Delta passes                                 | Completed during rollout week (daily batches, 2026-03-31)                                                                   |
| Known issue                                  | BitTitan experienced reliability issues throughout; mopup passes required (M7)                                              |

### 6.3 KFM (Known Folder Move)

KFM (Desktop, Documents, Pictures folder redirection to OneDrive) was originally out of scope in the initial design. Following the completion of the tenant-to-tenant OneDrive migration, a technical decision was made post-design to enable KFM as part of the device management workstream — driven by the need to ensure ongoing data protection on the new endpoints. This represented an expansion of the original engagement scope.

KFM configuration is covered in `epm-asbuilt-devices-v01.md` §7.2.

### 6.4 OneDrive Migration Outcome

OneDrive was migrated 100% tenant-to-tenant via BitTitan MigrationWiz. All source content present in the [Source Tenant] tenant at time of migration was transferred to the corresponding [Client] OneDrive sites.

---

## 7. SharePoint Online

### 7.1 Sites Created

13 sites created in [Client] SharePoint (11 Team sites + 2 Communication sites).

| #   | Site Name                       | Template           | Source Storage | Notes              |
| --- | ------------------------------- | ------------------ | -------------- | ------------------ |
| 1   | Intranet                        | Communication site | 0.88 GB        |                    |
| 2   | STAR - Training and Videography | Team site          | 15.35 GB       |                    |
| 3   | [Client] ERP - BPoint Testing Team  | Team site          | 0.03 GB        |                    |
| 4   | [Client] Expert User Group          | Team site          | 0.02 GB        | Done (pre-cutover) |
| 5   | [Client] Finance Team               | Team site          | 39.41 GB       | Done (pre-cutover) |
| 6   | [Client] KPI Reporting              | Team site          | 2.12 GB        |                    |
| 7   | [Client] Steel Scaffolding          | Team site          | 0.18 GB        |                    |
| 8   | [Source Tenant] Australasia                | Communication site | 0.87 GB        |                    |
| 9   | [Source Tenant] Training Portal            | Team site          | 8.80 GB        |                    |
| 10  | [Client] - Productly Development    | Team site          | —              |                    |
| 11  | [Client] Ground Up Scaffolding      | Team site          | —              |                    |
| 12  | [Client] SOP Nextgen                | Team site          | —              |                    |
| 13  | [Client] WHS                        | Team site          | —              | Done (pre-cutover) |

Sites created in [Client] via custom automation (2026-03-23).

### 7.2 Migration

| Item                                     | Value                                                              |
| ---------------------------------------- | ------------------------------------------------------------------ |
| Migration engine                         | BitTitan MigrationWiz (Document project)                           |
| BitTitan Shared Document licences        | 15 (confirmed active)                                              |
| Library line items                       | 15                                                                 |
| Pre-stage and full migration passes      | Completed 2026-03-31                                               |
| Migration admin as Site Collection Admin | Added to all 11 destination Team sites + 2 Comm sites              |
| Known issue                              | 2 sites required manual content migration outside BitTitan (D-026) |
| Known issue                              | BitTitan reliability issues; mopup passes required (M7)            |

### 7.3 Permissions

SharePoint permissions re-applied post-migration via custom automation (85 entries applied). Validated post-migration.

External sharing is disabled by default across all sites. Enable per-site by exception via SharePoint admin centre.

---

## 8. Microsoft Teams

| Item | Value |
|------|-------|
| Teams created | New team instances created in [Client]; count not separately tracked |
| Content migration | Out of scope — no chat history, file history, or channel content migrated |
| Teams telephony | Out of scope — managed by a third party; not part of this engagement |
| Access | Browser-based (`https://teams.microsoft.com`) and Teams desktop app post-cutover |

---

## 9. Migration — BitTitan MigrationWiz

### 9.1 Project Configuration

| Item                      | Value                                                             |
| ------------------------- | ----------------------------------------------------------------- |
| Migration engine          | BitTitan MigrationWiz                                             |
| Migration type            | Office 365 to Office 365 (O365-to-O365)                           |
| Connection method         | API-only OAuth (no legacy credentials)                            |
| Projects                  | Mailbox, OneDrive, Document (SharePoint)                          |
| User mailbox items        | 68 line items ([Source Tenant] cohort; source UPN → destination UPN mapping) |
| OneDrive items            | 68 line items ([Source Tenant] cohort)                                       |
| SharePoint document items | 15 library line items                                             |
| Shared mailbox items      | 23 line items                                                     |

### 9.2 Entra App Registrations

Two app registrations created for BitTitan OAuth consent:

| App Name                                | Tenant        | Permissions                                        | Notes                                                              |
| --------------------------------------- | ------------- | -------------------------------------------------- | ------------------------------------------------------------------ |
| `MigrationWiz - [Source Tenant] Source`            | [Source Tenant] | `full_access_as_app` (EWS), `EWS.AccessAsUser.All` | Admin consent granted 2026-03-16                                   |
| `MigrationWiz - [Client] Destination` | [Client]    | EWS access (O365-to-O365)                          | Admin consent granted 2026-03-16; client secret expires 2026-12-09 |

> **Action required:** Migration is complete. Both app registrations should be removed from their respective tenants — see recommendation #4 in §12.

### 9.3 Migration Phases

| Phase                        | Activity                                | Date            | Outcome                                    |
| ---------------------------- | --------------------------------------- | --------------- | ------------------------------------------ |
| Pre-stage — Mailbox          | Initial seed copy for all 66 [Source Tenant] users | 2026-03-24      | Completed; 0 failed items                  |
| Pre-stage — OneDrive         | Initial seed copy for all 66 [Source Tenant] users | 2026-03-24      | Completed; 0 failed items                  |
| Pre-stage — Shared mailboxes | 21 of 23 shared mailboxes               | 2026-03-25      | Completed; Steel Ops deferred              |
| Pre-stage — SharePoint       | 15 library line items                   | 2026-03-28      | Completed                                  |
| Delta — Mailbox              | Daily delta passes during rollout week  | 2026-03-31      | Completed                                  |
| Delta — OneDrive             | Daily delta passes during rollout week  | 2026-03-31      | Completed (mopup required)                 |
| Delta — SharePoint           | Full migration passes                   | 2026-03-31      | Completed (2 sites manual; mopup required) |
| Post-cutover — Steel Ops     | Operations1 + Operations1 [State-1] | Post 2026-03-31 | Completed                                  |

> **No dedicated pilot phase:** The project proceeded directly to production rollout on 2026-03-31 without a separate pilot phase. This was a process deviation from the planned Pilot + Rollout approach. Documented as deviations in the validation record (TC-M365-31 to TC-M365-34). All 66 [Source Tenant]-migrated users were validated during the production rollout.

### 9.4 Post-Migration Issues

| ID  | Issue                                                                                  | Resolution                                                                      |
| --- | -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------- |
| M1  | Operations1 and Operations1 [State-1] shared mailboxes not migrated pre-cutover    | Migrated post-cutover via BitTitan; completed successfully                      |
| M3  | Mailbox permissions applied 2026-03-19 — faulty churn data caused mismatches           | Permissions corrected post-cutover                                              |
| M4  | MX TTL reduction confirmed at Netregistry                                              | Completed 2026-03-29                                                            |
| M5  | ERP SMTP relay (Pronto) not repointed pre-cutover                                      | Repointed to `smtp.office365.com:587` post-MX switch 2026-03-31; test confirmed |
| M6  | Shared mailbox display name mismatches — faulty source data caused wrong display names | Corrected via email aliases; affected mailboxes required content resend         |
| M7  | BitTitan reliability issues throughout migration                                       | Mopup passes completed                                                          |

---

## 10. Validation Summary

Full test case results are recorded in `m365-validation-migration-v01.md`.

| Area | Total | Pass | Warn | Fail | Pending |
|------|-------|------|------|------|---------|
| A1 — Identity and tenant setup | 6 | 6 | 0 | 0 | 0 |
| A2 — BitTitan setup and connectivity | 9 | 9 | 0 | 0 | 0 |
| A3 — Mailbox pre-stage | 5 | 5 | 0 | 0 | 0 |
| A4 — OneDrive pre-stage | 4 | 3 | 0 | 1 | 0 |
| A5 — SharePoint pre-stage | 6 | 6 | 0 | 0 | 0 |
| A6 — DNS and domain cutover | 9 | 6 | 3 | 1 | 0 |
| A7 — Post-migration validation | 7 | 6 | 0 | 0 | 1 |
| **Total** | **46** | **41** | **3** | **2** | **1** |

All 72 users validated: login, MFA SMS, email send/receive, calendar, contacts, OneDrive, Teams, and shared mailbox access confirmed. The 66 go-live cohort were validated during rollout week; the 6 post-go-live users were validated individually at time of migration following the same test procedure.

---

## 11. Design Deviations

| ID      | Item                                                 | Design Intent                                                     | Actual Deployed                                                                              | Impact                                                |
| ------- | ---------------------------------------------------- | ----------------------------------------------------------------- | -------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| D-Pilot | No dedicated pilot phase                             | Pilot (5–10 users) with formal sign-off before production rollout | Project went directly to production rollout on 2026-03-31; no formal pilot sign-off obtained | Low — all users validated during production rollout   |
| D-026   | 2 SharePoint sites required manual content migration | All 15 library line items migrated via BitTitan                   | 2 sites required manual content migration outside BitTitan (BitTitan reliability)            | Low — content successfully migrated via manual method |

---

## 12. Post-Handover Recommendations

These items were out of scope for the engagement but are recommended for [Client] to action post-handover:

| #   | Recommendation                                                                                                                                                                                                                                                                                                                                            | Priority |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- |
| 1   | **Enforce Conditional Access MFA policy** — move "Require MFA — All Users" from Report-only to Enabled                                                                                                                                                                                                                                                    | High     |
| 2   | **DMARC escalation** — progress from `p=none` to `p=quarantine` then `p=reject` per §5.4                                                                                                                                                                                                                                                                  | High     |
| 3   | **Mimecast decommission** — coordinate with [Source Tenant] IT to disable inbound routes and cancel subscription                                                                                                                                                                                                                                                     | Medium   |
| 4   | **Clean up MigrationWiz app registrations** — migration is complete; remove the `MigrationWiz - [Source Tenant] Source` and `MigrationWiz - [Client] Destination` app registrations from both tenants to reduce attack surface                                                                                                                                     | Medium   |
| 5   | **Review EOP/Defender policies** — baseline policies active; review and tune anti-phishing, Safe Links, and Safe Attachments for organisation fit                                                                                                                                                                                                         | Low      |
| 6   | **Configure external sharing policy** — currently disabled globally; enable per-site by exception via SharePoint admin centre as business needs arise                                                                                                                                                                                                     | Low      |
| 7   | **Mailbox alias/forwarding rule review** — user-level aliases and forwarding rules from [Source Tenant] source not migrated; action by exception if raised by users                                                                                                                                                                                                  | Low      |
| 8   | **Implement a formal RBAC model** — role assignments across Entra ID, Exchange Online, SharePoint, and Intune were configured to meet immediate operational needs during the engagement; a structured RBAC review defining least-privilege roles by function was out of scope due to time constraints and should be completed as a post-handover activity | Medium   |

---

## 13. Document Control

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-04-17 | [Admin 2] ([Provider]) | Initial as-built record — compiled from delivery documents, validation records, and script output data |
| v1.1 | 2026-04-17 | [Admin 2] ([Provider]) | Updated user count to 72 (total licensed users); clarified 66 [Source Tenant]-migrated vs 6 post-go-live accounts throughout |
| v1.2 | 2026-04-17 | [Admin 2] ([Provider]) | Accuracy review pass — all factual claims verified against source documents (validation record, cutover runbook, design doc, shared mailbox inventory CSV, SharePoint sites CSV); no corrections required; status set to DONE |

### Related Documents

| Document | Purpose |
|----------|---------|
| `m365-design-tenant-v01.md` | Original design document |
| `m365-validation-migration-v01.md` | Full test case results (46 TCs) |
| `m365-acceptance-migration-v01.md` | SOW acceptance criteria mapping |
| `m365-runbook-cutover-v01.md` | Cutover and post-migration runbook |
| `m365-sop-tenant-management-v01.md` | Post-go-live tenant management SOPs |
| `azr-asbuilt-infrastructure-v01.md` | Azure infrastructure as-built |
| `epm-asbuilt-devices-v01.md` | Device migration as-built (EPM workstream) |
