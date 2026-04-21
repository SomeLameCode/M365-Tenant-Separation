# Artefact Index — [Client] M365 Tenant Separation

> **Purpose:** One-line reference for every script and vault document in this project.
> Updated at the end of each session via `/end-session`.
>
> **Migrated from:** `wako-vault/project-progress.md` (Document Index section)

---

## Project Governance

| Document | Purpose |
|----------|---------|
| `README.md` | Root repo entry point — project name, one-liner, workstream overview, project management table |
| `_project-management/README.md` | `_project-management/` document index — describes all governance files, workflow diagram, session start/end protocol |
| `_project-management/project_charter.md` | PMI project charter — scope, objectives, deliverables, timeline (M0–M7), assumptions, risks, success criteria |
| `_project-management/wbs.md` | 114-task WBS — 3 workstreams (Azure, M365 Migration, Endpoint Management); progress counter; checkbox per task |
| `_project-management/project_log.md` | RAID log (Risks, Assumptions, Issues, Dependencies) — live status, updated each session |
| `_project-management/_session-log.md` | Management session log — RAID changes, decisions, WBS completions, governance updates (management activity only) |
| `_project-delivery/_session-log.md` | Delivery session log — scripts authored/executed, documents produced, migrations run, execution results |
| `_project-management/decision_log.md` | 32 key decisions (D-001 to D-032) — rationale, alternatives, dates |
| `_project-management/requirements.md` | 42 SOW acceptance criteria from Section 5.4 — priority, status, notes per requirement |
| `_project-management/artefact_index.md` | This file — one-line purpose per script and vault document |
| `.claude/commands/prj-upd-management.md` | `/prj-upd-management` slash command — two-pass (git + conversation) update of `_project-management/` governance docs at session end; owns `artefact_index.md` |
| `.claude/commands/prj-upd-delivery.md` | `/prj-upd-delivery` slash command — two-pass update of `_project-delivery/index.md` and `_delivery-status.md` at delivery session end |
| `_project-delivery/index.md` | Delivery document TOC — all active delivery docs (m365, epm, az) and archived files; sorted by workstream then lifecycle order |
| `_project-management/next-actions.md` | Single-screen daily priorities — 🔴 Must Do Now / 🟡 Do This Week / ⏳ Waiting; updated each session end |

---

## Design Documents

| Document | Purpose |
|----------|---------|
| `_project-delivery/m365-design-tenant-v01.md` | M365 tenant & email migration design — delivery version; objectives, scope, DNS current/target state, licencing, user provisioning, identity sequence, BitTitan migration method, pilot + rollout waves, pre-migration checklists, 24-step migration sequence, post-migration validation, rollback plan, gap register |
| `_project-delivery/_archive/m365-design-tenant-v11.md` | ARCHIVED — Word-converted source for m365-design-tenant-v01; delivery version at `_project-delivery/m365-design-tenant-v01.md` |
| `_project-delivery/m365-summary-s02-v01.md` | M365 design quick-reference — scope, migration method, DNS strategy, identity architecture, security baseline, Mimecast transition, licensing, risks, rollback, post-migration validation checklist |
| `_project-delivery/_archive/m365-log-s02-v01.md` | ARCHIVED — design evolution session log (historical record only) |
| `_project-delivery/epm-design-autopilot-v01.md` | Device migration design — Autopilot; objectives, scope, dependencies, assumptions, risks, requirements, architecture, device transition phases, MDM scope, pre-provisioning gates |
| `_project-delivery/_archive/epm-design-autopilot-v01.md` | ARCHIVED — Word-converted source for epm-design-autopilot-v01; delivery version at `_project-delivery/epm-design-autopilot-v01.md` |
| `_project-delivery/_archive/epm-design-disjoin-v01.md` | ARCHIVED — Manual disjoin design (superseded by D-001 / Autopilot approach) |
| `_project-delivery/_archive/epm-log-s02-v01.md` | ARCHIVED — Design evolution session log (historical record only) |
| `_project-delivery/_archive/epm-ref-workshop-v01.md` | ARCHIVED — Pre-Autopilot workshop template (outdated; no-Autopilot approach) |
| `_project-delivery/_archive/epm-ref-userprofile-migration-v01.md` | ARCHIVED — v0.1 user profile migration design (manual disjoin; superseded by D-001) |
| `_project-delivery/epm-summary-s02-v01.md` | EPM design quick-reference — condensed decisions, constraints, risks, MDM scope pre-condition, key architectural decisions |
| `_project-delivery/_archive/epm-summary-s02-v01.md` | ARCHIVED — vault source for epm-summary-s02-v01; delivery version at `_project-delivery/epm-summary-s02-v01.md` |
| `_project-delivery/_archive/prj-runbook-master-v01.md` | ARCHIVED — Master operational runbook (all workstreams — 6 colour-coded tracks); archived on vault clearance |
| `_project-delivery/_archive/prj-plan-migration-v01.md` | ARCHIVED — Consolidated cutover plan (Sections I–V); archived on vault clearance |
| `_project-delivery/prj-ref-observations-v01.md` | Post-engagement observations — lessons learned across M365, EPM, and PM; 12 items covering planning, comms, scope, and delivery approach |
| `src/how-to/delegate-user-administrator-role.md` | How-to guide — delegating User Administrator role in Entra for post-engagement staff management |

---

## Migration Trackers

| Document | Purpose |
|----------|---------|
| `_project-delivery/_archive/m365-tracker-v01.md` | ARCHIVED — M365 migration tracker; content absorbed into `m365-runbook-cutover-v01.md` (Phases 4–7, Key Risks) and delivery doc set (Sessions 1–8) |
| `_project-delivery/_archive/epm-tracker-v01.md` | ARCHIVED — content absorbed into epm-runbook-autopilot-v01.md (Risks section + Phase 5 post-provisioning) and delivery doc set (Sessions 1–10) |

---

## BitTitan / Migration Procedures

| Document | Purpose |
|----------|---------|
| `_project-delivery/_archive/m365-runbook-bittitan-account-setup-v01.md` | BitTitan dedicated-account + ApplicationImpersonation setup guide — superseded; approach rejected (D-007: ApplicationImpersonation deprecated Feb 2025; project uses API-only OAuth) |
| `_project-delivery/_archive/m365-runbook-bittitan-mailbox-prestage-v03.md` | BitTitan mailbox pre-stage procedure v03 — superseded by v04 |
| `_project-delivery/_archive/m365-runbook-bittitan-mailbox-prestage-v04.md` | BitTitan mailbox pre-stage procedure v04 — v03 + Part 11: Shared Mailbox Migration; superseded by v06 |
| `_project-delivery/_archive/m365-runbook-bittitan-mailbox-prestage-v05.md` | BitTitan mailbox pre-stage procedure v05 — v04 + Part 12: SharePoint inventory chapter; retained for history |
| `_project-delivery/_archive/m365-runbook-bittitan-mailbox-prestage-v06.md` | BitTitan mailbox pre-stage procedure v06 — v05 + Section 11.8: shared mailbox permission pipeline; superseded by v07 |
| `_project-delivery/_archive/m365-runbook-bittitan-mailbox-prestage-v07.md` | BitTitan mailbox pre-stage procedure v07 — combined user + shared mailbox runbook; superseded by split v01 runbooks below |
| `_project-delivery/m365-runbook-bittitan-mailbox-user-v01.md` | BitTitan user mailbox pre-stage runbook — EWS setup, Entra app registrations, endpoints, project config, bulk import, pre-stage passes, EWS size fix (Part 12), throttling relief (Annex A). Pre-stage complete ✅ 2026-03-24 |
| `_project-delivery/m365-runbook-bittitan-mailbox-shared-v02.md` | BitTitan shared mailbox pre-stage runbook — 23 mailboxes; destination creation, mapping CSV, BitTitan project config, Part 5.1 troubleshooting (`ExtendedEwsTimeout=1`), permission re-application (Parts 6–7). 21/23 complete; 2 deferred |
| `_project-delivery/m365-runbook-bittitan-onedrive-prestage-v02.md` | BitTitan OneDrive pre-stage runbook — delegated PKCE auth, account enablement order, source site unlock, provisioning verification, migration passes, hard gate (Part 10), Annex A (auth model correction), Annex B (lessons learned). Pre-stage complete ✅ 2026-03-24 |
| `_project-delivery/m365-runbook-bittitan-sharepoint-prestage-v02.md` | BitTitan SharePoint migration runbook — 15 library line items (11 Team + 3 Intranet + 1 [SP-Site-Src-1]); SC Admin requirements, destination site creation, MigrationWiz Document Project config, Verify Credentials, pre-stage/full pass, validation, cleanup. Blocked ⏳ awaiting Shared Document licences |
| `_project-delivery/_archive/m365-runbook-bittitan-mailbox-shared-v01.md` | BitTitan shared mailbox pre-stage procedure v01 — superseded by v02 |
| `_project-delivery/_archive/m365-runbook-bittitan-onedrive-prestage-v01.md` | BitTitan OneDrive pre-stage procedure v01 — separate app registrations model (superseded by v02) |
| `_project-delivery/_archive/m365-runbook-bittitan-sharepoint-prestage-v01.md` | SharePoint migration runbook v01 — superseded by v02 |
| `_project-delivery/m365-ref-crosstenant-migration-v01.md` | Reference: Microsoft native cross-tenant migration (`New-MigrationBatch`) — last-resort fallback if MigrationWiz cannot be unblocked; covers prerequisites, Azure app setup, `OrganizationRelationship`, MailUser destination object prep, batch creation/completion, limitations, and decision criteria |
| `_project-delivery/m365-testplan-migration-v01.md` | M365 tenant migration test plan — scope (in/out), 3-wave test approach (config validation, pilot, production cutover), 7 test areas (A1–A7), entry/exit criteria per area, 6 risks |
| `_project-delivery/m365-testcases-migration-v01.md` | M365 tenant migration test cases — 46 TCs across 7 areas; 24 passed (Phases 0–3 complete + partial SPO setup); 22 pending (pilot, cutover, post-migration) |
| `_project-delivery/m365-validation-migration-v01.md` | M365 tenant migration validation record — actual results for all 46 TCs; 24 Pass (identity, BitTitan setup, pre-stage phases); 22 Pending (pilot, cutover, post-migration); evidence sourced from tracker ✅ items and session log |
| `_project-delivery/m365-acceptance-migration-v01.md` | M365 tenant migration acceptance criteria — 14 SOW REQs (REQ-002 to REQ-042) mapped to M365 deliverables; identity and pre-stage phases done; cutover and handover pending; sign-off block included |
| `_project-delivery/m365-sop-tenant-management-v01.md` | M365 post go-live operational SOP — user lifecycle, mailbox/shared mailbox management, MFA and CA, Exchange Online health, OneDrive and SharePoint admin, BitTitan app secret renewal (due 2026-11-09), DNS and DMARC progression, troubleshooting, escalation |
| `_project-delivery/m365-runbook-cutover-v01.md` | M365 cutover runbook — pre-cutover gates, pilot execution, DNS pre-cutover (MX TTL reduction), MX switch sequence, cutover week delta passes, post-migration (permissions, ERP relay, Mimecast, DMARC progression), 7-day monitoring, sign-off |
| `_project-delivery/m365-asbuilt-tenant-v01.md` | M365 tenant as-built — tenant identity, Exchange Online (72 users, 23 shared mailboxes, 90 DGs), email security (EOP, Defender, SPF/DKIM/DMARC), OneDrive, SharePoint (13 sites), Teams, BitTitan migration summary, validation (46 TCs), design deviations, post-handover recommendations; accuracy-reviewed v1.2 DONE |

---

## Intune / Endpoint Management Docs

| Document | Purpose |
|----------|---------|
| `_project-delivery/epm-asbuilt-devices-v01.md` | EPM device migration as-built — Windows Autopilot enrolment (65 total; 47 clean; 18 Phase 2), Intune policy inventory (13 objects), user provisioning (72 users), OneDrive/KFM config, security and Defender policies, validation summary (28 TCs), design deviations (D1-D4), post-handover recommendations; DONE v01 2026-04-20 |
| `_project-delivery/epm-testplan-device-migration-v01.md` | Device migration test plan — 7 test areas, entry/exit criteria per phase, test approach (config validation then pilot then production), risks |
| `_project-delivery/epm-testcases-device-migration-v01.md` | Device migration test cases — 28 TCs across 7 areas; 20 passed (pilot complete), 8 pending (production rollout and post-provisioning) |
| `_project-delivery/epm-runbook-autopilot-v01.md` | Autopilot & Intune deployment runbook — 4 phases: Prerequisites, Minimum Viable Setup, Policy Deployment, Device Reset; references config guide for settings detail |
| `_project-delivery/_archive/epm-runbook-autopilot-bootstrap-v01.md` | ARCHIVED — merged into epm-runbook-autopilot-v01.md (Phase 1 and Phase 3) |
| `_project-delivery/_archive/epm-runbook-devmgmt-index-v01.md` | ARCHIVED — merged into epm-runbook-autopilot-v01.md (Phase 2) |
| `_project-delivery/epm-config-intune-v01.md` | Intune configuration guide — all policies and profiles; master checklist, settings tables, VPN and OneDrive profile cross-references |
| `_project-delivery/epm-config-profile-vpn-v01.md` | Azure VPN Gateway config guide — `CFG-[Client]-VPN-AzureGateway`; VPNv2 CSP; Always On, Entra ID auth, TrustedNetworkDetection, full XML, deployment steps |
| `_project-delivery/epm-config-profile-onedrive-v01.md` | OneDrive config guide — both tenants; [Source Tenant] source profile (6 settings, rationale) + [Client] deployed profile (tenant ID change, import steps, assignment, verification) |
| `_project-delivery/_archive/epm-config-intune-profile-onedrive-[source-tenant]-v01.md` | ARCHIVED — merged into epm-config-profile-onedrive-v01.md ([Source Tenant] chapter) |
| `_project-delivery/epm-validation-device-migration-v01.md` | Device migration validation record — 28 TCs with actual results, evidence, and dates; pilot phase complete (20 pass); 8 pending (production rollout and post-provisioning) |
| `_project-delivery/epm-acceptance-device-migration-v01.md` | EPM acceptance criteria register — SOW REQ mapped to EPM deliverables; outstanding actions before sign-off; customer sign-off block |
| `_project-delivery/epm-sop-device-management-v01.md` | Post go-live device management SOP — new device onboarding, offboarding/wipe, BitLocker key retrieval, LAPS, compliance monitoring, Defender/ASR, troubleshooting, update ring management, periodic maintenance |
| `_project-delivery/epm-analysis-mgr-comparison-v01.md` | Device transition method analysis — Manual Disjoin/Rejoin vs Windows Autopilot; rationale for Autopilot selection |
| `_project-delivery/epm-ref-script-devicehash-v01.md` | Get-SrcDeviceHash.ps1 synopsis — Intune script policy, SYSTEM context, collects Autopilot hardware hash and uploads to Azure Blob for [Client] import |
| `_project-delivery/m365-ref-smsmfa-script-v01.md` | MFA script family reference — v01/v02/v03 comparison, SMS + voice method config, Registration Campaign, CA policy, Entra portal verification checklist |
| `src/input/autopilot_wipe_sequence.md` | Operational pre-work and per-device checklist for Autopilot wipe/enrol sequence |

---

## Azure Delivery Documents

| Document | Purpose |
|----------|---------|
| `_project-delivery/azr-asbuilt-infrastructure-v01.md` | Azure consolidated as-built — hub-spoke networking, compute (ERP-PROD, ERP-SQL, mgt), storage ([storage-account-1], [storage-account-2]), backup/DR, monitoring, security/RBAC; design deviation table (D01-D10); open issues register (I01-I07) |
| `_project-delivery/azr-asbuilt-universalprint-v01.md` | Universal Print as-built — printer registration, connector, share configuration, Entra group assignment, print policies; deployed state as at 2026-04-13 |
| `_project-delivery/azr-acceptance-migration-v01.md` | Azure acceptance criteria — 14 SOW REQs (REQ-019 to REQ-042) mapped by theme: ERP Infrastructure, Azure Files, Cutover, Documentation and Handover; 11 outstanding actions; sign-off block |
| `_project-delivery/azr-validation-migration-v01.md` | Azure validation record — 66 component-based validation items across 6 areas; 35 Pass / 29 Pending / 2 Blockers (I01 ERP-SQL IRPending, I02 [storage-account-1]/data IRPending); pending workstreams table |
| `_project-delivery/azr-sop-infrastructure-v01.md` | Azure post go-live SOP — VM management (Bastion, start/stop, resize), backup monitoring (IRPending resolution), storage admin (AADKERB I03 procedure, RBAC model), security ops (ForeignGroup I04 / Gmail I05 removal), monitoring (KQL queries), firewall/VPN operations, troubleshooting, periodic maintenance |

---

## Azure Vault Sources (ARCHIVED)

| Document | Purpose |
|----------|---------|
| `_project-delivery/_archive/az-ref-infrastructure-discovery-v01.md` | ARCHIVED — raw resource-by-resource discovery output (64 KB); content absorbed into azr-asbuilt-infrastructure-v01.md |
| `_project-delivery/_archive/az-design-erp-migration-asperclient-v02.md` | ARCHIVED — [Provider] variant design; reference only; superseded by az-design-erp-migration-v01.md |
| `_project-delivery/_archive/az-design-erp-migration-v01.md` | ARCHIVED — comprehensive Azure design doc (28 KB); used as design intent reference for deviation table in azr-asbuilt-infrastructure-v01.md |
| `_project-delivery/_archive/az-asbuilt-networking-v01.md` | ARCHIVED — component as-built: hub-spoke VNets, Firewall, VPN GW, Bastion, NSGs, route tables, private endpoints, DNS; absorbed into azr-asbuilt-infrastructure-v01.md Section 2 |
| `_project-delivery/_archive/az-asbuilt-compute-v01.md` | ARCHIVED — component as-built: 6 VMs, disk layout, NIC/IP, VM extensions, backup state; absorbed into azr-asbuilt-infrastructure-v01.md Section 3 |
| `_project-delivery/_archive/az-asbuilt-storage-v01.md` | ARCHIVED — component as-built: both storage accounts, AADKERB status, file share RBAC, network access; absorbed into azr-asbuilt-infrastructure-v01.md Section 4 |
| `_project-delivery/_archive/az-asbuilt-backup-dr-v01.md` | ARCHIVED — component as-built: Recovery Services vault (AlwaysON immutability), 5 policies, protection states, DR gap; absorbed into azr-asbuilt-infrastructure-v01.md Section 5 |
| `_project-delivery/_archive/az-asbuilt-monitoring-v01.md` | ARCHIVED — component as-built: Log Analytics workspace, AMA per VM, DCRs, 5 alert rules, action group, gaps; absorbed into azr-asbuilt-infrastructure-v01.md Section 6 |
| `_project-delivery/_archive/az-asbuilt-security-v01.md` | ARCHIVED — component as-built: Defender plans (all Free), RBAC (83 assignments, 0 custom roles), MG hierarchy, P1/P2/P3 security concerns; absorbed into azr-asbuilt-infrastructure-v01.md Section 7 |

---

## PowerShell Scripts — [Source Tenant] Source Tenant (Read-Only)

| Script | Purpose |
|--------|---------|
| `src/endpoint-mgmt/Get-SrcDeviceHash.ps1` | Autopilot hardware hash collection — deployed via Intune policy; runs under SYSTEM; uploads to Azure Blob (SAS token); idempotent via marker file |
| `src/m365/Get-SrcMailboxInventory.ps1` | Inventory of mailboxes, shared mailboxes, distribution groups, mailbox permissions; outputs 4 CSVs to `output/m365-related/` |
| `src/m365/Get-SrcSharePointInventory.ps1` | SharePoint and OneDrive site inventory; outputs `sharepoint-sites.csv`, `onedrive-sites.csv` |
| `src/endpoint-mgmt/Get-SrcUserEntraAtributes.ps1` | Exports all Entra user attributes for in-scope users; output: `entra-user-attributes.csv` |
| `src/endpoint-mgmt/Get-SrcIntuneProfile.ps1` | Exports named Intune profile from [Source Tenant] tenant as JSON (legacy + Settings Catalog); param: `-ProfileName` (default: `OneDrive`) |
| `src/m365/Get-SrcSharedMailboxExport.ps1` | READ-ONLY — exports shared mailbox inventory, permissions, and BitTitan mapping CSV; input: `shared-mailbox.csv`; output: 3 CSVs |
| `src/m365/Get-SrcOneDriveSiteStatus.ps1` | READ-ONLY — checks `LockState`, storage, and last-modified for all [Source Tenant] source OneDrive personal sites; PS5.1 required |
| `src/m365/Set-SrcOneDriveUnlock.ps1` | MAKES CHANGES ([Source Tenant]) — force-unlocks all source OneDrive sites; optionally pre-adds Site Collection Admin; idempotent; PS5.1 |
| `src/m365/Get-SrcMailboxSizeLimits.ps1` | READ-ONLY — checks MaxSendSize/MaxReceiveSize for each in-scope [Source Tenant] mailbox; flags NeedsUpdate; outputs status CSV |
| `src/m365/Set-SrcMailboxSizeLimits.ps1` | MAKES CHANGES ([Source Tenant] EXO, scoped) — raises MaxSendSize/MaxReceiveSize to 150 MB on in-scope mailboxes only; outputs before/after CSV |
| `src/m365/Get-SrcDistributionGroups.ps1` | READ-ONLY ([Source Tenant] EXO) — exports all distribution groups and full membership to two CSVs (groups properties + flat members table); input for `Import-DstDistributionGroups.ps1` |
| `src/m365/Get-SrcSharePointLibraries.ps1` | READ-ONLY ([Source Tenant]) — enumerates non-hidden document libraries on all sites in scope (Team + Communication); confirms display name vs URL path; outputs `sharepoint-libraries.csv`; PS7 + Microsoft.Graph |
| `src/m365/Get-SrcStarSitePermissions.ps1` | READ-ONLY ([Source Tenant]) — Phase 1 SP permissions re-export; filtered to 13 in-scope sites from `SharepointSitesToMigrate.csv`; uses Graph to resolve M365 Group GUIDs to individual UPNs; outputs `dst-site-permissions.csv`; PS7 + Microsoft.Graph + SPO |

---

## PowerShell Scripts — Diagnostic / Troubleshooting

| Script | Purpose |
|--------|---------|
| `src/m365/Get-DstSharedMailbox-Troubleshooting.ps1` | READ-ONLY — diagnoses shared mailboxes failing MigrationWiz "destination endpoint failed to respond"; checks EWSEnabled, RecipientTypeDetails, size limits, folder count, mailbox stats on [Client] destination; input: `src/input/shared-mailboxes-troubleshooting.csv`; outputs timestamped CSV |

---

## PowerShell Scripts — [Client] Tenant (Write)

| Script | Purpose |
|--------|---------|
| `src/endpoint-mgmt/Import-DstAutopilotHashes.ps1` | Autopilot hash import — runs against [Client] Intune (original; superseded by `ImportLocal` version) |
| `src/endpoint-mgmt/archive/Import-DstAutopilotHashesLocal.ps1` | ARCHIVED — MAKES CHANGES — [Client] Intune. Imports Autopilot hashes from local `input/toimport/` via Graph API; run-scoped report; PS7 required |
| `src/endpoint-mgmt/archive/Set-DstAllUsers-SMSMFA_v01.ps1` | ARCHIVED — MFA config v01 — MSOnline module (deprecated); superseded |
| `src/endpoint-mgmt/archive/Set-DstAllUsersSMSMFA_v02.ps1` | ARCHIVED — MFA config v02 — Graph-only; SMS + Voice + Registration Campaign; superseded |
| `src/endpoint-mgmt/Set-DstAllUsersSMSMFA_v03.ps1` | MFA config v03 (recommended) — Graph-only; adds CA policy "Require MFA" in report-only mode |
| `src/endpoint-mgmt/Import-DstUsers.ps1` | MAKES CHANGES — [Client] Entra. Bulk import via `Invoke-MgGraphRequest`; accounts created disabled; supports `-PilotOnly` and `-TenantId`; idempotent; browser auth (D-027/D-028) |
| `src/endpoint-mgmt/Update-DstUserTempPasswords.ps1` | Pure CSV transform — generates unique 12-char temp passwords; outputs `_v02.csv` + password reference CSV (not committed) |
| `src/m365/Add-DstUsersToGroup.ps1` | MAKES CHANGES — [Client] Entra. Adds all users from import CSV to `Grp-M365-BusinessPremium`; idempotent |
| `src/m365/Import-DstSharedMailboxes.ps1` | MAKES CHANGES — [Client] EXO. Creates 23 shared mailboxes from `shared-mailboxes-import.csv`; idempotent; supports `-PilotOnly` |
| `src/endpoint-mgmt/Set-DstUsersAccountEnabled.ps1` | MAKES CHANGES — [Client]. Enables any disabled user accounts via Microsoft Graph; skips already-enabled; PS7 |
| `src/m365/Request-DstOneDriveProvisioning.ps1` | MAKES CHANGES — [Client] SPO. Requests OneDrive provisioning via `Request-SPOPersonalSite`; idempotent; PS5.1 |
| `src/m365/Request-DstOneDriveProvisioning_v02.ps1` | MAKES CHANGES — alternative provisioning via `Invoke-MgGraphRequest GET /users/{upn}/drive` (Graph); PS7; fallback for new-tenant SPO timer delays; browser auth (D-027/D-028) |
| `src/m365/Get-DstOneDriveProvisioningStatus.ps1` | READ-ONLY — verifies OneDrive provisioning status per user; outputs Provisioned/NotProvisioned/Error CSV; hard gate check; PS5.1 |
| `src/m365/New-DstSharedMailboxPermissionsCsv.ps1` | Offline filter (no tenant connection) — produces `dst-shared-mailbox-permissions.csv` and skip audit log from [Source Tenant] permissions export |
| `src/m365/Set-DstSharedMailboxPermissions.ps1` | MAKES CHANGES — [Client] EXO. Applies FullAccess, SendAs, SendOnBehalf from filtered CSV; idempotent; supports `-PilotMailbox` |
| `src/m365/Set-DstMailboxSizeLimits.ps1` | MAKES CHANGES — [Client] EXO. Raises MaxSendSize/MaxReceiveSize to 150 MB on all mailboxes (user + shared); updates MailboxPlan; outputs before/after CSV |
| `src/m365/New-DstSharePointSites.ps1` | SUPERSEDED for Team sites by `New-DstTeamSites.ps1` — original STS#3 site creation (no M365 Group); still used for Communication sites (`SITEPAGEPUBLISHING#0`); PS5.1 |
| `src/m365/New-DstTeamSites.ps1` | MAKES CHANGES — [Client] SPO + Teams. Deletes STS#3 Team sites, purges URLs, recreates as full M365 Group + Teams + SharePoint via `New-Team`; same URL slugs; skips rows with `Status=Done` in input CSV; `-SiteFilter` for single-site runs; PS5.1 |
| `src/m365/Convert-DstSiteToTeams.ps1` | ABANDONED APPROACH (kept as record) — attempted groupify of existing STS#3 sites via Graph/PnP; blocked by auth issues (D-026); superseded by `New-DstTeamSites.ps1` |
| `src/m365/Set-DstSharePointPermissions.ps1` | MAKES CHANGES — [Client] SPO. Reads `input\dst-sp-permissions-applied.csv` (one row per member, DestMember already mapped; no UPN conversion). Applies SC Admin, default groups, custom groups; `-ListOnly` dry-run; idempotent; PS5.1 |
| `src/m365/Set-SrcUPNsForDomainRelease.ps1` | MAKES CHANGES ([Source Tenant] on-prem AD) — changes user UPNs, mail attribute, and proxyAddresses from @[client-domain] to @[source-tenant-domain]; dry run default; `-Commit` to apply; NotFound rows = shared mailboxes for EXO manual handling |
| `src/m365/Set-SrcGalHideAndForward.ps1` | MAKES CHANGES ([Source Tenant] on-prem AD) — hides 59 migrated users from [Source Tenant] GAL and sets SMTP forwarding to @[client-domain] via `Set-ADUser`; AD Connect hybrid prevents EXO direct writes (D-032); requires domain-joined machine; input: `src/m365/input/users-hide-gal.txt` |
| `src/m365/Copy-DstSharedMailboxContent.ps1` | SUPERSEDED — EXO PST export/import script (authored for Location4 mailbox copy); approach invalid in Exchange Online (`New-MailboxExportRequest` is on-premises only — D-034); intra-tenant mailbox copy performed via BitTitan MigrationWiz instead; retained as reference |
| `src/m365/Import-DstDistributionGroups.ps1` | MAKES CHANGES ([Client] EXO) — recreates [Source Tenant] distribution groups from export CSVs; maps member addresses @[source-tenant]->@[client-domain]; idempotent; [Source Tenant]-only members logged as Skipped-NotFound; input: two CSVs from `Get-SrcDistributionGroups.ps1` |
| `src/m365/Set-DstUserUPNs.ps1` | MAKES CHANGES — [Client] Entra. Updates all user UPNs from @[destination-tenant].onmicrosoft.com to @[client-domain]; dry run / single user / full run modes; PS7 + browser auth |
| `src/endpoint-mgmt/Set-DstUserPassword-Rest.ps1` | MAKES CHANGES — [Client] Entra. Admin password reset via Graph Auth Methods API (`resetPassword`); no module dependency (pure REST + device code); displays system-generated temp password; custom passwords blocked by CA policy (D-031) |
| `src/endpoint-mgmt/archive/Set-DstUserPassword.ps1` | ARCHIVED — SUPERSEDED by Set-DstUserPassword-Rest.ps1 -- initial Graph PS SDK attempt; blocked at `Update-MgUser` / `passwordProfile` PATCH (403, CA policy) |
| `src/endpoint-mgmt/archive/Set-DstUserPassword-Msol.ps1` | ARCHIVED — NOT FUNCTIONAL in this environment -- MSOnline `Set-MsolUserPassword` fallback; module unavailable; proxy blocks legacy auth endpoint |
| `src/endpoint-mgmt/Test-DstGraphConnectivity.ps1` | READ-ONLY diagnostic -- device code auth; GET /me, /organization, /users?top=5; confirms Graph connectivity, tenant identity, and user read access for [Client] |
| `src/endpoint-mgmt/intune/nitro/install.ps1` | Intune Win32 pkg -- Nitro install script; MSI (`msiexec /i /qn`) or EXE; placeholders to populate after first run |
| `src/endpoint-mgmt/intune/nitro/uninstall.ps1` | Intune Win32 pkg -- Nitro uninstall script; MSI by product GUID or EXE uninstaller path; placeholders to populate after first run |
| `src/endpoint-mgmt/intune/nitro/detect.ps1` | Intune Win32 pkg -- Nitro detection script; registry scan for `DisplayName like 'Nitro*'`; exit 0 = installed, exit 1 = not installed |
| `src/endpoint-mgmt/Import-DstIntuneOneDriveProfile.ps1` | MAKES CHANGES — [Client] Intune. POSTs cleaned OneDrive Settings Catalog JSON to Graph `configurationPolicies`; PS7; assign to `GRP-[Client]-AutopilotDevices` in portal post-import |
| `src/endpoint-mgmt/intune/intune-profile-OneDrive-catalog.json` | Exported Intune Settings Catalog profile for OneDrive ([Client]); input for `Import-DstIntuneOneDriveProfile.ps1` |
| `src/endpoint-mgmt/intune/intune-profile-OneDrive-dst-newco.json` | Deployed OneDrive Intune profile JSON — [Client] tenant; post-import artefact |

---

## PowerShell Scripts — Azure / Multi-Tenant (Read-Only)

| Script | Purpose |
|--------|---------|
| `src/azure/Get-DstAzureStructure.ps1` | Read-only Azure management group hierarchy + subscription snapshot; outputs 2 CSVs |
| `src/azure/Get-DstAzureNetworking.ps1` | READ-ONLY — VNets, subnets, NSGs, VPN GW, Bastion, Firewall, route tables, private endpoints, private DNS zones, VNet peerings, public IPs across all subscriptions |
| `src/azure/Get-DstAzureCompute.ps1` | READ-ONLY — VM inventory, NIC/IP details, disk layout, VM extensions, managed disks, availability sets across all subscriptions |
| `src/azure/Get-DstAzureStorage.ps1` | READ-ONLY — storage accounts, file shares (quota, protocol, tier), blob containers, identity auth (AADKERB), network access config |
| `src/azure/Get-DstAzureBackup.ps1` | READ-ONLY — Recovery Services vaults, backup policies, protected VMs, protected file shares, recent job history |
| `src/azure/Get-DstAzureMonitoring.ps1` | READ-ONLY — Log Analytics workspaces, VM extensions (per-VM), DCRs, metric/query alert rules, action groups, Automation accounts |
| `src/azure/Get-DstAzureSecurity.ps1` | READ-ONLY — Defender for Cloud pricing plans, security contacts, secure scores, JIT policies, Key Vaults |
| `src/azure/Get-DstAzureRBAC.ps1` | READ-ONLY — role assignments (scope parsed to Subscription/ResourceGroup/Resource), custom role definitions; deduplicates across subscriptions |

---

## PowerShell Scripts — Data Transformation

| Script | Purpose |
|--------|---------|
| `src/endpoint-mgmt/New-DstUserImportCsv.ps1` | Transforms [Source Tenant] Entra attributes export → [Client] bulk import CSV format |
| `src/endpoint-mgmt/New-DstUsersDeviceSerial.ps1` | Bridges user-device mapping to hash import; stages CSVs into `input/toimport/`; enriches with serial numbers |
| `src/m365/New-DstSharedMailboxImportCsv.ps1` | Pure CSV transform — reads shared mailbox inventory, writes import CSV (DisplayName, Alias, PrimarySmtpAddress, HiddenFromGAL) |
| `src/endpoint-mgmt/Get-DstAutopilotHashesLocal.ps1` | Downloads Autopilot hash CSVs from Azure Blob (Shared Key auth) to local timestamped folder |

---

## Utility Scripts

| Script | Purpose |
|--------|---------|
| `src/m365/dns_check.bat` | DNS verification for `[client-domain]` — queries MX, TXT/SPF, DMARC, DKIM (M365 + Mimecast selectors), NS, SOA, and Autodiscover CNAME via Google DNS ([IP-REDACTED]); saves output to `dns_results_[client].txt` |

---

## Input Data

| Item | Purpose |
|------|---------|
| `src/input/SharepointSitesToMigrate.csv` | Confirmed SharePoint migration scope — 13 sites (11 Team + 2 Communication) |
| `src/input/migrationwiz-document-lineitems.csv` | MigrationWiz Quick Add import — 15 confirmed SharePoint line items; SourceItem/DestinationItem paths confirmed |
| `src/endpoint-mgmt/input/users-all.txt` | Full UPN list of all [Client] users (consolidated; supersedes per-batch txt files) |
| `src/endpoint-mgmt/input/users.txt` | UPN list used for general user account operations |
| `src/m365/input/users-hide-gal.txt` | 59 [Source Tenant] UPNs for GAL hide + SMTP forward operation (input for `Set-SrcGalHideAndForward.ps1`) |
| `src/endpoint-mgmt/input/Done/` | Archived device hash CSVs post-import — LAPTOP-RI4BDL4G, UNITED-DUN07, UNITED-DUN1812, UNITED-DUN1902, UNITED-QUE-CAD1 |
| `temp/user-import-0331.md` | Runsheet for SKambaj single-user import — ordered steps: CSV transform, Import-DstUsers, Add-DstUsersToGroup, licence verification |
| `src/azure/Output/` | Azure discovery output CSVs (networking, compute, storage, backup, monitoring, security, RBAC) |
| `_project-delivery/_archive/` | All archived and superseded documents — vault sources, versioned-out delivery docs, superseded designs |
