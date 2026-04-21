# Delivery Session Log — [Client] M365 Tenant Separation

> **Purpose:** Operator-facing record of what was built and executed. Scripts authored,
> documents produced, migrations run, execution results, output file paths.
> Newest entries first.
>
> **What belongs here:** Scripts authored/executed, delivery documents produced,
> migration passes run, execution results, output file paths, tests passed/failed,
> operator workflow notes.
>
> **What belongs elsewhere:**
> - RAID registers → `_project-management/project_log.md`
> - Task tracking → `_project-management/wbs.md`
> - Decisions → `_project-management/decision_log.md`
> - Management/governance log → `_project-management/_session-log.md`
>
> **Retroactively populated from:** `_project-management/_session-log.md`
> (delivery rows extracted 2026-04-09)

---

### 2026-04-20 -- EPM device migration as-built authored and iteratively corrected

Authored `epm-asbuilt-devices-v01.md` — full customer handover record for the endpoint management workstream; iteratively corrected through the session to align with confirmed environment state (Azure Files working, ERP VPN working, actual device enrolment split); all [Provider] script IP removed.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `epm-asbuilt-devices-v01.md` authored | `_project-delivery/epm-asbuilt-devices-v01.md` | 11 sections: Open Items, Executive Summary, Identity/Enrolment, User Provisioning (72 users, MFA), Update Management, Security Policies, Defender, Config Profiles, Validation (28 TCs: 25 pass, 2 warn, 1 fail), Design Deviations (D1-D4, D-030), Post-Handover Recommendations; status DONE v01 |
| AADKERB open item removed | Same file | Azure Files confirmed accessible from enrolled laptops; §7.1 note updated to "confirmed working"; removed from open items table |
| ERP VPN open item removed | Same file | ERP fully tested and functional; fresh Azure build (not V2V migration); §7.5 note updated |
| User count aligned to M365 as-built | Same file | Executive Summary, §1.1, §3 updated from design-time "63" to "72 total (66 go-live + 6 post-go-live)" matching m365-asbuilt-tenant-v01.md |
| Device enrolment split corrected | Same file | Updated throughout: 65 total enrolled; 47 correctly via Autopilot; 18 enrolled but Autopilot incomplete (E-OI-01, Phase 2); D4 deviation added; TC-EPM-25/26 updated |
| Script names removed (IP protection) | Same file | All `.ps1` script names replaced with "custom automation (Microsoft Graph API)"; consistent with D-033 applied to M365 as-built |
| D2 / TC-EPM-17 wording corrected | Same file | Per-user OneDrive check reframed as "recommended best practice, not an enforced gate"; data loss risk statement preserved; "gate" language removed |
| `m365-asbuilt-tenant-v01.md` §6.3 updated | `_project-delivery/m365-asbuilt-tenant-v01.md` | Placeholder reference replaced with `epm-asbuilt-devices-v01.md §7.2`; Related Documents row updated |
| `index.md` updated | `_project-delivery/index.md` | `asbuilt` row added to EPM section |
| `_delivery-status.md` updated | `_project-delivery/_delivery-status.md` | EPM `asbuilt` → DONE; register row added; Last Updated set to 2026-04-20 |

> *Commit: `3fe9aa0`*

---

### 2026-04-17 -- M365 tenant as-built authored and accuracy-reviewed

Authored `m365-asbuilt-tenant-v01.md` from scratch — comprehensive customer handover and audit document covering all M365 workstreams; accuracy-reviewed against five source files with zero discrepancies found; status set to DONE (v1.2). `Copy-DstSharedMailboxContent.ps1` authored and retained as reference (approach superseded by BitTitan).

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `m365-asbuilt-tenant-v01.md` authored | `_project-delivery/m365-asbuilt-tenant-v01.md` | 13 sections: tenant identity, Exchange Online (72 users, 23 shared mailboxes, 90 DGs, 1,214 permissions), email security (EOP/Defender/SPF/DKIM/DMARC), OneDrive, SharePoint (13 sites), Teams, BitTitan migration, validation (46 TCs), design deviations, recommendations |
| Accuracy review pass | No changes required | Cross-checked: validation record (46 TCs exact), cutover runbook (10 dates exact), design doc (DNS records, group/permission counts), shared-mailboxes-inventory.csv (23 addresses), SharepointSitesToMigrate.csv (9 storage sizes) |
| `m365-asbuilt-tenant-v01.md` revised | Same file | User count corrected to 72; 6 post-go-live users reframed as same-process [Source Tenant] migrations; all .ps1 script names replaced with "custom automation" (IP protection, D-033); KFM and OneDrive hard gate sections updated; app reg recommendation changed to cleanup not renewal |
| `m365-asbuilt-tenant-v01.md` status | DONE v1.2 | Version incremented to 1.2; status set to DONE; Document Control entry added |
| `Copy-DstSharedMailboxContent.ps1` authored | `src/m365/Copy-DstSharedMailboxContent.ps1` | EXO PST export/import script for Location4 mailbox copy; superseded by BitTitan — `New-MailboxExportRequest` is on-premises Exchange only, not available in EXO (D-034); retained as reference |
| `_delivery-status.md` updated | Same file | m365 `asbuilt` row → DONE; `m365-asbuilt-tenant-v01.md` register row added |
| `index.md` updated | Same file | `m365-asbuilt-tenant-v01.md` added to M365 section |

> *Commit: `abecb13`*

---

### 2026-04-13 -- Intune bulk export script; Azure Files NTFS/share-mapping how-to; discovery gap analysis

Authored `Get-DstIntuneProfiles.ps1` (bulk Graph export of all 11 Intune policy categories as JSON) and `azure-files-ntfs-share-mapping.md` (how-to covering full SMB access stack with Mermaid diagrams); identified share name discrepancy and orphaned RBAC assignments from Azure inventory data.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `Get-DstIntuneProfiles.ps1` authored | `src/endpoint-mgmt/Get-DstIntuneProfiles.ps1` | Exports device configs, settings catalog, compliance, security baselines, ADMX, PS scripts, remediation scripts, Autopilot, enrollment, feature/quality update profiles; browser auth; JSON per profile + `_index.csv` |
| Bug fixed in `Get-DstIntuneProfiles.ps1` | Same file | `Invoke-MgGraphRequest` returns Hashtable -- switched to bracket notation `['key']`; `ConvertFrom-Json` objects use `PSObject.Properties['key']?.Value` to avoid `Set-StrictMode` throws |
| `azure-files-ntfs-share-mapping.md` authored | `src/how-to/azure-files-ntfs-share-mapping.md` | Covers VPN network path, AADKERB Kerberos auth flow, two-layer RBAC + NTFS ACL model, drive mapping steps, ERP share differences; three Mermaid diagrams |
| Discovery gap analysis: share names | How-to corrected in-place | CSV shows `[storage-account-2]` has `acct` (100 GiB) + `share` (1.5 TiB), NOT `data` + `share` as documented in as-built; RBAC on `/fileshares/data` is orphaned |
| Discovery gap analysis: additional RBAC groups | How-to updated in-place | Three account-level groups not in as-built: `Prod-Files-Pronto-Access`, `Prod-Files-Account-Access`, `Prod-Files-[Client]-Access` (all Elevated Contributor, account scope) |
| NTFS icacls export command provided | Pending operator execution | `Get-ChildItem -Depth 2 | icacls` piped to dated output file; operator to run when share is mounted |
| Partial Intune export run | `src/endpoint-mgmt/output/intune-profiles-20260413-170628/` (partial -- bug mid-run) | 5 device configs captured before StrictMode bug aborted Settings Catalog phase; re-run required after bug fix |
| Gap list: what else to collect from Azure | Documented in conversation | Firewall policy rules (port 445), Entra group membership, Intune profile config -- 3 new scripts needed; NTFS folder structure requires manual SMB mount |

> *Commit: `790e3a4`*

---

### 2026-04-10 -- Azure subscription inventory; Universal Print as-built; Azure infrastructure as-built updated

Ran automated discovery across all [Client] Azure subscriptions using new/extended scripts; produced Universal Print as-built from discovery output; updated consolidated Azure infrastructure as-built with post go-live actuals.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `Get-DstAzureBlobInventory.ps1` authored | `src/azure/Get-DstAzureBlobInventory.ps1` | Enumerates blob containers across all subscriptions; new script |
| `Get-DstAzureStorage.ps1` extended | `src/azure/Get-DstAzureStorage.ps1` | Updated to capture AADKERB identity domain field and additional storage properties |
| `Get-DstUniversalPrint.ps1` authored | `src/azure/Get-DstUniversalPrint.ps1` | Collects Universal Print connectors, printers, shares, and per-share access members |
| Discovery scripts run | `src/azure/Output/20260410-*/` | Full inventory across 8 subscriptions: networking, compute, storage, backup, monitoring, RBAC, security, blob, Universal Print |
| `azr-asbuilt-universalprint-v01.md` created | `_project-delivery/azr-asbuilt-universalprint-v01.md` | DRAFT; Universal Print connector, printer, share inventory; access group assignments |
| `azr-asbuilt-infrastructure-v01.md` updated | `_project-delivery/azr-asbuilt-infrastructure-v01.md` | Post go-live actuals added; AADKERB domain field gap noted; open issues register updated |
| Success story blog draft created | `docs/blog/2026-03-31-[client]-scaffolds-m365-azure.md` | Draft -- not a delivery document |

> *Commit: `3241d5b`*

---

### 2026-04-09 -- M365 + EPM post go-live as-built close-out; src cleanup

Applied post go-live actuals (M1-M7 user answers) to all 9 remaining M365 high-effort delivery docs and 7 EPM docs; deleted src/input/ and src/output/ after confirming device hash CSVs moved to endpoint-mgmt/input/Done/.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `m365-runbook-cutover-v01.md` updated | `_project-delivery/m365-runbook-cutover-v01.md` | WIP → DONE; Go-live status row added; R1-R6 risk register updated (R4 = D08 deviation); M6 shared mailbox issues noted; Change History v03 |
| `m365-runbook-bittitan-mailbox-user-v01.md` updated | `_project-delivery/m365-runbook-bittitan-mailbox-user-v01.md` | Status → Completed; pre-stage 2026-03-24; delta passes 2026-03-31; Change History v02 |
| `m365-runbook-bittitan-mailbox-shared-v02.md` updated | `_project-delivery/m365-runbook-bittitan-mailbox-shared-v02.md` | All 23 complete; Steel Ops + [State-1] migrated post-cutover (M1); M6 issues noted (faulty churn, mismatches, wrong names, aliases, resend); Change History v03 |
| `m365-runbook-bittitan-onedrive-prestage-v02.md` updated | `_project-delivery/m365-runbook-bittitan-onedrive-prestage-v02.md` | Status → Completed; D08 hard gate deviation noted; Change History v03 |
| `m365-runbook-bittitan-sharepoint-prestage-v02.md` updated | `_project-delivery/m365-runbook-bittitan-sharepoint-prestage-v02.md` | Status → Completed; all 10 Team + 2 Comm sites; 2 sites required manual content migration (D-026); Change History appended |
| `m365-testcases-migration-v01.md` updated | `_project-delivery/m365-testcases-migration-v01.md` | WIP → DONE; TC-M365-18/19 (Steel Ops) Pass; TC-M365-24/34 Fail (D08, no pilot sign-off); TC-M365-31/32/33 Warn (no pilot); TC-M365-35-46 Pass/Pending; summary: 41P/3W/2F/1P; defects D08-M365 + M6-M365 added; Change History v02 |
| `m365-validation-migration-v01.md` updated | `_project-delivery/m365-validation-migration-v01.md` | WIP → DONE; all TC results recorded; summary: 41P/3W/2F/1P; open items reduced to 3; Change History v02 |
| `m365-acceptance-migration-v01.md` updated | `_project-delivery/m365-acceptance-migration-v01.md` | WIP → DONE; all REQ criteria updated to Done/Done with deviation; Outstanding Actions table → Post Go-Live Status (14 items); Change History v02 |
| `m365-sop-tenant-management-v01.md` updated | `_project-delivery/m365-sop-tenant-management-v01.md` | Post-cutover one-off checklist completed; DMARC monitoring dates added; Change History v02 |
| `epm-runbook-autopilot-v01.md` updated | `_project-delivery/epm-runbook-autopilot-v01.md` | Post go-live as-built; D08 deviation noted; Change History v02 |
| `epm-config-intune-v01.md` updated | `_project-delivery/epm-config-intune-v01.md` | Post go-live as-built; Change History v02 |
| `epm-config-profile-vpn-v01.md` updated | `_project-delivery/epm-config-profile-vpn-v01.md` | Post go-live as-built; Change History v02 |
| `epm-config-profile-onedrive-v01.md` updated | `_project-delivery/epm-config-profile-onedrive-v01.md` | Post go-live as-built; Change History v02 |
| `epm-sop-device-management-v01.md` updated | `_project-delivery/epm-sop-device-management-v01.md` | Post go-live as-built; Change History v02 |
| `epm-acceptance-device-migration-v01.md` updated | `_project-delivery/epm-acceptance-device-migration-v01.md` | WIP → DONE; all REQ criteria updated; Change History v02 |
| `epm-validation-device-migration-v01.md` updated | `_project-delivery/epm-validation-device-migration-v01.md` | WIP → DONE; all TC results recorded; Change History v02 |
| Device hash CSVs moved to Done/ | `src/endpoint-mgmt/input/Done/` | LAPTOP-RI4BDL4G.csv, UNITED-DUN07.csv, UNITED-DUN1812.csv, UNITED-DUN1902.csv, UNITED-QUE-CAD1.csv — unique; not present elsewhere in repo |
| `src/input/` deleted | — | Was empty |
| `src/output/` deleted | — | Azure content duplicated in src/azure/Output/; [Source Tenant] hash CSVs duplicated in endpoint-mgmt/input/ |

> *Commit: `aa5f3bc`*

---

### 2026-04-09 -- Session log split: delivery vs management; rename to _session.md

Created `_project-delivery/_session.md` (new) by extracting delivery rows from the combined `_project-management/session_log.md`; renamed both session logs to `_session.md`; updated all cross-file references.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `_project-delivery/_session.md` created | `_project-delivery/_session.md` | New delivery session log; retroactively populated from `_project-management/session_log.md` (delivery rows extracted) |
| `_project-management/_session.md` created | `_project-management/_session.md` | Renamed from `session_log.md`; delivery rows stripped; management-only content retained |
| `_project-management/session_log.md` deleted | — | Replaced by `_project-management/_session.md` |
| `.claude/commands/prj-upd-delivery.md` updated | `.claude/commands/prj-upd-delivery.md` | Step 5 added to write delivery session log entries; references updated to `_session.md` |
| `.claude/commands/prj-upd-management.md` updated | `.claude/commands/prj-upd-management.md` | Step 4A scoped to management-only; explicit exclusion of delivery activity; references updated |
| References updated across 8 files | `_project-management/README.md`, `index.md`, `artefact_index.md`, `decision_log.md`, `project_log.md`; `_project-delivery/README.md`, `_delivery-log.md`, `epm-validation-device-migration-v01.md` | All `session_log.md` pointers updated to `_session.md` |
| `prj-ref-observations-v01.md` added (catch-up from 2026-04-08 commit `3813ace`) | `_project-delivery/prj-ref-observations-v01.md` | Post-engagement observations doc; missed in prior delivery status update |

> *Commit: `98491e6`*

---

### 2026-04-02 -- [Source Tenant] source-tenant cleanup: user disable, GAL hide, SMTP forward

59 migrated users disabled in [Source Tenant]. GAL hide and SMTP forwarding applied via on-premises AD
PowerShell (Exchange Online write blocked -- AD Connect hybrid). All major migration workstreams
completed this session.

| Action                                                    | Output / Result                                                             | Notes                                                                                                                                                                                              |
| --------------------------------------------------------- | --------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 59 [Source Tenant] accounts disabled                      | Accounts disabled in [Source Tenant] Entra/AD                               | Manual action                                                                                                                                                                                      |
| GAL hide applied (59 users)                               | `msExchHideFromAddressLists = $true`                                        | Replicated to EXO via AD Connect                                                                                                                                                                   |
| SMTP forward set (59 users)                               | `msExchGenericForwardingAddress = SMTP:alias@[client-domain]`; forward-only | Replicated to EXO via AD Connect                                                                                                                                                                   |
| `Set-SrcGalHideAndForward.ps1` authored                   | `src/m365/`                                                                 | Initial version used EXO `Set-Mailbox`; rewritten to `Set-ADUser` after AD Connect hybrid write-scope error                                                                                        |
| Input file `users-hide-gal.txt` created                   | `src/m365/input/`                                                           | 59 [Source Tenant] UPNs; run from domain-joined machine                                                                                                                                            |
| User mailbox migration complete                           | All user mailboxes migrated (BitTitan MigrationWiz)                         | Delta passes complete for all in-scope users                                                                                                                                                       |
| OneDrive migration complete                               | All user OneDrive data migrated (BitTitan MigrationWiz)                     | Delta passes complete for all in-scope users                                                                                                                                                       |
| Shared mailbox migration complete                         | All 23 shared mailboxes migrated and validated                              | Permissions confirmed                                                                                                                                                                              |
| Autopilot full rollout complete (WBS 3.3)                 | All remaining devices reset and enrolled                                    | Per-user OneDrive gate passed; per-device validation complete                                                                                                                                      |
| OneDrive provisioning complete -- 8 additional users      | user, user, user, user, user, user, user, user          | `Request-DstOneDriveProvisioning_v02.ps1` run; BitTitan mailbox + OneDrive tasks created                                                                                                           |
| Distribution groups complete (I09)                        | 16 groups recreated in [Client] via `Import-DstDistributionGroups.ps1`      | Members mapped from [Source Tenant]->[Client] domain; [Source Tenant]-only members logged as skipped                                                                                               |
| Go-live support log: lessons learned expanded to 12 items | `_project-delivery/_summary-golive-support-v01.md`                          | Items 6-12 added: hardware not escalated, fragmented stakeholder comms, client expectations not calibrated, issues not tracked, SOW scope creep, PM mismanagement, Azure over-engineered for scale |
| Go-live support log renamed to cross-workstream scope     | `m365-summary-golive-support-v01.md` → `_summary-golive-support-v01.md`     | Covers all workstreams (M365, EPM, PM observations); `_` prefix matches `_delivery-status.md` convention                                                                                           |

> *Commits: `a204f2f` (lessons learned, rename), `91957cc` (DLs, project close-out)*

---

### 2026-04-01 — Day 1 post go-live support (2): additional users; Nitro Intune pkg; PM observations

Late-arriving users user and user provisioned. Nitro Win32 Intune package scripts created.
Scripts reorganised from `src/m365/` to `src/endpoint-mgmt/`.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| user provisioned to [Client] | Account created (disabled, ForceChangePassword) | Pipeline: Get-SrcUserEntraAtributes -> New-DstUserImportCsv -> Update-DstUserTempPasswords -> Import-DstUsers -> Add-DstUsersToGroup |
| user provisioned to [Client] | Account created (disabled, ForceChangePassword) | Input: `src/endpoint-mgmt/input/users0401.txt` |
| `_summary-golive-support-v01.md` updated | user + user sections added; PM observations section added | PM issues: incorrect churn estimates, no comms plan, no client expectations, ad-hoc delivery, no collaboration channel |
| Nitro Intune Win32 package scripts created | `src/endpoint-mgmt/intune/nitro/` | `install.ps1`, `uninstall.ps1`, `detect.ps1` -- generic MSI/EXE placeholders; to be populated after first run |
| Password reset + connectivity scripts moved | `src/m365/` -> `src/endpoint-mgmt/` | 5 scripts renamed (100% similarity); no functional changes |
| `Get-SrcUserEntraAtributes.ps1` updated | Input file path updated to `users0401.txt` | For user/user provisioning run |

**Follow-up required for user and user:**
- Re-run `Request-DstOneDriveProvisioning_v02.ps1` (~1 hour after licence assignment)
- Create BitTitan mailbox + OneDrive migration tasks for both users

> *Commit: `15c988b`*

---

### 2026-04-01 — Day 1 post go-live support: password reset investigation; CA policy finding

Go-live was 2026-03-31. Day 1 support: password reset required for shared mailbox
`erp@[client-domain]`. Investigation revealed a tenant CA policy blocking custom
password assignment. Workaround established via Graph Authentication Methods API.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `Set-DstUserPassword.ps1` authored | `src/m365/` | Initial attempt via Graph PS SDK `Update-MgUser`; 403 on `passwordProfile` PATCH; superseded |
| `Set-DstUserPassword-Msol.ps1` authored | `src/m365/` | MSOnline module fallback; module unavailable; proxy blocks legacy auth endpoint; not functional in this environment |
| `Set-DstUserPassword-Rest.ps1` authored | `src/m365/` | Pure REST (no module dependency); device code auth; calls Auth Methods API `resetPassword`; returns system-generated temp password; **working script** |
| `Test-DstGraphConnectivity.ps1` authored | `src/m365/` | Read-only diagnostic: GET /me, /organization, /users?top=5; confirms Graph auth, tenant identity, user read access |
| CA policy finding confirmed | `_summary-golive-support-v01.md` | `PATCH /users/{id}/passwordProfile` returns 403 for all callers (including GA + correct scopes); Auth Methods API (`UserAuthenticationMethod.ReadWrite.All`) is the working path |
| Graph connectivity confirmed | `Test-DstGraphConnectivity.ps1` executed | Tenant: [Client] / `[client-domain]`; all 3 read checks passed |
| `_summary-golive-support-v01.md` created | `_project-delivery/` | Go-live support log: investigation table, root cause, operator workflow, known limitations |

**Key finding — password resets in this tenant:**
Operator workflow: run `Set-DstUserPassword-Rest.ps1` -> share system-generated temp password
with user -> user changes password on first logon at portal.office.com. Custom passwords cannot
be set via any scripted path (CA policy enforced). See D-031.

> *Commit: `065ffe7`*

---

### 2026-03-31 — Domain cutover complete; UPNs updated; proceeding to Autopilot

Domain released from [Source Tenant], added to [Client], and all user UPNs updated to `@[client-domain]`.
Two new scripts authored.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `Set-SrcUPNsForDomainRelease.ps1` authored | `src/m365/` | AD script; changes [Source Tenant] user UPNs + proxyAddresses from `@[client-domain]` to `@[source-tenant-domain]`; dry run default; `-Commit` to apply; shared mailboxes logged as NotFound for EXO manual handling |
| `Set-DstUserUPNs.ps1` authored | `src/m365/` | Graph script; updates [Client] UPNs from `.onmicrosoft.com` to `@[client-domain]`; dry run / single user / full run modes |
| Bug fix: `ConsistencyLevel: eventual` header missing | `Set-DstUserUPNs.ps1` line 167 | Graph `endsWith` filter requires advanced query header + `$count=true` |
| Bug fix: `@odata.nextLink` property check under StrictMode | `Set-DstUserUPNs.ps1` | `PSObject.Properties['@odata.nextLink']` guard added |
| `Set-DstUserUPNs.ps1 -Commit` executed | All user UPNs updated to `@[client-domain]` | Confirmed via Entra admin centre |
| `m365-runbook-cutover-v01.md` updated to v02 | Step 1B added ([Source Tenant] domain release sequence) | Covers AD script, AD Connect sync, EXO shared mailboxes, domain remove/add, [Client] UPN update |
| `[client-domain]` released from [Source Tenant] tenant | D01 unblocked | Client confirmed |
| `[client-domain]` added and verified in [Client] | — | WBS 2.7 complete |
| All [Client] user UPNs updated to `@[client-domain]` | — | Confirmed via Entra admin centre |

> *Commit: `e19c019`*

---

### 2026-03-31 — Go-live day: final user provisioned; script bugs fixed; cutover underway

Go-live day (31 March 2026). Final additional user user provisioned to [Client]. Two bugs
fixed in `Get-SrcUserEntraAtributes.ps1`. Cutover runbook in active use.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `Get-SrcUserEntraAtributes.ps1` — `.Count` crash on single-user input | Fixed: pipeline wrapped in `@()` to force array under `Set-StrictMode -Version Latest` | Scalar string has no `.Count` property in strict mode |
| `Get-SrcUserEntraAtributes.ps1` — DeviceCodeCredential bug on `Get-MgUser` | Fixed: switched to browser-based auth; `TenantId` defaulted to `[source-tenant-domain]` | D-030: affects `Get-MgUser` in a loop -- exception to D-027 |
| user exported from [Source Tenant] Entra via `Get-SrcUserEntraAtributes.ps1` | `output/20260331-125846/entra-user-attributes.csv` | 6th additional user beyond original 66 scope |
| `temp/user-import-0331.md` created | Single-user import runsheet for user | Documents full ordered steps: CSV transform -> Import-DstUsers -> Add-DstUsersToGroup |
| User provisioning: user imported to [Client] Entra | Account created (disabled, ForceChangePassword) | Via `Import-DstUsers.ps1`; added to `Grp-M365-BusinessPremium` via `Add-DstUsersToGroup.ps1` |
| SharePoint milestone confirmed | All 11 Team sites now M365 Group + Teams in [Client] | Site structure complete; BitTitan content passes (pre-stage + full) still pending |

> *Commit: `c977917`*

---

### 2026-03-30 — SharePoint site recreation executed; permissions ready to apply

All remaining [Client] SharePoint Team sites recreated as M365 Group + Teams. Permissions
script refactored to use a stable input file.

| Action                                                                                                                                     | Output                                                                                                                                                                                  | Notes                                                                                                                                                                                                |
| ------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Analysed in-scope sites from `SharepointSitesToMigrate.csv`                                                                                | 11 Team sites identified; 2 Communication sites excluded                                                                                                                                | Sites 9-11 (Productly Development, Ground Up Scaffolding, SOP Nextgen) confirmed no data                                                                                                             |
| [SP-Site-1], [SP-Group-2b], [SP-Group-1] confirmed complete                                                                 | Marked `Status=Done` in CSV                                                                                                                                                             | [SP-Group-1] done 2026-03-28; [SP-Group-2b] recreated manually                                                                                                                        |
| `Status` column added to `SharepointSitesToMigrate.csv`                                                                                    | —                                                                                                                                                                                       | `New-DstTeamSites.ps1` updated to filter `Status -ne 'Done'`                                                                                                                                         |
| `Set-DstSharePointPermissions.ps1` refactored                                                                                              | —                                                                                                                                                                                       | Input changed to `dst-sp-permissions-applied.csv` (per-member rows, DestMember already mapped); default path resolves via `$PSScriptRoot`; `Convert-ToDstUpn` and `Get-LoginNames` helpers removed |
| `dst-sp-permissions-applied.csv` copied to `src/m365/input/`; `[SP-Group-2]` URL updated to `[SP-Group-2b]` | —                                                                                                                                                                                       | One-time fixup for slug mismatch                                                                                                                                                                     |
| `New-DstTeamSites.ps1` executed (8 sites)                                                                                                  | 8 M365 Group + Teams sites created                                                                                                                                                      | Run via `powershell.exe` -- SPO module has OAuth issues in PS7/pwsh                                                                                                                                  |
| Sites created                                                                                                                              | [SP-Site-Dst-1], [SP-Site-Dst-2], [SP-Site-Dst-3], [SP-Site-Dst-4], [SP-Site-Src-2], [SP-Site-Dst-7], [SP-Site-Dst-5], [SP-Site-Dst-6] | Data deletion intentional -- no prestage data preserved                                                                                                                                              |

**Next operator actions:**
- Apply permissions: `powershell.exe -ExecutionPolicy Bypass -File .\Set-DstSharePointPermissions.ps1 -OwnerUpn "admin2@[destination-tenant].onmicrosoft.com"`
- [SP-Site-Src-2]: add owner manually in SPO Admin Center (no [Client] users in permissions CSV)

> *Commit: `9f40d53`*

---

### 2026-03-30 — SharePoint recreation pre-flight: CSV corrected, approach decision pending

Pre-execution review of `New-DstTeamSites.ps1` and input data before site recreation pass.

| Action | Output | Notes |
|--------|--------|-------|
| Analysed `New-DstTeamSites.ps1`, `temp/sharepoint-redo.txt`, `temp/sharepoint-situation.txt` | — | Confirmed script reads `src/m365/input/SharepointSitesToMigrate.csv`; no auto-skip logic for already-recreated sites |
| Fixed `src/m365/input/SharepointSitesToMigrate.csv` | — | Removed [SP-Group-1] row (already recreated 2026-03-28); added 3 missing Team sites: [SP-Site-Dst-7], [SP-Site-Dst-5], [SP-Site-Dst-6] |
| Option A vs Option B evaluated | — | **Option A (chosen):** delete STS#3 + recreate at same slugs (loses prestage data, re-download from [Source Tenant]); **Option B:** "2" suffix slugs + browser Copy To (preserves prestage data, faster for large sites) |

> *No commit -- CSV fix only; uncommitted at session close*

---

### 2026-03-30 — 5 unplanned new users provisioned; script authentication hardened

5 users (user, user, user, user, user) provisioned before cutover. Significant
script fixes applied. Authentication approach standardised across all Graph scripts.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `Get-SrcUserEntraAtributes.ps1` -- fixed and executed | `src/endpoint-mgmt/output/20260330-*/entra-user-attributes.csv` | Fixed: missing `-TenantId` (was connecting to [Client]); `Select-Object -Skip 1` eating first UPN (added `# UPN` header to `users0330.txt`); added `-UseDeviceAuthentication` |
| `New-DstUserImportCsv.ps1` -- fixed and executed | `src/endpoint-mgmt/output/20260330-*/dst-users-import.csv` | Fixed: UPN regex only handled `@[client-domain]`; user uses `@[SOURCE-TENANT-DOMAIN]` -- replaced regex with local-part split; added per-user random password generator (`New-RandomPassword`, 14 chars, guaranteed complexity) |
| `Import-DstUsers.ps1` -- fixed and executed | 5 accounts created in [Client] Entra | Fixed: replaced `New-MgUser`/`Get-MgUser` with `Invoke-MgGraphRequest` (DeviceCodeCredential SDK token renewal bug); removed `-UseDeviceAuthentication`; fixed `businessPhones` serialization; fixed strict mode; removed `Microsoft.Graph.Users` dependency |
| M365 licences assigned | — | Applied via `Grp-M365-BusinessPremium` group-based licensing |
| Accounts enabled | — | Via Entra portal / `Set-DstUsersAccountEnabled.ps1` |
| `Request-DstOneDriveProvisioning_v02.ps1` -- fixed and executed | All 5 returned `NotFound` | Fixed: replaced `Get-MgUserDrive` with `Invoke-MgGraphRequest GET /users/{upn}/drive`. `NotFound` expected -- licence group propagation takes 1-4 hrs; re-run required |
| Device code authentication applied to all 11 read-only Graph scripts | — | D-027: read scripts use device code; write scripts use browser auth (SDK limitation) |
| `CLAUDE.md` authentication section rewritten | — | Device code = default; browser auth = documented exception for write scripts; `-TenantId` always required |

**I20 status:** Accounts created ✅ -- licences assigned ✅ -- OneDrive provisioning pending (re-run `Request-DstOneDriveProvisioning_v02.ps1` in ~1 hr)

> *No commit -- work done in conversation; uncommitted at session close*

---

### 2026-03-28 — SharePoint Teams recreation: [SP-Group-1] test complete; 10 sites pending

Multiple groupify approaches attempted and abandoned. Correct solution: delete STS#3 + recreate
via `New-Team`. [SP-Group-1] test run successful.

| Action | Output | Notes |
|--------|--------|-------|
| PnP groupify attempted (`Invoke-PnPSiteGroupify`) | Failed | Threading error + "Unable to connect" -- PnP Management Shell app not consented in [Client] |
| Graph groupify attempted (`POST /beta/sites/{id}/groupify`) | Failed | `Invoke-MgGraphRequest` token caching bug (submodule version mismatch) -- `DeviceCodeCredential authentication failed: Object reference not set` |
| SharePoint Admin Center "Connect to M365 Group" | Option not present | Sites show as "Team site (no Microsoft 365 group)" |
| `New-DstTeamSites.ps1` authored | `src/m365/New-DstTeamSites.ps1` | PS5.1; MicrosoftTeams + SPO modules; steps: delete SPO site -> purge recycle bin -> `New-Team` -> poll SPO -> grant SC Admin -> export CSV |
| `Convert-DstSiteToTeams.ps1` authored | `src/m365/Convert-DstSiteToTeams.ps1` | Record of failed groupify attempts (PnP + Graph); not used in production |
| [SP-Group-1] test run | `src/m365/output/20260328-*/dst-team-sites-created.csv` | Group ID `[GUID]`; provisioned in 15s; all 4 verification checks passed (SPO Admin Center, Teams app, Entra, SharePoint site) |
| Permissions re-applied to [SP-Group-1] | — | `Set-DstSharePointPermissions.ps1` re-run with `src/m365/output/20260327-225147/dst-site-permissions.csv` |
| [SP-Group-1] prestage re-submitted in BitTitan | — | Running at session close |

> *Commit: `8d84630`*

---

### 2026-03-27 — SharePoint site permissions applied to [Client] destination

Two scripts authored and executed. Site-level permissions migrated for all 13 in-scope sites.

| Action | Output | Notes |
|--------|--------|-------|
| `Get-SrcStarSitePermissions.ps1` authored | — | Phase 1 re-export: Graph-based; M365 Group GUIDs resolved to individual UPNs; filtered to 13 sites in `SharepointSitesToMigrate.csv` |
| Phase 1 run ([Source Tenant] source tenant) | `src/m365/output/20260327-225147/dst-site-permissions.csv` | 13 sites exported; DstMembers = pipe-delimited `DisplayName (UPN)` |
| `Set-DstSharePointPermissions.ps1` authored | — | Phase 2 apply: maps `@[client-domain]` -> `@[destination-tenant].onmicrosoft.com`; handles SC Admins, default SP groups, custom groups; `-ListOnly` dry-run switch |
| Phase 2 dry run | `src/m365/output/20260327-230911/dst-sp-permissions-applied.csv` | All DestMember UPNs confirmed correct |
| Phase 2 applied ([Client] destination) | — | Site-level permissions active on all 13 [Client] destination sites |

> *No commit hash -- scripts committed in prior session; outputs not committed (gitignored)*

---

### 2026-03-26 — Governance cleanup; medium-project template created

Governance-only session. Template extracted from this project. File renames applied.

| Action | Commit | Notes |
|--------|--------|-------|
| `1_template-medium-project` created | — | 34-file reusable scaffold at `C:\GitFolder\projects\`; extracted from this project; covers `_project-management/` (10 files), `_project-delivery/` (19 files incl. 8 doc templates), `.claude/commands/` (2 commands), root files |
| `template-*.md` deleted from `_project-delivery/` | `7a78367` | 8 boilerplate templates removed; canonical copies now in `1_template-medium-project` |
| Governance files prefixed `_` | `7a78367` | `acceptance-register`, `delivery-log`, `delivery-status` renamed with `_` prefix (sorts above WBS delivery docs in file browsers) |
| All references updated | `7a78367` | 11 files updated across CLAUDE.md, commands, README, artefact_index |

> *Commit: `7a78367`*

---

### 2026-03-26 — Azure delivery set complete; M365 cutover runbook; vault clearance; governance tooling

Delivery-heavy session. Full Azure delivery document set (4 docs), M365 cutover runbook, archive
consolidation, vault clearance.

**Delivery documents produced:**

| Artefact | Commit | Notes |
|---|---|---|
| `m365-runbook-cutover-v01.md` | `8cbd7e0` | Pre-cutover gates, DNS TTL reduction, MX switch sequence, delta passes, post-migration cleanup, sign-off |
| `azr-asbuilt-infrastructure-v01.md` | `e551ab7` | Consolidated as-built: 9 sections, design deviation table (D01-D10), open issues register (I01-I07) |
| `azr-acceptance-migration-v01.md` | `f6221ae` | 14 SOW REQs (REQ-019 to REQ-042); 11 outstanding actions; sign-off block |
| `azr-validation-migration-v01.md` | `fa836ab` | 66 component-based validation items; 35 Pass / 29 Pending / 2 Blockers (I01, I02 IRPending) |
| `azr-sop-infrastructure-v01.md` | `e0fd507` | VM management, backup monitoring, AADKERB (I03), ForeignGroup/Gmail cleanup (I04/I05), KQL queries, firewall/VPN |
| Archive consolidation | `57ad0d9` | 12 files moved from `wako-vault/_archive/` -> `_project-delivery/_archive/` |
| Vault clearance | `a7f42b2` | 3 prj docs archived; `naming-convention.md`, `template-generic-design.md`, 29 images deleted; vault now empty |

> *Commit: `35b27bc`*

---

### 2026-03-26 — Intune group assignments documented; Delivery Optimization settings defined

Preparation session. All work was documentation; no changes applied in the Intune portal yet.

| Artefact | Action | Notes |
|---|---|---|
| `temp/profiles.txt` | Created | Plain-text checklist -- 19 profiles with Intune admin center nav paths and target group per profile |
| `epm-asbuilt-intune-v01.md` | Updated | Group assignments corrected across all profile sections; `CFG-[Client]-WinUpdate` Delivery Optimization settings fully defined |
| `epm-asbuilt-profile-vpn-v01.md` | Updated | Assignment updated to `All Users` |

> *Commit: `ca65d87`*

---

### 2026-03-25 — Intune security policies completed: BitLocker fix, Defender AV/EDR, WHfB, device restrictions

7 Intune policies defined and applied. `epm-asbuilt-intune-v01.md` updated throughout.

| Policy | Action | Status |
|---|---|---|
| `SEC-[Client]-BitLocker` | Silent encryption settings added; moved to Done | Applied |
| `AP-[Client]-UserDriven` | Assignment confirmed changed to `GRP-[Client]-AutopilotDevices` | Confirmed |
| `DEF-[Client]-EDR` | Full settings defined (MDE-Intune connector prerequisite + policy); 2/4 devices onboarded as of session end | Applied |
| `DEF-[Client]-AV` | Minimal AV profile from `temp/av-settings.txt`; PUA and Network Protection in audit mode | Applied |
| `CFG-[Client]-DeviceRestrict` | Confirmed applied by client | Applied |
| `CFG-[Client]-WinUpdate` | Confirmed applied by client | Applied |
| `SEC-[Client]-WHfB` | New profile defined and applied from `temp/whfb.txt`; Account protection profile type (standalone removed July 2024) | Applied |
| `DEF-[Client]-ASR` | All 19 rules in Audit mode from `temp/asr-rules.txt`; operator notes for two high-false-positive rules before switching to Block | Applied |

**Operator note (ASR):** Review ASR audit report in Defender portal after 3-5 days before switching any rule to Block mode.

> *Commit: `d3d6caa`*

---

### 2026-03-25 — Late-breaking changes: MX cutover confirmed 31 March; domain release actioned

Late-breaking client information received. Two vault/delivery documents updated.

| Document                               | Change                                                                                                                                   |
| -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `wako-vault/m365/m365-tracker-v01.md`  | TTL "300 s" -> "3 hours (10,800 s)"; Phase 6 header updated to 31 Mar cutover; R1 risk changed to Mitigated                              |
| `wako-vault/prj-plan-migration-v01.md` | TTL corrected; rollout phase renamed to "Cutover Phase -- 31 March 2026"; late-change note and change champions added; risk rows updated |

*(Project management file updates -- next-actions, project_log, decision_log, project_charter -- in management log.)*

> *Commit: `6b41c8b`*

---

### 2026-03-25 — Shared mailbox pre-stage troubleshooting; MigrationWiz support options

Four shared mailboxes failing BitTitan pre-stage ("destination endpoint failed to respond").
Root cause: per-EWS-call timeout on large destination mailboxes.

| Artefact                                                          | Detail                                                                                                                                                                                      |
| ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `src/m365/Get-DstSharedMailbox-Troubleshooting.ps1`               | Diagnostic script -- connects to [Client] EXO; checks EWSEnabled, RecipientTypeDetails, size limits, folder count; outputs timestamped CSV                                                  |
| Script execution result                                           | All 4 mailboxes pass all checks -- EWSEnabled=True, SharedMailbox type, folder counts 695/915/22/22. Destination config is clean; root cause is per-EWS-call timeout                        |
| Root cause identified                                             | MigrationWiz 5-min per-call EWS timeout; Location1 South (915 dest folders) and Location1 North (695 folders) exceed it                                                                       |
| `ExtendedEwsTimeout=1` applied                                    | Edit -> Advanced Options -> Support Options; extends per-call timeout 5 -> 10 min; applied to Location1 North Branch and Location1 South Branch                                               |
| Result                                                            | Location1 North Branch + Location1 South Branch: pre-stage completed after fix                                                                                                                |
| Operations1, Operations1 [State-1]                            | Deferred -- not on critical path; BitTitan support case raised                                                                                                                              |
| `wako-vault/m365/m365-runbook-bittitan-mailbox-shared-v02.md`     | Updated to v0.3: Part 5.1 added (full troubleshooting history, `ExtendedEwsTimeout=1`, `InitializationTimeout=4`)                                                                           |
| `wako-vault/_archive/m365-runbook-bittitan-mailbox-shared-v01.md` | v01 archived                                                                                                                                                                                |
| `wako-vault/m365/m365-ref-crosstenant-migration-v01.md`           | New reference: Microsoft native cross-tenant migration (`New-MigrationBatch`) fallback; covers prerequisites, Azure app setup, destination MailUser prep, batch creation, decision criteria |

> *Commit: `6d21961`*

---

### 2026-03-24 — CLAUDE.md cleanup; dns_check.bat relocated; WBS progress update

Documentation housekeeping.

| Change | Detail |
|--------|--------|
| `CLAUDE.md` | Repository Structure block updated -- replaced obsolete prefixes with actual subdirectory layout; Document Authoring Workflow steps 3-5 updated |
| `dns_check.bat` -> `src/m365/dns_check.bat` | DNS verification script relocated from repo root to WBS workstream directory |

*(WBS task completions in management log.)*

> *Commits: `f287fb5`, `7ee2e74`*

---

### 2026-03-24 — Fix root README: replace stale vault prefixes with current subdirectory paths

| Change | Detail |
|--------|--------|
| `README.md` | Replaced obsolete `zz_*`, `ww_*`, `yy_*`, `xx_*` vault prefix references with current paths (`wako-vault/m365/`, `wako-vault/endpoint-mgmt/`, `wako-vault/azure/`); updated `src/` paths |

> *Commit: `7b22237`*

---

### 2026-03-24 — src/ restructure: WBS-aligned subdirectories; path updates across docs

User reorganised `src/` from flat layout into three WBS-aligned subdirectories.

| Change | Detail |
|--------|--------|
| `src/` -> `src/azure/`, `src/endpoint-mgmt/`, `src/m365/` | 44 scripts relocated; git recorded as renames (R100) -- no content changes |
| `CLAUDE.md` | Repository Structure updated -- flat listing replaced with subdirectory layout and per-folder pattern descriptions |
| 11 vault/project files | Script path references updated to new subdirectory paths |

*(Artefact index update in management log.)*

> *Commit: `b887fee`*

---

### 2026-03-24 — m365 folder rename; runbook status updates; split mailbox runbook

| Change                                                   | Detail                                                                                                                                           |
| -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `wako-vault/M365BitTitan/` -> `wako-vault/m365/`         | Folder renamed to align with WBS code convention; 3 files required text updates (artefact_index, naming-convention.md, .obsidian/workspace.json) |
| `m365-tracker-v01.md`                                    | Phase 1 items ticked; stale paths fixed; SharePoint scope note updated                                                                           |
| `prj-plan-migration-v01.md`                              | Item 11 marked Done (66 users imported); SharePoint add-on scope note added                                                                      |
| `m365-summary-s02-v01.md`                                | SharePoint added to migration scope; gaps 1/3/4/7 marked resolved                                                                                |
| `m365-runbook-bittitan-mailbox-user-v01.md` (NEW)        | User mailbox prestage runbook split from v07 -- Parts 1-12 + Annex A; Parts 8-10 marked complete 2026-03-24                                      |
| `m365-runbook-bittitan-mailbox-shared-v01.md` (NEW)      | Shared mailbox prestage runbook split from v07; 19/23 complete; 4 under investigation                                                            |
| `m365-runbook-bittitan-onedrive-prestage-v02.md`         | Bumped to v0.4; Parts 8-10 marked complete 2026-03-24                                                                                            |
| `m365-runbook-bittitan-sharepoint-prestage-v02.md`       | Bumped to v05; Blocked banner added; licensing note updated                                                                                      |
| `_archive/m365-runbook-bittitan-account-setup-v01.md`    | Archived -- superseded (ApplicationImpersonation deprecated Feb 2025)                                                                            |
| `_archive/m365-runbook-bittitan-mailbox-prestage-v07.md` | Archived -- superseded by split user/shared v01 runbooks                                                                                         |

> *Commits: `4c971af`, `4fe0cba`, `b0da714`, `6d0468a`*

---

### 24 March 2026 — wako-vault restructure: workstream folders + naming convention

Entire `wako-vault/` reorganised into WBS-aligned subfolders. Naming convention adopted for all ~50 vault documents.

| Change | Detail |
|--------|--------|
| Device migration files consolidated | All `ww_`, device-scoped `yy_` files -> `endpoint-mgmt/` |
| Naming convention adopted | All vault docs renamed to `{wbs}-{doctype}-{topic}-v{N}.md` (Option C -- version always explicit) |
| `epm-*` files | Moved to `wako-vault/endpoint-mgmt/` |
| `m365-*` files | Moved to `wako-vault/M365BitTitan/` |
| `az-*` files | Moved to `wako-vault/azure/` |
| `prj-*` files | Retained at `wako-vault/` root |
| `wako-vault/_archive/` created | Superseded BitTitan runbooks v01-v06, OneDrive v01, SharePoint v01, AI prompt files moved here |
| `wako-vault/naming-convention.md` | New governance doc: WBS codes, doc type codes, pattern, versioning guidance, folder structure |
| `CLAUDE.md` | File naming conventions section updated to reflect new pattern; old prefix table removed |
| Cross-reference fix | `epm-asbuilt-profile-onedrive-v01.md` internal path updated from old `intune-profile-OneDrive.md` reference |

> *Commit: `a8fed66`*

---

### 24 March 2026 — Runbook file hygiene: rename and archive source doc

| Change                                               | Detail                                                                                          |
| ---------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `docs/dst-newco-migration-runbook.docx`             | Moved to `_obsolete/` -- source Word document superseded by the evolved Markdown version        |
| `wako-vault/yy_[client]-scafolds-migration-runbook.md`   | Renamed to `yy_[client]-master-runbook.md` -- typo fixed, "master" signals all-workstream scope |
| `wako-vault/zz_[client]-m365-migration-tracker.md`   | Updated master runbook reference to new filename                                                |
| `wako-vault/ww_[client]-device-migration-tracker.md` | Updated master runbook reference to new filename                                                |
| `_project/project_charter.md`                        | Updated deliverables table runbook path                                                         |

> *Commits: `e08b04e`, `c6f37e7`, `06935da`*

---

### 24 March 2026 — User mailbox and OneDrive pre-stage passes validated

User confirmed both BitTitan MigrationWiz pre-stage passes completed for all 66 users.

| Document | Change |
|----------|--------|
| `wako-vault/zz_[client]-m365-migration-tracker.md` | 6 checkboxes ticked: Phase 2 (migration items created x2, mailbox sizes confirmed) + Phase 3 (mailbox pre-stage executed, OneDrive pre-stage executed, results reviewed) |

*(WBS task ticks and RAID updates in management log.)*

> *Commit: `c8f0376`*

---

### 24 March 2026 — Project governance structure established; session close

Project tracking artefacts migrated to structured `_project/` governance folder. Delivery output: root README.

| Artefact | Purpose |
|----------|---------|
| `README.md` (root) | Repo entry point -- project name, one-liner, workstream overview, project management table |

*(Governance documents -- project_charter.md, wbs.md, project_log.md, decision_log.md, requirements.md, _session.md, artefact_index.md, end-session command -- in management log.)*

> *Commits: `b62c28a`, `636ff5d`, `7735f0a`*

---

### 23 March 2026 — SharePoint: Communication Sites Added, Intranet Library Discovery, Runbook v04

Communication sites added to SharePoint scope. Scripts updated. Runbook v04 produced.

**Script updates:**

| Script | Change |
|--------|--------|
| `src/m365/New-DstSharePointSites.ps1` | Added `$spoTemplate` conditional: `SITEPAGEPUBLISHING#0` for Communication sites, `STS#3` for Team sites |
| `src/m365/Get-SrcSharePointLibraries.ps1` | Filter expanded from Team sites only to all in-scope sites (Team + Communication); re-run against all 13 |

**Intranet library discovery (output: `src/output/20260323-172657/`):**

| Library | URL path (MigrationWiz) | Note |
|---------|------------------------|------|
| Documents | `Shared Documents` | Standard library |
| Corporate Documents | `CD` | Non-standard short URL; destination pre-created as "Corporate Directory" (URL: `CD`) |
| IT | `IT` | Destination pre-created |

[Source Tenant] Australasia had only one library (`Shared Documents`).

**Execution (2026-03-23):**
- Destination `/sites/home` and `/sites/[SP-Site-Src-1]` initially created with wrong `STS#3` template, then deleted and recreated as `SITEPAGEPUBLISHING#0`
- `CD` library pre-created on destination Intranet site
- `IT` library pre-created on destination Intranet site
- `migrationwiz-document-lineitems.csv` expanded from 11 to 15 rows
- Runbook v04: scope header updated to 15 items; Annex A open items cleared; Annex B license cost revised to **$375 (15 x $25 USD)**

> *Commit: `fad4e34`*

---

### 23 March 2026 — SharePoint Migration: Scope Confirmed, Destination Sites Created, Library Paths Verified

SharePoint migration workstream unblocked. Two scripts authored and executed. All 11 destination
site collections created in [Client].

**Scripts authored and executed:**

| Script | What it does | Tenant impact |
|--------|-------------|--------------|
| `src/m365/New-DstSharePointSites.ps1` | Reads CSV, creates Team sites as STS#3, grants SC Admin; `-ListOnly` dry-run | MAKES CHANGES -- [Client] SPO; PS5.1 |
| `src/m365/Get-SrcSharePointLibraries.ps1` | Enumerates non-hidden document libraries; confirms display name vs URL path (critical for MigrationWiz) | READ-ONLY -- [Source Tenant] via Graph; PS7 |

**Key findings from `Get-SrcSharePointLibraries.ps1` run (2026-03-23):**

| Finding | Detail |
|---------|--------|
| All 11 sites use `Shared Documents` URL path | Display name is "Documents" in browser; MigrationWiz requires URL path |
| Teams Wiki Data libraries on 5 sites | Expert User Group, KPI Reporting, Steel Scaffolding, WHS, [Source Tenant] Training Portal -- **excluded** |
| Site Collection Documents on [Source Tenant] Training Portal | System library -- **excluded** |
| [Client] - Productly Development returned 403 | Source site inaccessible via Graph -- **on hold** |

**Execution (2026-03-23):**
- `New-DstSharePointSites.ps1` -- all 11 destination sites created (`src/output/20260323-162154/dst-sp-sites-created.csv`)
- `Get-SrcSharePointLibraries.ps1` -- 10/11 sites enumerated; 1 error (Productly Development 403) (`src/output/20260323-160225/sharepoint-libraries.csv`)

> *Commit: `784e441`*

---

### 20 March 2026 — Azure Infrastructure Discovery: Full Suite and As-Built Docs

Seven read-only Azure discovery scripts authored and executed against the [Client] tenant,
producing 32 CSV files. Six as-built documents authored.

**Scripts authored and executed (all READ-ONLY):**

| Script | What it captures | Output CSVs |
|--------|-----------------|------------|
| `src/azure/Get-DstAzureNetworking.ps1` | VNets, subnets, NSGs, VPN Gateway, Bastion, Firewall, route tables, private endpoints, private DNS zones, VNet peerings, public IPs | 13 files |
| `src/azure/Get-DstAzureCompute.ps1` | VMs (size, power state, OS, licence type), NICs, disks, extensions, managed disks, availability sets | 5 files |
| `src/azure/Get-DstAzureStorage.ps1` | Storage accounts, file shares (quota, tier), blob containers, identity auth, network access config | 3 files |
| `src/azure/Get-DstAzureBackup.ps1` | Recovery Services vaults (soft delete, immutability), backup policies, protected VMs, protected file shares, job history | 5 files |
| `src/azure/Get-DstAzureMonitoring.ps1` | Log Analytics workspaces, VM extensions per VM, DCRs, metric/query alert rules, action groups, Automation accounts | 7 files |
| `src/azure/Get-DstAzureSecurity.ps1` | Defender for Cloud plans, security contacts, secure scores, JIT policies, Key Vaults, secrets/keys/certs | 8 files |
| `src/azure/Get-DstAzureRBAC.ps1` | Role assignments (scope, principal, role), custom role definitions; scope parsed into level + RG | 2 files |

**Key findings from discovery:**

| Finding | Severity |
|---------|---------|
| **ERP-SQL backup IRPending** -- seed backup never completed; no SQL backup exists | Go-live blocker (I01) |
| **`[storage-account-1]/data` (6 TiB) backup IRPending** -- primary ERP file share never backed up | Go-live blocker (I02) |
| **`[storage-account-1]` AADKERB not configured** -- Intune Kerberos TGT profile will not work | Critical (I03) |
| Both storage accounts `NetworkDefaultAction=Allow` -- public access not restricted | High |
| All Defender for Cloud plans Free -- no EDR/VA on ERP-PROD or ERP-SQL | High |
| ForeignGroup (`23b92538-...`) has Owner on 6 of 8 subscriptions | High (I04) |
| Guest Gmail account has Owner on all management groups | High (I05) |
| ERP-PROD undersized: D4s_v5 (16 GB) vs designed E4s_v5 (32 GB) | Medium (I06) |
| ERP-SQL undersized: E4s_v5 (4 vCPU, 32 GB) vs designed E8s_v5 (8 vCPU, 64 GB) | Medium (I07) |

Management group hierarchy: `Tenant Root -> [client] -> Platform (Connectivity/Identity/Management/Security) + LandingZone (Production/Development)`

**As-built documents authored:**

| Document | Content |
|----------|---------|
| `wako-vault/azure/azure-infrastructure-discovery.md` | Living discovery checklist |
| `wako-vault/azure/azure-networking.md` | Hub-spoke topology, VNets, Firewall, VPN GW (OpenVPN/Entra auth), Bastion, NSGs, routes, DNS zones |
| `wako-vault/azure/azure-compute.md` | VM inventory with design deviation table, disk layout, NIC/IP, extensions |
| `wako-vault/azure/azure-storage.md` | Both storage accounts, file shares, AADKERB config, file RBAC tables, network access |
| `wako-vault/azure/azure-backup-dr.md` | Vault config (AlwaysON immutability -- permanent), all 5 policies, protection state, DR gap analysis |
| `wako-vault/azure/azure-monitoring.md` | Log Analytics workspace, AMA per VM, 2 DCRs, 5 alert rules, action group |
| `wako-vault/azure/azure-security.md` | All Defender plans (Free), RBAC summary (83 assignments, 0 custom roles), MG hierarchy, security concerns |

**Also authored this session:**

| Item | What it does |
|------|-------------|
| `src/endpoint-mgmt/Import-DstIntuneOneDriveProfile.ps1` | MAKES CHANGES -- [Client] Intune; POSTs cleaned OneDrive Settings Catalog JSON to Graph `configurationPolicies`; PS7 |
| `wako-vault/endpoint-mgmt/intune-profile-onedrive.md` | [Client] OneDrive Intune profile reference (adapted from [Source Tenant]); KFM tenant ID corrected; assignment steps |

> *Commit: `ec5f8dc`*

---

### 20 March 2026 — EWS Throttling Relief Applied; SharePoint Runbook Rewritten

EWS throttling relief requested via M365 Admin Center self-service diagnostic ([Client] tenant,
90-day window, auto-approved, effective within 15 minutes).

| Item | What it does |
|------|-------------|
| `wako-vault/M365BitTitan/bittitan-prestage-setup-v07.md` (Annex A added) | EWS throttling troubleshooting: symptoms, cause, self-service relief procedure, verification steps, renewal guidance |
| `wako-vault/M365BitTitan/bittitan-sharepoint-prestage-setup.md` | SharePoint migration runbook (revised, standalone) -- permissions, site prep, BitTitan setup, pre-stage, full pass, validation, cleanup |

**Operator note:** EWS throttling relief auto-expires at end of selected window. Repeat Admin
Center request if migration extends past 90 days. Destination speeds of ~750-1,150 MB/hour are
normal; relief removes an artificial governor, not a bug.

> *Commit: `91b5f77`*

---

### 20 March 2026 — Azure VPN Gateway Intune Profile (CFG-[Client]-VPN-AzureGateway)

Intune VPN deployment failure diagnosed and resolved. Correct Intune-ready VPN XML produced.

**Root causes of previous deployment failure (error `0x87d101f4`):**

| Issue | Detail |
|-------|--------|
| Wrong XML format | Raw `AzVpnProfile` XML uploaded; VPNv2 CSP requires outer `VPNProfile`/`PluginProfile`/`CustomConfiguration` wrapper |
| Profile name mismatch | `<name>` tag was `StarScafoldsVPN` (one 'f'); OMA-URI path used `[client]VPN` (two 'f's) |

| Item | What it does |
|------|-------------|
| `temp/[client]-Intune-VPN.xml` | Corrected VPNProfile XML for Intune upload -- outer wrapper with AzVpnProfile embedded in CustomConfiguration; name typo fixed |
| `wako-vault/endpoint-mgmt/intune-profile-vpn-azure-gateway.md` | Full profile reference: metadata, two-format explanation, OMA-URI settings, complete XML, deployment steps, cleanup, troubleshooting |

> *Commit: `91b5f77`*

---

### 19 March 2026 — Shared Mailbox Permission Re-Application Pipeline

Two-script pipeline authored to re-apply delegated access permissions (Full Access, Send As,
Send on Behalf) in [Client] Exchange Online.

| Item | What it does |
|------|-------------|
| `src/m365/New-DstSharedMailboxPermissionsCsv.ps1` | READ-ONLY (offline). Cross-references `shared-mailbox-permissions.csv` against [Client] lists; filters SIDs, GUIDs, external accounts, non-migrating users; outputs `dst-shared-mailbox-permissions.csv` + skip audit log |
| `src/m365/Set-DstSharedMailboxPermissions.ps1` | MAKES CHANGES -- [Client] EXO. Applies FullAccess, SendAs, SendOnBehalf from filtered CSV; idempotent; `-PilotMailbox` switch |
| `wako-vault/M365BitTitan/bittitan-prestage-setup-v06.md` | v05 + Section 11.8 (permission re-application pipeline, pilot steps, manual permissions) |

**Key notes:**
- `erp` alias auto-resolved to `erp@[destination-tenant].onmicrosoft.com`
- Two manual permissions: `location1s-wages1` and `location1s-wages2` SendOnBehalf to `user` cannot be auto-resolved (display name only in source). Ready-to-run `Set-Mailbox` commands documented in Section 11.8.5

> *Commit: `d0c6ed3`*

---

### 19 March 2026 — EWS Mailbox Size Limits Fix (ErrorMessageSizeExceeded)

Root cause: EWS per-mailbox `MaxSendSize`/`MaxReceiveSize` defaults (~35 MB) in new EXO tenants.
Fix applied destination-first, then source.

| Item | What it does |
|------|-------------|
| `src/m365/Get-SrcMailboxSizeLimits.ps1` | READ-ONLY -- checks MaxSendSize/MaxReceiveSize per in-scope [Source Tenant] mailbox. **Executed 2026-03-19** -- all 66 flagged NeedsUpdate |
| `src/m365/Set-DstMailboxSizeLimits.ps1` | MAKES CHANGES ([Client] EXO) -- raises to 150 MB on all 90 mailboxes + MailboxPlan (future mailboxes). **Executed 2026-03-19** -- 0 errors |
| `src/m365/Set-SrcMailboxSizeLimits.ps1` | MAKES CHANGES ([Source Tenant] EXO, scoped) -- raises to 150 MB on 66 in-scope [Source Tenant] mailboxes. **Executed 2026-03-19** -- 0 errors |
| `wako-vault/M365BitTitan/bittitan-prestage-setup-v07.md` | v06 + Part 13: ErrorMessageSizeExceeded fix -- cause, destination-first sequence, source check, BitTitan retry steps, EWS ceiling note |

> *Commit: `d0c6ed3`*

---

### 19 March 2026 — SharePoint Migration Add-On: Project Setup & Pre-Checks

SharePoint content migration confirmed as separately agreed add-on workstream. Runbook drafted.

- `wako-vault/M365BitTitan/bittitan-sharepoint-prestage-setup-v02.md` drafted and reconciled against official BitTitan guide (key corrections from v01: connector endpoint URL is regular tenant URL, not `-admin`; large files >15 GB via AO flags; version cap corrected to 25; auth mode documented as Delegated -- Tenant ID)
- BitTitan Document Project created for SharePoint migration
- Pre-checks completed on both tenants
- **Blocked:** specific sites to migrate not yet confirmed

> *Commit: `d0c6ed3`*

---

### 18 March 2026 — OneDrive Pre-Stage: Source Site Unlock, Account Enablement, and Procedure Update

Two blocking issues identified and resolved: [Client] accounts disabled; [Source Tenant] source
OneDrive sites locked.

| Item | What it does |
|------|-------------|
| `src/m365/Set-DstUsersAccountEnabled.ps1` | MAKES CHANGES -- [Client]. Reads import CSV, enables disabled accounts via Graph; idempotent; PS7. **Executed 2026-03-18** -- all remaining disabled accounts enabled |
| `src/m365/Get-SrcOneDriveSiteStatus.ps1` | READ-ONLY -- [Source Tenant]. Retrieves `LockState`, `StorageUsageMB`, `LastContentModifiedDate` per site. **Executed 2026-03-18** -- one ReadOnly + others NoAdditions |
| `src/m365/Set-SrcOneDriveUnlock.ps1` | MAKES CHANGES ([Source Tenant]) -- force `Set-SPOSite -LockState Unlock`; optionally pre-adds SC Admin. **Executed 2026-03-18** -- all 66 sites unlocked; `admin2-adm@[SOURCE-TENANT-DOMAIN]` pre-added as SC Admin |
| `wako-vault/M365BitTitan/bittitan-onedrive-prestage-v02.md` (v0.3) | v0.2 + Part 1.0 (enable accounts first), Part 3 (source site prep), Part 8.0 (pre-flight checklist), Annex B (lessons learned) |
| PS5.1 ASCII-only encoding rule added to `CLAUDE.md` | — | PowerShell 5.1 reads `.ps1` without UTF-8 BOM as CP1252; UTF-8 em-dash misreads as string terminator |

**Key findings:**
- Enable accounts **before** requesting OneDrive provisioning (critical order): `Request-SPOPersonalSite` against a disabled account queues but produces no usable site.
- Source site lock root cause: SPO auto-locks OneDrive when associated account is disabled/separated.
- `Get-SPOSite.LockState` misreporting: property can return `Unlock` for a site in `NoAdditions` state. Always force `Set-SPOSite -LockState Unlock` regardless of reported state.

> *Commit: `f25b1d9`*

---

### 18 March 2026 — Shared Mailbox Migration Pipeline and Domain Correction

Three-script pipeline authored and executed. 23 shared mailboxes created in [Client]. Global
domain name correction applied (`[client].onmicrosoft.com` -> `[destination-tenant].onmicrosoft.com`).

| Item | What it does |
|------|-------------|
| `src/m365/Get-SrcSharedMailboxExport.ps1` | READ-ONLY. Produces `shared-mailboxes-inventory.csv`, `shared-mailbox-permissions.csv`, `bittitan-shared-mapping.csv`. **Executed** -- `src/output/shared-mailboxes-inventory/` |
| `src/m365/New-DstSharedMailboxImportCsv.ps1` | Pure CSV transform -- no API calls. Produces `shared-mailboxes-import.csv`. **Executed** |
| `src/m365/Import-DstSharedMailboxes.ps1` | MAKES CHANGES -- [Client] EXO. Creates 23 shared mailboxes via `New-Mailbox -Shared`; idempotent; `-PilotOnly`. **Executed** -- all 23 created |
| `wako-vault/M365BitTitan/bittitan-prestage-setup-v04.md` | v03 + Part 11: Shared Mailbox Migration |
| Domain correction (I17) | `[client].onmicrosoft.com` -> `[destination-tenant].onmicrosoft.com` across 10 active files |

**Key notes:**
- Same BitTitan project and app registrations as user mailboxes -- no new registrations required
- Inactive mailbox (Location4-old): `Get-Mailbox -IncludeInactiveMailbox` used; alias mirrors source exactly
- Location1 North Wages: source address `location1n-wages@[source-tenant-domain]` (parent domain) -- confirmed valid

> *Commit: `00f0e43`*

---

### 17 March 2026 — BitTitan OneDrive Endpoint Auth Correction and Provisioning Troubleshooting

BitTitan OneDrive endpoint UI does **not** expose AppID + Client Secret. Correct auth model is
delegated PKCE OAuth using BitTitan's own registered app.

**BitTitan OneDrive endpoints configured (delegated permissions, 17 Mar 2026):**
- Source ([Source Tenant]): Tenant ID `[source-tenant-id]` -- GA consent granted; endpoint tested
- Destination ([Client]): Tenant ID `[destination-tenant-id]` -- GA consent granted; endpoint tested

**Critical: two Entra app registrations to delete:**
`MigrationWiz - [Source Tenant] OneDrive Source` and `MigrationWiz - [Client] OneDrive Destination` were
created per v01 Parts 2-3 but cannot be used in the BitTitan OneDrive endpoint UI. Delete from
both Entra tenants to avoid confusion.

| Item | What it does |
|------|-------------|
| `wako-vault/M365BitTitan/bittitan-onedrive-prestage-v02.md` | v01 + Parts 2-3 superseded notice + Annex A (auth model correction, delegated PKCE model, security considerations, action table) |
| `src/m365/Request-DstOneDriveProvisioning_v02.ps1` | MAKES CHANGES -- alternative provisioning via `Get-MgUserDrive` (Graph / PS7); fallback for slow `Request-SPOPersonalSite` queue on new tenants |

> *Commit: `0a3bd9d`*

---

### 17 March 2026 — OneDrive Migration: Pre-Stage Procedure and Provisioning Scripts

Two scripts authored. `Request-DstOneDriveProvisioning.ps1` executed for all 66 users.

| Item | What it does |
|------|-------------|
| `wako-vault/M365BitTitan/bittitan-onedrive-prestage-v01.md` | 10-part OneDrive pre-stage procedure; app registrations, BitTitan project/endpoint setup, user mapping, pre-stage execution, monitoring, hard gate |
| `src/m365/Request-DstOneDriveProvisioning.ps1` | MAKES CHANGES -- [Client] SPO. Reads import CSV, `Request-SPOPersonalSite` per user; PS5.1. **Executed 17 Mar 2026, 13:24** -- 66/66 requests submitted, 0 failures |
| `src/m365/Get-DstOneDriveProvisioningStatus.ps1` | READ-ONLY. Derives expected OneDrive URL per UPN, queries SPO; outputs Provisioned/NotProvisioned/Error CSV; hard gate check before migration; PS5.1 |

> *Commit: `7857462`*

---

### 16 March 2026 — BitTitan MigrationWiz Pre-Stage Setup and Execution

BitTitan project stood up end-to-end for Exchange Online mailbox pre-staging. Procedure iterated
v01 -> v03 (ApplicationImpersonation deprecated Feb 2025; replaced with Entra ID app + OAuth).

| Step | Detail |
|------|--------|
| EWS enabled -- [Source Tenant] | `EwsEnabled = True` via `Set-OrganizationConfig`. No application access policy |
| EWS enabled -- [Client] | Set to `True` |
| Entra app registration -- [Source Tenant] | `MigrationWiz - [Source Tenant] Source`; `EWS.AccessAsUser.All` + `full_access_as_app`; Client Secret expires 2026-12-09 |
| Entra app registration -- [Client] | `MigrationWiz - [Client] Destination`; same permissions; expires 2026-12-09 |
| BitTitan project created | `[Client] - Mailbox Pre-Stage 1 - Mar 2026` |
| Source endpoint configured | [Source Tenant] -- API-only OAuth; endpoint test passed |
| Destination endpoint configured | [Client] -- API-only OAuth; endpoint test passed |
| Test mailbox pre-staged | One pilot mailbox migrated and validated in [Client] OWA |

**Operator note -- Client secret expiry:** Both secrets expire 2026-12-09. Calendar reminder set for 2026-11-09. BitTitan connects using app credentials; no MFA exclusions or dedicated migration admin account required.

> *Commit: `442915a`*

---

### 13 March 2026 — Licence Assignment, Group Membership Script, and Migration Trackers

All 66 user accounts added to `Grp-M365-BusinessPremium`. M365 Business Premium licence assigned
via group-based licensing in Entra admin center.

**`Add-DstUsersToGroup.ps1`** (MAKES CHANGES -- [Client] Entra):
- Reads `dst-users-import_v02.csv`; resolves target group once by display name; fetches existing members into `HashSet` (O(1) skip check)
- Per-user: UPN not found -> `NotFound`; already member -> `AlreadyMember`; otherwise `New-MgGroupMember`
- Required scopes: `Group.Read.All`, `GroupMember.ReadWrite.All`, `User.Read.All`

**Migration trackers authored:**

| Document | Purpose |
|----------|---------|
| `wako-vault/zz_[client]-m365-migration-tracker.md` | M365/mailbox/OneDrive migration tracker -- 8 phases from pre-migration prep through post-go-live monitoring |
| `wako-vault/ww_[client]-device-migration-tracker.md` | Device migration tracker -- Autopilot bootstrap, Intune policies, rollout, post-provisioning |

Source files consolidated and deleted: `yy_[client]-device-intune-autopilot-bootstrap.md` and
`yy_[client]-device-intune-devmgmt-index.md`.

> *Commits: `31def5d`, `feb50ee`, `af3f437`*

---

### 13 March 2026 — Intune As-Built Guide and Additional Security Policies Completed

Consolidated Intune as-built guide authored (`yy_[client]-device-intune-asbuilt.md`).
Four additional security policies completed.

**Newly completed Intune objects:**

| Object | Name | Type | Notes |
|--------|------|------|-------|
| Entra device group | `GRP-[Client]-PilotDevices` | Security, Assigned | Pilot/test devices |
| Security policy | `SEC-[Client]-BitLocker` | Disk encryption (Settings Catalog) | BitLocker with TPM |
| Security policy | `SEC-[Client]-LAPS` | Account protection -- LAPS | Windows LAPS (separate profile type since July 2024) |
| Security policy | `SEC-[Client]-AccountProtect` | Account protection (Preview) | Credential Guard |

**Production hash import:** All device Autopilot hash CSVs imported via `Import-DstAutopilotHashesLocal.ps1`. Confirmed complete.

**As-built checklist state (13 Mar):**

| Category | Done | Pending |
|----------|------|---------|
| Entra Groups | 2/2 | 0 |
| Autopilot & Enrollment | 3/3 | 0 |
| Windows Update Rings | 2/2 | 0 |
| Security Policies | 4/5 | `SEC-[Client]-Firewall` |
| Microsoft Defender | 0/3 | `DEF-[Client]-AV`, `DEF-[Client]-ASR`, `DEF-[Client]-EDR` |
| Configuration Profiles | 1/4 | `CFG-[Client]-DeviceRestrict`, `CFG-[Client]-WiFiCert`, `CFG-[Client]-WinUpdate` |

> *Commits: `4b56125`, `4b756b2`, `feb50ee`*

---

### 12 March 2026 — Security and PII Data Hygiene

| Change | Detail |
|--------|--------|
| PII input CSVs removed from git tracking | `[client]-users-inscope.csv`, `[client]-users-inscope2.csv`, `entra-user-attributes.csv`, `dst-users-import.csv`, `[client]-users-homedrive.csv` -- files remain on disk |
| `src/ContainerDetails.txt` | Removed from tracking (Azure Blob SAS tokens) |
| `.gitignore` updated | Excludes `src/input/*.csv`, `src/output/**`, `src/ContainerDetails.txt`, `.obsidian/workspace.json` |
| `CLAUDE.md` updated | Current repo structure, file naming conventions, explicit note that Graph scripts require PowerShell 7 |

> *Commits: `8f985fb`, `2e0fcf6`*

---

### 11–12 March 2026 — Intune Bootstrap, Autopilot Hash Pipeline, Test Device Validated

[Client] Intune configured end-to-end for Windows Autopilot. All pre-requisites stood up.
Test device wiped from [Source Tenant] Intune and re-enrolled into [Client] via Autopilot.

**Intune objects configured and confirmed Done:**

| Object | Name | Type | Notes |
|--------|------|------|-------|
| Entra device group | `GRP-[Client]-AutopilotDevices` | Security, Assigned | Target for all Autopilot policies |
| Autopilot profile | `AP-[Client]-UserDriven` | User-driven, Entra join | Device naming `DST-%SERIAL%`; OOBE skips |
| App suite | `APP-[Client]-M365Apps` | M365 Apps for Windows | Monthly Enterprise Channel |
| Enrollment Status Page | `ESP-[Client]-Default` | ESP | Blocks desktop until M365 Apps installs |
| Update ring | `UPD-[Client]-Standard` | Update ring | 7-day quality / 30-day feature deferral |
| Update ring | `UPD-[Client]-Pilot` | Update ring | 0-day quality / 7-day feature deferral |
| Security baseline | `SEC-[Client]-Baseline` | Win 10/later Security Baseline | Windows 11 24H2; accept all defaults |
| Config profile | `CFG-[Client]-KerberosTGT` | Custom OMA-URI | Enables Entra Kerberos TGT retrieval at logon for Azure Files SMB auth |

**CFG-[Client]-KerberosTGT OMA-URI:** `./Device/Vendor/MSFT/Policy/Config/Kerberos/CloudKerberosTicketRetrievalEnabled` = `1`

**Test device validated:** [Source Tenant]-1128 (Serial: AUD83307JL) wiped, Autopilot triggered, ESP ran and
installed Office, enrolled in [Client] -- complete on first poll.

**Autopilot hash pipeline:**

| Script | What it does |
|--------|-------------|
| `New-DstUsersDeviceSerial.ps1` | Bridges user-device mapping to hash import; stages CSVs into `input/toimport/`; enriches user-device-serial mapping |
| `Get-DstAutopilotHashesLocal.ps1` | Downloads hash CSVs from Azure Blob (Shared Key auth) to local timestamped folder |
| `Import-DstAutopilotHashesLocal.ps1` | **MAKES CHANGES -- [Client] Intune.** Merges and imports CSVs via Graph API; polls async status (30s / 15min); run-scoped report |

> *Commits: `3c8877d`, `dfd77e7`, `4b56125`*

---

### 10 March 2026 — MFA Configuration Scripts

Three-version MFA script family authored.

| Script | Approach | Status |
|--------|----------|--------|
| `Set-DstAllUsers-SMSMFA_v01.ps1` | MSOnline module (deprecated); per-user; SMS only | Superseded |
| `Set-DstAllUsersSMSMFA_v02.ps1` | Graph-only; SMS + Voice + Registration Campaign (zero-snooze) | Superseded |
| `Set-DstAllUsersSMSMFA_v03.ps1` | Graph-only; adds CA policy "Require MFA -- All Users" in report-only mode | **Recommended** |

**v03 deployment notes:**
- Steps 1-2: Enable SMS and Voice (mobile only; office phone excluded) at tenant level
- Step 3: Registration Campaign -- `snoozeDurationInDays: 0`; fires at first sign-in; disabled accounts unaffected
- Step 4: CA policy created in `enabledForReportingButNotEnforced` -- **switch to `enabled` only after all users have registered an MFA method**

`Set-DstAllUsersSMSMFA-README.md` added with version comparison, deployment sequence, verification checklist.

> *Commits: `e247e7f`, `5de5d16`*

---

### 10 March 2026 — User Account Import Pipeline

**`Update-DstUserTempPasswords.ps1`** (pure CSV transform -- no Graph connection):
- Reads `dst-users-import.csv`; generates unique 12-char random password per user (ambiguous characters `0`, `O`, `l`, `1`, `I` excluded)
- Writes `dst-users-import_v02.csv` + `src/output/dst-user-passwords.csv` (not committed)

**`Import-DstUsers.ps1`** (Graph; writes to [Client]):
- Creates accounts via `New-MgUser`; all accounts created **disabled** with `ForceChangePasswordNextSignIn = $true`
- `-PilotOnly` switch; idempotent (skips existing users); outputs `import-results.csv` (Created / Skipped / Failed)

> *Commit: `c270ec1`*

---

### 10 March 2026 — Intune Profile Export and OneDrive Policy Documentation

**`Get-SrcIntuneProfile.ps1`** (read-only; targets [Source Tenant] tenant):
- Searches both Intune profile endpoints by display name: `deviceConfigurations` and `configurationPolicies`
- Exports matching profile(s) as JSON with `exportMeta` block (admin, tenant ID, timestamp, endpoint, profile ID)
- Params: `-ProfileName` (default: `OneDrive`), optional `-TenantId`

**OneDrive profile migration note:** KFM Silent setting hardcodes [Source Tenant] tenant GUID (). Update to [Client] GUID before import. KFM is deferred and out of scope.

**`Get-DstAzureStructure.ps1`** (read-only; targets [Client] Azure):
- Reports all management groups (flat list + indented hierarchy) and all subscriptions
- Outputs: `azure-management-groups.csv`, `azure-subscriptions.csv`

> *Commit: `f85014a`*

---

### 9 March 2026 — M365 Inventory and Data Collection

Scripts authored and executed against the [Source Tenant] tenant (Exchange Online + Entra + SharePoint).

| Script | Output | Notes |
|--------|--------|-------|
| `Get-SrcMailboxInventory.ps1` | `mailboxes.csv`, `shared-mailboxes.csv`, `distribution-groups.csv`, `mailbox-permissions.csv` | Modern auth; DG member handling corrected |
| `Get-SrcMailboxInventory.ps1` (sizes) | `mailbox-sizes.csv` | `TotalItemSizeMB` column empty -- re-query required |
| `Get-SrcSharePointInventory.ps1` | `sharepoint-sites.csv`, `onedrive-sites.csv` | Full site inventory |
| `Get-SrcUserEntraAtributes.ps1` | `entra-user-attributes.csv` | Two runs |
| `New-DstUserImportCsv.ps1` | `dst-users-import.csv` | Transforms [Source Tenant] Entra export -> [Client] bulk import format |

**Inventory snapshot ([Source Tenant] tenant, 9 Mar 2026):**

| Dataset | Count |
|---------|-------|
| User mailboxes | ~60-70 (in-scope subset) |
| Shared mailboxes | 410 |
| Distribution groups | ~90 (with membership) |
| Mailbox permission entries | 1,214 (Full Access + Send As + Send on Behalf) |

All outputs stored at `src/output/m365-related/`.

> *Commit: `5599ea8`*

---

### March 2026 — Autopilot Hash Collection Infrastructure

**`src/endpoint-mgmt/Get-SrcDeviceHash.ps1`** deployed via Intune script policy to all [Source Tenant]-managed devices.

Execution context: **SYSTEM** (required -- `MDM_DevDetail_Ext01` WMI class only returns data under SYSTEM).  
Idempotent via marker file at `C:\ProgramData\AutopilotHashUpload\uploaded.txt`.  
Blob naming: `{COMPUTERNAME}.csv`.

**Flow per device:**
1. Serial number via `Win32_BIOS.SerialNumber`
2. Base64-encoded Autopilot hardware hash via `MDM_DevDetail_Ext01.DeviceHardwareData`
3. Standard Autopilot CSV formatted (Device Serial Number, Windows Product ID, Hardware Hash, Group Tag, Assigned User)
4. CSV HTTP PUT to Azure Blob Storage (`intunecollection` account, `hashes` container); up to 5 retries with quadratic backoff
5. Marker file written on success

---

### 2–7 March 2026 — Device Design Overhaul; M365 Design Session 02

**Major pivot: Manual Disjoin/Rejoin -> Windows Autopilot (full device reset)**

55-dimension method comparison produced (`ww_[client]-device-design-disjoin.md`). Method B (Windows Autopilot) selected. Client requirement: local device data **not** preserved.

**Design changes confirmed:**

| Change | Detail |
|--------|--------|
| OneDrive sole preservation mechanism | BitTitan MigrationWiz OD-to-OD is the only data path. Local device data irrecoverably lost at reset. |
| Per-user completeness gate | Hard gate: per-user OneDrive migration must be 100% validated before device reset is authorised. No exceptions. |
| Written user acknowledgement | Users must sign written consent before their device is reset. |
| HID export/import | Hardware identifier must be collected from each device, uploaded to Azure Blob, and imported into [Client] Intune. |

**M365 design document updated (v0.4 -> v0.11):**
- v0.5: DNS section rewritten using live DNS query output
- v0.8: Critical gap -- BitTitan does not migrate 1,214 mailbox permissions; manual recreation required
- v0.9: Two-phase model confirmed -- Pilot (5-10 users, week of 17 Mar) + Rollout (remaining, week of 24 Mar)

> *Commits: `ad76f5f`, `842110c`, `f2d073a`, `988900c`, `3263021`, `0da557c`, `1357a16`*

---

### Late February – Early March 2026 — Engagement Initiation; Design Foundation

- Source `.docx` design artefacts converted to GFM Markdown via `convert-docs.sh` (pandoc-based batch converter), populating `wako-vault/`
- Reference documents ingested: ERP server design, Azure infrastructure proposal, SOW
- **M365 design, Session 01 (v0.1 -> v0.4):** Architecture established -- cloud-only Entra ID, Exchange Online, BitTitan Office-to-Office, EOP
- **Device / User Profile design, Session 01 (v0.1 -> v0.5):** Manual Disjoin/Rejoin as original approach; MDM User Scope identified as highest-risk
- **CLAUDE.md** added (vault conventions, file naming, key design decisions)
- All vault documents renamed from `starscaffolding` prefix -> `[client]` (confirmed domain spelling)
- `.gitignore` added; DNS query output untracked

> *Commits: `ab75b58`, `532b880`, `a341221`, `c4c7881`, `bf36325`, `d3b53ba`*

---
