# Test Cases — M365 Tenant Migration

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Test plan** | [`m365-testplan-migration-v01.md`](m365-testplan-migration-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

---

## Test Cases

| TC ID | Area | Description | Steps | Expected Result | Actual Result | Status |
|-------|------|-------------|-------|-----------------|---------------|--------|
| TC-M365-01 | A1 — Identity and tenant setup | ~63 cloud-only user accounts created in [Client] Entra | Entra admin center → Users → All users → verify count and that all accounts have UPN suffix `@[destination-tenant].onmicrosoft.com` | ~63 user accounts present; no on-premises sync; UPN suffix correct | | ✅ |
| TC-M365-02 | A1 — Identity and tenant setup | M365 Business Premium licences assigned via group-based licensing | Entra admin center → Groups → `Grp-M365-BusinessPremium` → Licenses → check assigned licence and assignment errors | Licence = M365 Business Premium; 0 assignment errors; all users covered | | ✅ |
| TC-M365-03 | A1 — Identity and tenant setup | SMS and Voice MFA methods enabled in Authentication Methods Policy | Entra portal → Security → Authentication methods → SMS and Voice call — check state for each method | Both methods state = **Enabled**; target = All users | | ✅ |
| TC-M365-04 | A1 — Identity and tenant setup | Registration Campaign active with snooze = 0 days | Entra portal → Security → Authentication methods → Registration campaign → check state and snooze duration | State = **Enabled**; snoozeDurationInDays = **0** | | ✅ |
| TC-M365-05 | A1 — Identity and tenant setup | CA policy "Require MFA — All Users" created in report-only mode | Entra portal → Security → Conditional Access → find "Require MFA — All Users" | Policy exists; state = **Report-only**; targets all users and all cloud apps | | ✅ |
| TC-M365-06 | A1 — Identity and tenant setup | All user accounts enabled | Run `Get-MgUser -All | Where-Object { $_.AccountEnabled -eq $false }` against [Client] tenant | 0 disabled user accounts (or only break-glass/service accounts per design) | | ✅ |
| TC-M365-07 | A2 — BitTitan setup and connectivity | EWS enabled at org level — [Source Tenant] source tenant | Connect-ExchangeOnline to [Source Tenant]; run `Get-OrganizationConfig | Select EwsEnabled` | EwsEnabled = **True** | | ✅ |
| TC-M365-08 | A2 — BitTitan setup and connectivity | EWS enabled at org level — [Client] destination tenant | Connect-ExchangeOnline to [Client]; run `Get-OrganizationConfig | Select EwsEnabled` | EwsEnabled = **True** | | ✅ |
| TC-M365-09 | A2 — BitTitan setup and connectivity | Entra app registration created and admin-consented — [Source Tenant] source (`MigrationWiz – [Source Tenant] Source`) | Azure portal → Entra ID → App registrations → find app → API permissions tab | App present; `full_access_as_app` (EWS) and `EWS.AccessAsUser.All` granted; admin consent shown | | ✅ |
| TC-M365-10 | A2 — BitTitan setup and connectivity | Entra app registration created and admin-consented — [Client] destination (`MigrationWiz – [Client] Destination`) | Azure portal → Entra ID → App registrations → find app → API permissions tab | App present; `full_access_as_app` (EWS) and `EWS.AccessAsUser.All` granted; admin consent shown | | ✅ |
| TC-M365-11 | A2 — BitTitan setup and connectivity | Source endpoint configured and test pass successful in MigrationWiz | MigrationWiz → Endpoints → [Source Tenant] source endpoint → Test | Test result = **Success**; no authentication errors | | ✅ |
| TC-M365-12 | A2 — BitTitan setup and connectivity | Destination endpoint configured and test pass successful in MigrationWiz | MigrationWiz → Endpoints → [Client] destination endpoint → Test | Test result = **Success**; no authentication errors | | ✅ |
| TC-M365-13 | A2 — BitTitan setup and connectivity | Mailbox size limits raised to 150 MB — [Client] (all mailboxes) | Connect-ExchangeOnline to [Client]; run `Get-Mailbox -ResultSize Unlimited | Select DisplayName, MaxReceiveSize, MaxSendSize` | All mailboxes show MaxReceiveSize = MaxSendSize = **150 MB** | | ✅ |
| TC-M365-14 | A2 — BitTitan setup and connectivity | Mailbox size limits raised to 150 MB — [Source Tenant] (66 in-scope mailboxes) | Connect-ExchangeOnline to [Source Tenant]; run `Get-Mailbox -ResultSize Unlimited | Select DisplayName, MaxReceiveSize` on in-scope list | All 66 in-scope mailboxes show MaxReceiveSize = **150 MB** | | ✅ |
| TC-M365-15 | A2 — BitTitan setup and connectivity | Mailbox and OneDrive migration items created for all ~63 users | MigrationWiz → project → Items → check counts for mailbox project and OneDrive project | ~63 mailbox migration items present; ~63 OneDrive migration items present; source→destination UPN mapping correct | | ✅ |
| TC-M365-16 | A3 — Mailbox pre-stage | User mailbox pre-stage pass completed — 0 failed, error rate < 5% | MigrationWiz → project → Items → review status for all ~63 user mailbox items | 0 items in Failed state; overall error rate < 5% across all items | | ✅ |
| TC-M365-17 | A3 — Mailbox pre-stage | All 23 shared mailboxes created in [Client] Exchange Online | Connect-ExchangeOnline to [Client]; run `Get-Mailbox -RecipientTypeDetails SharedMailbox -ResultSize Unlimited | Measure-Object` | Count = 23; all shared mailboxes listed in `src/output/shared-mailboxes.csv` present | | ✅ |
| TC-M365-18 | A3 — Mailbox pre-stage | Shared mailbox pre-stage completed — all 23 (Operations1 + [State-1] deferred then migrated post-cutover) | MigrationWiz → shared mailbox project → Items → check status of all 23 items | All 23 shared mailbox items show Completed or Completed with Errors; error rate < 5% | All 23 complete; 21 done pre-cutover 2026-03-25; 2 done post-cutover via MigrationWiz (M1) | ✅ |
| TC-M365-19 | A3 — Mailbox pre-stage | Operations1 and Operations1 [State-1] pre-stage completed | MigrationWiz → shared mailbox project → Items → check Operations1 and Operations1 [State-1] status | Both items show Completed or Completed with Errors; error rate < 5% | Completed post-cutover via MigrationWiz (M1) | ✅ |
| TC-M365-20 | A3 — Mailbox pre-stage | Spot-check: 3–5 mailboxes validated in OWA — expected emails present in destination | Sign in to [Client] OWA (`outlook.office.com`) as 3–5 test users; check Inbox and Sent for pre-staged items | Emails from [Source Tenant] source mailbox are present in [Client] destination mailbox | | ✅ |
| TC-M365-21 | A4 — OneDrive pre-stage | All ~63 user OneDrive sites provisioned in [Client] | SharePoint admin center ([Client]) → Active sites → filter by OneDrive; OR run `Request-DstOneDriveProvisioning.ps1` verification | ~63 personal OneDrive sites present and accessible | | ✅ |
| TC-M365-22 | A4 — OneDrive pre-stage | All 66 source [Source Tenant] OneDrive sites confirmed unlocked and BitTitan admin pre-added | SharePoint admin center ([Source Tenant]) → Active sites → check Lock state for each user OneDrive; confirm migration admin has been added as secondary admin | All 66 OneDrive sites in Unlocked state; BitTitan migration admin listed as secondary admin | | ✅ |
| TC-M365-23 | A4 — OneDrive pre-stage | OneDrive pre-stage pass completed — 0 failed, error rate < 5% | MigrationWiz → OneDrive project → Items → review status for all ~63 items | 0 items in Failed state; overall error rate < 5% across all items | | ✅ |
| TC-M365-24 | A4 — OneDrive pre-stage | Per-user hard gate: OneDrive 100% complete + written user acknowledgement before device reset | Per user: (1) MigrationWiz item shows 100% complete, 0 remaining; (2) user logs in to [Client] OneDrive and confirms files present; (3) written acknowledgement obtained | MigrationWiz 100% + user confirmation on file; no device reset authorised without both checks | Gate not enforced — written acknowledgements not collected before device resets (D08 deviation; consistent with EPM D08) | ❌ |
| TC-M365-25 | A5 — SharePoint pre-stage | 11 Team destination site collections created in [Client] SPO | SharePoint admin center ([Client]) → Active sites → verify all 11 Team site URLs from `SharepointSitesToMigrate.csv` | 11 Team sites present; site type = Team; URLs match source naming convention | | ✅ |
| TC-M365-26 | A5 — SharePoint pre-stage | Migration admin added as Site Collection Admin on all source sites | SharePoint admin center ([Source Tenant]) → select each source site → Settings → Site collection administrators | Migration admin account listed as Site Collection Admin on all in-scope source sites | | ✅ |
| TC-M365-27 | A5 — SharePoint pre-stage | Migration admin added as Site Collection Admin on all destination sites | SharePoint admin center ([Client]) → select each destination site → Settings → Site collection administrators | Migration admin account listed as Site Collection Admin on all in-scope destination sites | Completed | ✅ |
| TC-M365-28 | A5 — SharePoint pre-stage | 15 × Shared Document 50 GB licences active in BitTitan account | BitTitan account portal → Subscriptions → verify Shared Document licence count | 15 or more Shared Document (50 GB) licences shown as active | Confirmed active (I08 resolved) | ✅ |
| TC-M365-29 | A5 — SharePoint pre-stage | Credentials verified for all 15 MigrationWiz line items (no licence consumed) | MigrationWiz → Document project → select all 15 items → Verify credentials | All 15 items show credential verification = Success; no licence consumed at this step | All 15 items verified | ✅ |
| TC-M365-30 | A5 — SharePoint pre-stage | Pre-stage pass completed for all 15 library line items — errors reviewed and resolved | MigrationWiz → Document project → run pre-stage pass → review results; resolve errors | All 15 items complete with < 5% error rate; any errors categorised and resolved or accepted | Pre-stage complete; all 10 Team + 2 Comm sites migrated; 2 sites required manual content migration (D-026); BitTitan unreliable throughout — mopup required (M7) | ✅ |
| TC-M365-31 | A6 — DNS and domain cutover | Pilot mailbox delta pass executed for 5–10 pilot users | MigrationWiz → mailbox project → select pilot user items → run delta pass | Delta pass completes for all pilot users; items incremented to near-current state | No dedicated pilot phase — went directly to production rollout; delta passes executed per daily batch during rollout week | ⚠️ |
| TC-M365-32 | A6 — DNS and domain cutover | Pilot OneDrive delta pass executed for 5–10 pilot users | MigrationWiz → OneDrive project → select pilot user items → run delta pass | Delta pass completes for all pilot users; items incremented to near-current state | No dedicated pilot phase — delta passes executed per daily batch during production rollout | ⚠️ |
| TC-M365-33 | A6 — DNS and domain cutover | Pilot user validation — login, MFA SMS, email send/receive, calendar, contacts, OneDrive, shared mailboxes | For each pilot user: (1) log in at `login.microsoftonline.com`; (2) complete MFA SMS enrolment; (3) send and receive a test email; (4) open calendar and contacts; (5) open OneDrive and confirm files; (6) open shared mailbox if applicable | All checks pass for all pilot users; no login failures, no missing data | No dedicated pilot phase — per-user validation performed during production rollout; all users validated | ⚠️ |
| TC-M365-34 | A6 — DNS and domain cutover | Pilot sign-off obtained from client | Obtain written sign-off from [Client] authorised representative confirming pilot validation is satisfactory and production rollout is approved | Signed sign-off document or email on file | No dedicated pilot phase — no formal pilot sign-off; production rollout proceeded without separate pilot approval (process deviation) | ❌ |
| TC-M365-35 | A6 — DNS and domain cutover | MX TTL reduced to ≤300s at Netregistry at least 48h before cutover | Query current MX TTL: `nslookup -type=MX [client-domain]` and check TTL value; confirm timing relative to MX switch | TTL ≤ 300s; confirmed at least 48h before Day 1 MX switch | Completed — TTL reduced before cutover (M4) | ✅ |
| TC-M365-36 | A6 — DNS and domain cutover | `[client-domain]` released from [Source Tenant] tenant and verified in [Client] | [Source Tenant] admin: remove `[client-domain]` from Domains; [Client] admin: add domain and complete TXT verification; update user UPNs to `@[client-domain]` | Domain shows as Verified in [Client] admin center; user UPNs updated | Completed 2026-03-31 | ✅ |
| TC-M365-37 | A6 — DNS and domain cutover | MX record updated to [Client] EOP endpoint | DNS query: `nslookup -type=MX [client-domain]` | MX record points to `[client]-com-au.mail.protection.outlook.com`; no Mimecast MX records present | Completed 2026-03-31 | ✅ |
| TC-M365-38 | A6 — DNS and domain cutover | SPF, DKIM selectors, and DMARC records published | DNS queries: `nslookup -type=TXT [client-domain]`; `nslookup -type=CNAME selector1._domainkey.[client-domain]`; `nslookup -type=TXT _dmarc.[client-domain]` | SPF includes [Client] `include:` value; both DKIM CNAME selectors resolve; DMARC record present | Completed | ✅ |
| TC-M365-39 | A6 — DNS and domain cutover | Forwarding rule active in [Source Tenant] for unmigrated users during rollout week | Exchange admin center ([Source Tenant]) → Mail flow → Rules → find forwarding rule; verify enabled | Rule targets unmigrated users; forwards to [Client] EOP; enabled and processing | Confirmed active during rollout week; removed post-migration | ✅ |
| TC-M365-40 | A7 — Post-migration validation | Per-user validation completed for all ~63 users | For each user: login, MFA, email send/receive, calendar, contacts, OneDrive, Teams, shared mailbox access | All ~63 users pass all validation steps; sign-off recorded per user | All users validated during rollout week (31 March 2026) | ✅ |
| TC-M365-41 | A7 — Post-migration validation | Shared mailbox access validated for all affected users | For each shared mailbox: confirm all delegated users can open in OWA; send a test email as the shared mailbox address | Delegated users can access shared mailboxes; sent items appear under correct mailbox | Validated; issues noted: faulty churn data caused mismatches and wrong names (M6); names fixed via aliases; mismatched mailboxes required resend | ✅ |
| TC-M365-42 | A7 — Post-migration validation | Mailbox permissions recreated — all 1,214 entries from `mailbox-permissions.csv` | Run `Set-DstSharedMailboxPermissions.ps1`; verify output; spot-check 5–10 entries in Exchange admin center | 0 errors during permission application; spot-checked permissions match source CSV | Permissions applied 2026-03-19 via Set-DstSharedMailboxPermissions.ps1 (M3) | ✅ |
| TC-M365-43 | A7 — Post-migration validation | ERP SMTP relay repointed to [Client] SMTP endpoint | Identify ERP SMTP configuration; update relay hostname/IP to [Client] SMTP endpoint; send a test email from ERP | Test email received from ERP system; no delivery failure; sent via [Client] relay | Completed post-MX switch (M5) | ✅ |
| TC-M365-44 | A7 — Post-migration validation | Forwarding rule removed from [Source Tenant] tenant | Exchange admin center ([Source Tenant]) → Mail flow → Rules → confirm forwarding rule has been deleted or disabled | Rule no longer present or disabled; inbound mail flows directly to [Client] EOP only | Removed post-rollout once all users migrated | ✅ |
| TC-M365-45 | A7 — Post-migration validation | Mimecast decommissioned | Mimecast admin console → verify [Client] MX records removed from Mimecast routing; confirm no mail flow via Mimecast | Mimecast no longer in inbound mail path for `[client-domain]`; service decommissioned | Status not confirmed post go-live — [Source Tenant]-side activity; coordinated separately | ⏳ |
| TC-M365-46 | A7 — Post-migration validation | DKIM/SPF/DMARC validated externally; mail hygiene monitoring active for ≥7 days post-cutover | Run MXToolbox checks: SPF lookup, DKIM lookup, DMARC lookup for `[client-domain]`; Microsoft Defender portal → Email & collaboration → Reports → confirm mail hygiene dashboards active | All DNS records pass external validation; Defender reports showing data for ≥7 days | Validated externally post-cutover; Defender monitoring active | ✅ |

---

## Execution Summary

| Area | Total TCs | Pass | Warn | Fail | Pending |
|------|-----------|------|------|------|---------|
| A1 — Identity and tenant setup | 6 | 6 | 0 | 0 | 0 |
| A2 — BitTitan setup and connectivity | 9 | 9 | 0 | 0 | 0 |
| A3 — Mailbox pre-stage | 5 | 5 | 0 | 0 | 0 |
| A4 — OneDrive pre-stage | 4 | 3 | 0 | 1 | 0 |
| A5 — SharePoint pre-stage | 6 | 6 | 0 | 0 | 0 |
| A6 — DNS and domain cutover | 9 | 6 | 3 | 1 | 0 |
| A7 — Post-migration validation | 7 | 6 | 0 | 0 | 1 |
| **Total** | **46** | **41** | **3** | **2** | **1** |

> **Warn (⚠️):** TC-M365-31/32/33 — no dedicated pilot phase; delta passes and validation completed in production rollout instead.
> **Fail (❌):** TC-M365-24 — OneDrive hard gate not enforced (D08 deviation); TC-M365-34 — no formal pilot sign-off obtained.
> **Pending (⏳):** TC-M365-45 — Mimecast decommission ([Source Tenant]-side activity; status not confirmed).

---

## Defects and Issues Raised

| ID | TC ID | Description | Severity | Status | Resolution |
|----|-------|-------------|----------|--------|------------|
| D08-M365 | TC-M365-24, TC-M365-34 | OneDrive hard gate and pilot sign-off not enforced — device resets proceeded without written acknowledgements and without a dedicated pilot phase | High | Open | Process deviation acknowledged; no data loss confirmed post-migration. Future projects must enforce gate. |
| M6-M365 | TC-M365-41 | Faulty churn data caused shared mailbox mismatches and wrong display names at cutover | Medium | Resolved | Display names corrected via email aliases; mismatched mailboxes required content to be resent to affected users |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — 46 test cases extracted from m365-tracker-v01.md phases 0–7 and SharePoint add-on workstream |
| v02 | 2026-04-09 | [Admin 2] | Post go-live update — actual results recorded for all TCs; A3/A5/A6/A7 statuses updated; execution summary revised (41 Pass / 3 Warn / 2 Fail / 1 Pending); defects D08 and M6 recorded |
