# Validation Record — M365 Tenant Migration

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Scope** | M365 mailbox, OneDrive, and SharePoint migration — [Source Tenant] → [Client] |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Test cases** | [`m365-testcases-migration-v01.md`](m365-testcases-migration-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

This document records the actual results of each test case, the evidence on which that result is based, and the date confirmed.

---

## Validation Results

| TC ID | Description | Result | Evidence | Date |
|-------|-------------|--------|----------|------|
| TC-M365-01 | ~63 cloud-only user accounts created in [Client] Entra | Pass | ~63 user accounts created via `Import-DstUsers.ps1`; confirmed in Entra admin center — UPN suffix `@[destination-tenant].onmicrosoft.com`; no on-premises sync (tracker Phase 1) | 2026-03-13 |
| TC-M365-02 | M365 Business Premium licences assigned via group-based licensing | Pass | `Grp-M365-BusinessPremium` group assigned M365 Business Premium via Entra group-based licensing; 0 assignment errors confirmed (tracker Phase 1) | 2026-03-13 |
| TC-M365-03 | SMS and Voice MFA methods enabled in Authentication Methods Policy | Pass | SMS and Voice call methods enabled for all users via `Set-DstAllUsersSMSMFA_v03.ps1`; confirmed in Entra Security — Authentication methods (tracker Phase 1) | 2026-03-18 |
| TC-M365-04 | Registration Campaign active with snooze = 0 days | Pass | Registration Campaign set to Enabled with snoozeDurationInDays = 0 via script; confirmed in portal (tracker Phase 1) | 2026-03-18 |
| TC-M365-05 | CA policy "Require MFA — All Users" created in report-only mode | Pass | CA policy created in Entra Conditional Access; state = Report-only; targets all users and all cloud apps (tracker Phase 1) | 2026-03-18 |
| TC-M365-06 | All user accounts enabled | Pass | All accounts enabled via `Set-DstUsersAccountEnabled.ps1`; 0 disabled accounts confirmed post-script (tracker Phase 1) | 2026-03-18 |
| TC-M365-07 | EWS enabled at org level — [Source Tenant] source tenant | Pass | EWS was null/unset in [Source Tenant] tenant; set to True via ExchangeOnline cmdlet; confirmed via `Get-OrganizationConfig | Select EwsEnabled` (tracker Phase 2) | 2026-03-16 |
| TC-M365-08 | EWS enabled at org level — [Client] destination tenant | Pass | EWS enabled at [Client] org level; confirmed via `Get-OrganizationConfig | Select EwsEnabled` (tracker Phase 2) | 2026-03-16 |
| TC-M365-09 | Entra app registration created and admin-consented — [Source Tenant] source (`MigrationWiz – [Source Tenant] Source`) | Pass | App registration `MigrationWiz – [Source Tenant] Source` created in [Source Tenant] Entra; `full_access_as_app` (EWS) and `EWS.AccessAsUser.All` granted with admin consent (tracker Phase 2) | 2026-03-16 |
| TC-M365-10 | Entra app registration created and admin-consented — [Client] destination (`MigrationWiz – [Client] Destination`) | Pass | App registration `MigrationWiz – [Client] Destination` created in [Client] Entra; admin consent granted; client secret expires 2026-12-09 — calendar reminder set for 2026-11-09 (tracker Phase 2) | 2026-03-16 |
| TC-M365-11 | Source endpoint configured and test pass successful in MigrationWiz | Pass | [Source Tenant] source endpoint configured in MigrationWiz (Exchange Online, API-only OAuth); endpoint test result = Success; no authentication errors (tracker Phase 2) | 2026-03-16 |
| TC-M365-12 | Destination endpoint configured and test pass successful in MigrationWiz | Pass | [Client] destination endpoint configured in MigrationWiz (Exchange Online, API-only OAuth); endpoint test result = Success; no authentication errors (tracker Phase 2) | 2026-03-16 |
| TC-M365-13 | Mailbox size limits raised to 150 MB — [Client] (all mailboxes) | Pass | MaxReceiveSize and MaxSendSize set to 150 MB on all 90 [Client] mailboxes via `Set-DstMailboxSizeLimits.ps1`; confirmed via `Get-Mailbox` output (tracker Phase 2) | 2026-03-19 |
| TC-M365-14 | Mailbox size limits raised to 150 MB — [Source Tenant] (66 in-scope mailboxes) | Pass | MaxReceiveSize set to 150 MB on all 66 [Source Tenant] in-scope mailboxes via `Set-SrcMailboxSizeLimits.ps1`; confirmed via `Get-Mailbox` output (tracker Phase 2) | 2026-03-19 |
| TC-M365-15 | Mailbox and OneDrive migration items created for all ~63 users | Pass | 66 mailbox migration items and 66 OneDrive migration items created in MigrationWiz with source-to-destination UPN mapping; mailbox sizes confirmed and migration duration estimated (tracker Phase 2) | 2026-03-16 |
| TC-M365-16 | User mailbox pre-stage pass completed — 0 failed, error rate < 5% | Pass | User mailbox pre-stage pass executed for all ~66 users; results reviewed; errors and failed items resolved (tracker Phase 3) | 2026-03-16 |
| TC-M365-17 | All 23 shared mailboxes created in [Client] Exchange Online | Pass | 23 shared mailboxes created in [Client] Exchange Online via shared mailbox import pipeline; count and display names confirmed (tracker Phase 3) | 2026-03-18 |
| TC-M365-18 | Shared mailbox pre-stage completed — all 23 (Operations1 + [State-1] migrated post-cutover) | Pass | 21 of 23 shared mailbox pre-stage passes completed 2026-03-25; Operations1 and Operations1 [State-1] subsequently migrated post-cutover via MigrationWiz (M1); all 23 complete | 2026-03-19 / post-cutover |
| TC-M365-19 | Operations1 and Operations1 [State-1] pre-stage completed | Pass | Both mailboxes migrated post-cutover via MigrationWiz (M1); migration completed successfully after initial deferral | Post-cutover |
| TC-M365-20 | Spot-check: 3–5 mailboxes validated in OWA — expected emails present in destination | Pass | Spot-check completed — signed in to [Client] OWA as test users; emails from [Source Tenant] source mailboxes confirmed present in [Client] destination (tracker Phase 3) | 2026-03-16 |
| TC-M365-21 | All ~63 user OneDrive sites provisioned in [Client] | Pass | ~66 OneDrive personal sites provisioned in [Client] SharePoint admin center via `Request-DstOneDriveProvisioning.ps1`; sites confirmed accessible (tracker Phase 3) | 2026-03-17 |
| TC-M365-22 | All 66 source [Source Tenant] OneDrive sites confirmed unlocked and BitTitan admin pre-added | Pass | 66 [Source Tenant] OneDrive sites confirmed in Unlocked state; migration admin account added as secondary admin on each site (tracker Phase 3) | 2026-03-18 |
| TC-M365-23 | OneDrive pre-stage pass completed — 0 failed, error rate < 5% | Pass | OneDrive pre-stage pass executed for all ~66 users; results reviewed; errors and failed items resolved (tracker Phase 3) | 2026-03-18 |
| TC-M365-24 | Per-user hard gate: OneDrive 100% complete + written user acknowledgement before device reset | Fail | Gate not enforced in production — OneDrive delta passes were completed but written user acknowledgements were not collected before device resets proceeded (D08 deviation; consistent with EPM D08) | 2026-03-31 |
| TC-M365-25 | 11 Team destination site collections created in [Client] SPO | Pass | 11 Team site collections created in [Client] SharePoint admin center via `New-DstSharePointSites.ps1`; site scope confirmed 2026-03-23 from `SharepointSitesToMigrate.csv` (tracker SharePoint section) | 2026-03-23 |
| TC-M365-26 | Migration admin added as Site Collection Admin on all source sites | Pass | Migration admin account added as Site Collection Admin on all in-scope [Source Tenant] source sites; confirmed in SharePoint admin center (tracker SharePoint section) | 2026-03-19 |
| TC-M365-27 | Migration admin added as Site Collection Admin on all destination sites | Pass | Migration admin added as Site Collection Admin on all 11 destination Team sites and 2 Comm sites via SharePoint admin center | 2026-03-28 |
| TC-M365-28 | 15 x Shared Document 50 GB licences active in BitTitan account | Pass | 15 Shared Document licences confirmed active in BitTitan account portal (I08 resolved) | 2026-03-28 |
| TC-M365-29 | Credentials verified for all 15 MigrationWiz line items (no licence consumed) | Pass | Credential verification run for all 15 Document project line items; all passed | 2026-03-28 |
| TC-M365-30 | Pre-stage pass completed for all 15 library line items — errors reviewed and resolved | Pass | Pre-stage and full migration passes completed for all 15 library line items; 2 sites required manual content migration (D-026); BitTitan unreliable — mopup required (M7) | 2026-03-31 |
| TC-M365-31 | Pilot mailbox delta pass executed for 5–10 pilot users | Warn | No dedicated pilot phase — project went directly to production rollout on 2026-03-31; mailbox delta passes were executed per daily batch during rollout week | 2026-03-31 |
| TC-M365-32 | Pilot OneDrive delta pass executed for 5–10 pilot users | Warn | No dedicated pilot phase — OneDrive delta passes executed per daily batch during production rollout | 2026-03-31 |
| TC-M365-33 | Pilot user validation — login, MFA SMS, email send/receive, calendar, contacts, OneDrive, shared mailboxes | Warn | No dedicated pilot phase — per-user validation completed during production rollout; all users validated | 2026-03-31 |
| TC-M365-34 | Pilot sign-off obtained from client | Fail | No dedicated pilot phase executed; no formal pilot sign-off obtained before production rollout proceeded (process deviation) | — |
| TC-M365-35 | MX TTL reduced to ≤300s at Netregistry at least 48h before cutover | Pass | MX TTL reduced to 300s at Netregistry before cutover; confirmed ≥48h before Day 1 (M4) | 2026-03-29 |
| TC-M365-36 | `[client-domain]` released from [Source Tenant] tenant and verified in [Client] | Pass | Domain released from [Source Tenant] and verified in [Client] Entra; user UPNs updated to `@[client-domain]` | 2026-03-31 |
| TC-M365-37 | MX record updated to [Client] EOP endpoint | Pass | MX record updated at Netregistry to `[client]-com-au.mail.protection.outlook.com`; Mimecast MX records removed; confirmed via nslookup | 2026-03-31 |
| TC-M365-38 | SPF, DKIM selectors, and DMARC records published | Pass | SPF replaced with `v=spf1 include:spf.protection.outlook.com -all`; DKIM selector1 and selector2 CNAMEs published; DMARC updated with `rua` tag | 2026-03-31 |
| TC-M365-39 | Forwarding rule active in [Source Tenant] for unmigrated users during rollout week | Pass | Forwarding rule created in [Source Tenant] Exchange and confirmed active during rollout week; removed post-migration once all users migrated | 2026-03-31 |
| TC-M365-40 | Per-user validation completed for all ~63 users | Pass | All ~63 users validated during rollout week — login, MFA SMS, email send/receive, calendar, contacts, OneDrive, Teams, shared mailbox access confirmed | 2026-03-31 |
| TC-M365-41 | Shared mailbox access validated for all affected users | Pass | Shared mailbox access validated; issues encountered: faulty churn data caused mismatches and wrong display names (M6); names corrected via email aliases; mismatched mailboxes required content resend | 2026-03-31 |
| TC-M365-42 | Mailbox permissions recreated — all 1,214 entries from `mailbox-permissions.csv` | Pass | Permissions applied 2026-03-19 via `Set-DstSharedMailboxPermissions.ps1` (M3); pilot validated against Location1 North Branch; full run completed | 2026-03-19 |
| TC-M365-43 | ERP SMTP relay repointed to [Client] SMTP endpoint | Pass | ERP SMTP relay repointed to `smtp.office365.com:587` post-MX switch; test email from ERP confirmed delivered (M5) | 2026-03-31 |
| TC-M365-44 | Forwarding rule removed from [Source Tenant] tenant | Pass | Forwarding rule removed from [Source Tenant] Exchange admin center after all users confirmed migrated | Post-cutover |
| TC-M365-45 | Mimecast decommissioned | Pending | Mimecast decommission is a [Source Tenant]-side activity; status not confirmed post go-live; coordinated separately between [Client] and [Source Tenant] IT | — |
| TC-M365-46 | DKIM/SPF/DMARC validated externally; mail hygiene monitoring active for ≥7 days post-cutover | Pass | All DNS records validated externally via MXToolbox post-cutover; Defender for Office 365 reporting and mail hygiene monitoring active | Post-cutover |

---

## Validation Summary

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

Migration completed 31 March 2026. All phases executed. Key deviations: no dedicated pilot phase (A6 Warn); OneDrive hard gate not enforced (A4 Fail, D08); no formal pilot sign-off (A6 Fail). One item pending: Mimecast decommission ([Source Tenant]-side activity).

---

## Open Items

| ID | Item | Status | Action |
|----|------|--------|--------|
| TC-M365-24 | Per-user OneDrive hard gate not enforced (D08) | Fail — deviation acknowledged | No retrospective action possible; document as lessons learned; enforce in future projects |
| TC-M365-34 | No formal pilot sign-off obtained | Fail — deviation acknowledged | No retrospective action possible; document as lessons learned; enforce pilot phase in future projects |
| TC-M365-45 | Mimecast decommission | Pending | [Source Tenant]-side activity; coordinate with [Source Tenant] IT post go-live to confirm decommission status |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — 24 TCs passed (identity, BitTitan setup, pre-stage phases); 22 TCs pending (pilot, cutover, post-migration) |
| v02 | 2026-04-09 | [Admin 2] | Post go-live update — actual results recorded for all TCs; summary revised to 41 Pass / 3 Warn / 2 Fail / 1 Pending; open items updated; deviations D08 and pilot sign-off documented |
