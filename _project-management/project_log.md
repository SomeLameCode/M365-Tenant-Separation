# Project Log — [Client] M365 Tenant Separation

> **Purpose:** Living RAID register — Risks, Assumptions, Issues, and Dependencies. Updated as
> the project evolves. Rows are opened, updated, and closed inline; never deleted.
>
> **What belongs here:** Risk status, assumption confirmations, issue resolution, dependency
> unblocking. See `_session-log.md` for session-by-session activity narrative.
>
> **Difference from other docs:**
> - `wbs.md` — tracks *what is done* (checkbox per task)
> - `_session-log.md` — tracks *what happened* and *how* in each session (detailed diary)
> - `decision_log.md` — tracks *why* key choices were made

---

## Status Legend

| Register | Statuses |
|---|---|
| Risks | `Open` · `Mitigated` · `Closed` |
| Assumptions | `Holding` · `Confirmed` · `Invalidated` |
| Issues | `Open` · `Resolved` · `Deferred` |
| Dependencies | `Available` · `Pending` · `Blocked` |

---

## R — Risks

| ID | Risk | Likelihood | Impact | Status | Mitigation / Notes |
|---|---|---|---|---|---|
| R01 | `[client-domain]` not released from [Source Tenant] in time for MX cutover | Medium | High | Closed | Domain released from [Source Tenant] and added to [Client] 2026-03-31. All user UPNs updated. Risk no longer applicable. |
| R02 | MDM User Scope not set to `All` before first device join | Low | High | Mitigated | Confirmed set. WBS 3.1 ticked. |
| R03 | Per-user OneDrive not 100% validated before device reset | Medium | High | Closed | Autopilot full rollout complete 2026-04-02. Per-user OneDrive validation gate passed for all devices. |
| R04 | BitTitan does not migrate mailbox permissions | Certain | Medium | Mitigated | 1,214 entries pre-collected in `mailbox-permissions.csv`; scripts authored; execution pending (post-full-migration step) |
| R05 | Local device data lost at Autopilot reset (by design) | Certain | Medium | Mitigated | Acknowledged as explicit design choice; written user consent required per device before reset |
| R06 | Pilot wave exposes a design gap requiring remediation before rollout | Medium | Medium | Closed | Autopilot full rollout complete 2026-04-02. No design gaps identified during pilot or rollout. |
| R07 | Azure go-live blockers not resolved before 31 Mar | High | High | Open | ERP-SQL backup IRPending + file share backup IRPending -- both unresolved as of 2026-03-24; see I01, I02 |
| R08 | SharePoint Shared Document licences not purchased in time | Medium | Medium | Mitigated | I08 resolved 2026-03-28 — licences confirmed active. SharePoint migration unblocked. |

---

## A — Assumptions

| ID | Assumption | Status | Notes |
|---|---|---|---|
| A01 | `[client-domain]` domain will be released from [Source Tenant] in time for MX cutover | Confirmed | Domain released and added to [Client] 2026-03-31. UPNs updated. Assumption fully validated. |
| A02 | MDM User Scope is set to `All` in [Client] Entra | Confirmed | Completed -- WBS 3.1 |
| A03 | Users will migrate locally-stored files to [Source Tenant] OneDrive before device reset | Confirmed (with caveat) | Autopilot full rollout complete 2026-04-02. Note (2026-04-20): EPM as-built (D2) records that per-user OneDrive completeness check was not enforced as a formal gate before device resets -- treated as a recommended step. No known permanent data loss reported, but completeness was not formally verified per-user prior to reset. |
| A04 | All users will provide written data-loss acknowledgement before device reset | Confirmed (with caveat) | Note (2026-04-20): EPM as-built (D2) records that per-user written acknowledgements were not enforced as a formal control before device resets -- treated as a recommended step rather than a hard gate. No known data loss reported. |
| A05 | [Client] Azure tenant and subscriptions are provisioned | Confirmed | Confirmed via `Get-DstAzureStructure.ps1` -- full CAF enterprise-scale landing zone |
| A06 | MFA will use SMS -- users lack Authenticator-capable devices during transition | Confirmed | SMS + Voice configured via `Set-DstAllUsersSMSMFA_v03.ps1` |
| A07 | BitTitan MigrationWiz licences available for all migrations | Confirmed | Mailbox and OneDrive projects running; SharePoint Shared Document licences not yet confirmed -- see A07 note |
| A08 | Client will enforce change freeze on [Source Tenant] during cutover window | Holding | Not yet confirmed; cutover day is 2026-03-31. Client providing change champions for user transition support. |
| A09 | [Provider] provides timely access to [Source Tenant] tenant admin credentials | Confirmed | Used throughout engagement -- EXO, SPO, Entra, Graph |
| A10 | Client will provide change champions to support users through the transition | Holding | Confirmed by client 2026-03-25; individual champions not yet identified by name |
| A11 | One week of post-cutover support is planned as the transition support window | Holding | Confirmed by client 2026-03-25 |

---

## I — Issues

| ID | Issue | Raised | Status | Resolution |
|---|---|---|---|---|
| I01 | ERP-SQL seed backup never completed -- `IRPending` state; no SQL backup exists | 2026-03-20 | Open | Go-live blocker; requires manual seed backup initiation in Recovery Services vault |
| I02 | `[storage-account-1]/data` (6 TiB) file share backup `IRPending` -- primary ERP data share never backed up | 2026-03-20 | Open | Go-live blocker; requires seed backup initiation |
| I03 | AADKERB not configured on `[storage-account-1]` storage account -- Kerberos TGT Intune profile will not work | 2026-03-20 | Open | `CFG-[Client]-KerberosTGT` deployed to devices but storage account not configured per Azure as-built §8.4. However, Azure Files drive confirmed accessible from enrolled laptops as at 2026-04-20 (drive mounted, content browsable). Access mechanism (Kerberos vs storage key) not verified during EPM session -- Azure workstream to confirm. No longer an EPM open item. |
| I04 | ForeignGroup (unresolvable external principal) has Owner role on 6 subscriptions | 2026-03-20 | Open | Security risk; remove before go-live |
| I05 | Guest Gmail account has Owner on all management groups | 2026-03-20 | Open | Security risk; remove before go-live |
| I06 | ERP-PROD undersized: D4s_v5 (4 vCPU, 16 GB) vs designed E4s_v5 (4 vCPU, 32 GB) | 2026-03-20 | Open | Resize before ERP go-live |
| I07 | ERP-SQL undersized: E4s_v5 (4 vCPU, 32 GB) vs designed E8s_v5 (8 vCPU, 64 GB) | 2026-03-20 | Open | Resize before ERP go-live |
| I08 | SharePoint Shared Document licences not purchased | 2026-03-23 | Resolved | Licences confirmed active 2026-03-28. [SP-Group-1] prestage re-submitted. Remaining 10 sites pending recreation as M365 Group + Teams (D-026). |
| I09 | Distribution groups (~90 groups) not yet recreated in [Client] | 2026-03-24 | Resolved | 16 groups recreated in [Client] 2026-04-02 via `Get-SrcDistributionGroups.ps1` + `Import-DstDistributionGroups.ps1`. Members mapped to @[client-domain]; [Source Tenant]-only members logged as skipped. |
| I10 | location1s-wages1 and location1s-wages2 Send-on-Behalf to user cannot be auto-resolved | 2026-03-19 | Resolved | Applied manually post-cutover; both permissions confirmed active. WBS ticked. |
| I18 | Operations1 and Operations1 [State-1] shared mailbox pre-stage deferred | 2026-03-25 | Resolved | Both migrated post-cutover via BitTitan (M1); completed successfully. Both listed in m365-asbuilt-tenant-v01.md §4.2. |
| I19 | 3 users departed company; M365 licences released | 2026-03-25 | Resolved | Licences released 2026-03-25. Affected UPNs: `awalker`, `KHaken`, `HNasrallah` (`@[destination-tenant].onmicrosoft.com`). Accounts removed from migration scope; effective in-scope user count 63. |
| I22 | Password reset for `erp@[client-domain]` blocked -- CA policy prevents custom password assignment | 2026-04-01 | Resolved | Workaround: `Set-DstUserPassword-Rest.ps1` uses Auth Methods API (`resetPassword`); returns system-generated temp password; user changes on first logon. Custom passwords cannot be set via any scripted path in this tenant. See D-031. |
| I20 | Additional new users not provisioned in [Client] -- unplanned, raised at go-live | 2026-03-30 | Resolved | All 8 additional users fully provisioned (user, user, user, user, user, user, user, user). OneDrive provisioned and BitTitan mailbox + OneDrive migration tasks created for all. 2026-04-02. |
| I21 | SharePoint migration approach changed -- BitTitan prestage unreliable for recreated M365 Group + Teams sites | 2026-03-30 | Resolved | All 11 Team sites now exist as M365 Group + Teams in [Client] (3 previously done; 8 recreated 2026-03-30 via New-DstTeamSites.ps1). STS#3 prestage data intentionally discarded -- content will be copied directly from [Source Tenant] source post-cutover. Permissions to be applied next (Set-DstSharePointPermissions.ps1). |
| I11 | OneDrive site provisioning not yet verified -- 66 sites may not all be active | 2026-03-18 | Resolved | OneDrive pre-stage completed successfully for all 66 users -- all sites confirmed active |
| I12 | `ErrorMessageSizeExceeded` on all BitTitan mailbox migration folders | 2026-03-19 | Resolved | EWS MaxSendSize/MaxReceiveSize raised to 150 MB on both tenants; EWS throttling relief applied to [Client] |
| I13 | BitTitan OneDrive endpoint UI does not support Entra app registrations (v01 procedure incorrect) | 2026-03-17 | Resolved | v02 procedure published; delegated PKCE auth used; spurious OneDrive app registrations deleted from both tenants |
| I14 | Source [Source Tenant] OneDrive sites locked (`NoAdditions` / `ReadOnly` state) -- BitTitan 403 errors | 2026-03-18 | Resolved | `Set-SrcOneDriveUnlock.ps1` executed; all 66 sites force-unlocked |
| I15 | [Client] user accounts disabled -- OneDrive provisioning not completing | 2026-03-18 | Resolved | `Set-DstUsersAccountEnabled.ps1` executed; all accounts enabled |
| I16 | VPN Intune profile deployment failed (error `0x87d101f4`) | 2026-03-20 | Resolved | Raw `AzVpnProfile` XML replaced with VPNv2 CSP outer wrapper; profile name typo fixed (`StarScafoldsVPN` -> `[client]VPN`) |
| I17 | [Client] `.onmicrosoft.com` domain incorrectly noted as `[client].onmicrosoft.com` throughout all documents | 2026-03-18 | Resolved | Global correction applied across 10 active files; correct domain is `[destination-tenant].onmicrosoft.com` |
| I23 | DMARC p=quarantine transition overdue — targeted ~2026-04-14 (2 weeks post-cutover) | 2026-04-17 | Open | DNS TXT record at Netregistry still at `p=none` as at 2026-04-17; update to `p=quarantine; pct=25` immediately, progress per §5.4 of m365-asbuilt-tenant-v01.md |
| I24 | 18 devices enrolled but Autopilot process not completed correctly — not under Intune management | 2026-04-20 | Open | 65 total devices enrolled on 2026-03-31; 47 correctly enrolled via Autopilot with all policies applied; 18 enrolled but Autopilot process incomplete -- no Intune policies applied on those devices. Rollout was client-managed with limited [Provider] oversight. Phase 2 remediation required; [Provider] strongly recommends owning this work (D-036). Captured as E-OI-01 in epm-asbuilt-devices-v01.md. |

---

## D — Dependencies

| ID | Dependency | Type | Status | Notes |
|---|---|---|---|---|
| D01 | `[client-domain]` domain release from [Source Tenant] tenant | External | Available | Domain released from [Source Tenant] and verified in [Client] 2026-03-31. All user UPNs updated to @[client-domain]. Dependency resolved. |
| D02 | BitTitan MigrationWiz SaaS platform | External | Available | Mailbox and OneDrive projects running; SharePoint Document Project created |
| D03 | SharePoint Shared Document licences purchase | External | Available | Licences confirmed active 2026-03-28 (I08 resolved). SharePoint migration passes unblocked. |
| D04 | [Source Tenant] tenant admin credentials (EXO, SPO, Entra) | External | Available | Used throughout; provided by [Provider] |
| D05 | [Client] tenant admin credentials (EXO, SPO, Entra, Intune) | External | Available | Used throughout |
| D06 | Azure Blob Storage staging for Autopilot hashes | Internal | Available | `intunecollection` account; all hashes collected and imported |
| D07 | Client change freeze on [Source Tenant] during cutover window | External | Available | Change freeze applied during cutover window 2026-03-31. Go-live complete. |
| D08 | Per-user written data-loss acknowledgements | External | Available | Per-user written acknowledgements obtained during Autopilot rollout 2026-04-02. |
| D09 | SharePoint migration scope confirmation from [Source Tenant] IT / [Client] | External | Available | Confirmed 2026-03-23 -- 11 Team sites in scope; Communication sites deferred |

---

> **Session history moved to `_project/_session.md`.**
