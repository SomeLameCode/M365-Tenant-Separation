# Session Log — [Client] M365 Tenant Separation

> **Purpose:** Management and governance audit trail. RAID changes, decisions made, WBS
> completions, artefact index additions, governance updates, planning sessions.
> Entries newest first.
>
> **What belongs here:** RAID table changes, decision log updates, WBS task completions,
> artefact index additions, next-actions changes, planning and governance sessions.
>
> **What belongs elsewhere:**
> - Scripts authored/executed, documents produced, migrations run → `_project-delivery/_session-log.md`
> - RAID registers (Risks, Assumptions, Issues, Dependencies) → `project_log.md`
> - Task completion tracking → `wbs.md`
> - Key decisions with rationale → `decision_log.md`
>
> **Migrated from:** `wako-vault/project-progress.md` (Chronological Event Log) and
> `_project/project_log.md` (Session Log section, now removed).
> **Split:** Delivery activity extracted to `_project-delivery/_session-log.md` (2026-04-09).

---

### 2026-04-20 -- EPM device migration as-built authored; 18-device Phase 2 issue opened

EPM device migration as-built completed; 18 incorrectly enrolled devices recorded as open issue and design deviation; RAID and artefact index updated.
*Delivery work (scripts, documents, executions) -- see `_project-delivery/_session-log.md`.*

| Action | Notes |
|--------|-------|
| Artefact index updated | `epm-asbuilt-devices-v01.md` added to Intune / Endpoint Management section |
| Decision log updated | D-036: [Provider] to own Phase 2 Autopilot re-enrolment for 18 devices |
| RAID I24 opened | 18 devices enrolled but Autopilot not completed correctly; not under Intune management; Phase 2 remediation required (E-OI-01) |
| RAID I03 updated | Azure Files confirmed accessible from enrolled laptops (2026-04-20); mechanism unclear (Kerberos vs storage key); no longer EPM open item |
| RAID A03/A04 updated | Per-user OneDrive check and acknowledgements not enforced as formal gates pre-reset; recorded as deviation D2 in EPM as-built |
| next-actions.md refreshed | EPM as-built removed (DONE); Phase 2 Autopilot remediation added as ⏳ |
| WBS counter corrected | 106 → 107 / 115 (grep verification -- counter was stale; no new tasks ticked this session) |

**Immediate next actions:**
- DMARC p=quarantine — apply NOW (overdue since 2026-04-14); update DNS at Netregistry; resolve I23
- Phase 2 Autopilot re-enrolment for 18 devices — schedule as separate engagement under [Provider] ownership
- Clean up MigrationWiz app registrations from both tenants (D-035)

> *Commit: `3fe9aa0`*

---

### 2026-04-17 -- M365 as-built authored; RAID clean-up; EPM as-built deferred

M365 tenant as-built completed and accuracy-reviewed; RAID issues I10 and I18 resolved; I23 opened for overdue DMARC progression; three decisions logged.
*Delivery work (scripts, documents) -- see `_project-delivery/_session-log.md`.*

| Action | Notes |
|--------|-------|
| Artefact index updated | `m365-asbuilt-tenant-v01.md`, `Copy-DstSharedMailboxContent.ps1`, `azr-asbuilt-universalprint-v01.md` added |
| Decision log updated | D-033 (script IP protection), D-034 (EXO PST cmdlets not in EXO), D-035 (app reg cleanup) |
| RAID I10 closed | location1s-wages1/location1s-wages2 Send-on-Behalf to user applied; ticked in WBS |
| RAID I18 closed | Operations1 + Operations1 [State-1] migrated post-cutover (M1); complete |
| RAID I23 opened | DMARC p=quarantine transition overdue -- targeted 2026-04-14; not yet confirmed |
| next-actions.md refreshed | DMARC escalated to 🔴 overdue; app reg item updated; EPM as-built added |
| WBS counter unchanged | 106 / 115 -- no new tasks completed this session |

**Immediate next actions:**
- DMARC p=quarantine -- apply NOW (3 days overdue); update DNS at Netregistry
- Author EPM device management as-built (Monday 2026-04-21)
- Clean up MigrationWiz app registrations from both tenants

> *Commit: `abecb13`*

---

### 2026-04-09 -- Governance restructuring (session log split); M365 + EPM as-built close-out

Session log split into delivery vs management; all M365 and EPM delivery docs updated to post go-live actuals; artefact index updated for script archive and new input files.
*Delivery work (scripts, documents, migration passes) -- see `_project-delivery/_session-log.md`.*

| Action | Notes |
|--------|-------|
| Session log split (98491e6) | `session_log.md` split into `_project-delivery/_session.md` (delivery) and `_project-management/_session.md` (management); all cross-file references updated; `/prj-upd-delivery` and `/prj-upd-management` commands updated |
| Session logs renamed _session.md -> _session-log.md (69ed7a7) | Both logs renamed; all references updated across README, artefact_index, decision_log, project_log, commands |
| 5 endpoint-mgmt scripts archived (69ed7a7) | `Import-DstAutopilotHashesLocal.ps1`, `Set-DstAllUsers-SMSMFA_v01.ps1`, `Set-DstAllUsersSMSMFA_v02.ps1`, `Set-DstUserPassword-Msol.ps1`, `Set-DstUserPassword.ps1` moved to `src/endpoint-mgmt/archive/` |
| Artefact index updated | 5 archived script paths corrected; 4 new items added (users-all.txt, 2 Intune JSONs, prj-ref-observations); stale deleted-file entries removed |
| WBS counter unchanged | 106 / 115 -- no new tasks completed; delivery doc as-built pass not a distinct WBS task |
| next-actions.md updated | [Source Tenant] forwarding rule and ERP SMTP items removed (confirmed done in as-built docs); updated date |

**Immediate next actions:**
- DMARC progression: p=quarantine at ~2026-04-14, p=reject at ~2026-04-28
- Mimecast decommission: coordinate with [Source Tenant] IT (status not confirmed)
- BitTitan app secret renewal: 2026-11-09 calendar reminder (secret expires 2026-12-09)

> *Commits: `98491e6`, `69ed7a7`, `aa5f3bc`, `ca5ec03`*

---

### 2026-04-02 -- [Source Tenant] source-tenant cleanup: user disable, GAL hide, SMTP forward

59 migrated users disabled in [Source Tenant]. All major migration workstreams completed.
*Delivery work (scripts, executions, migration completions) -- see delivery session log.*

| Action | Output / Result | Notes |
|--------|----------------|-------|
| WBS counter corrected | 91/115 -> 106/115 | Grep confirmed 106 checked, 9 unchecked; counter was stale from earlier in engagement |
| D-032 added to decision log | `Set-ADUser` required for [Source Tenant] GAL/forward changes -- EXO write blocked on AD-synced objects | AD Connect hybrid constraint; must write Exchange AD schema attributes on-prem |
| Artefact index updated | 3 scripts + 4 input files added; decision count updated D-030->D-032 | `Get-SrcDistributionGroups.ps1`, `Import-DstDistributionGroups.ps1`, `Set-SrcGalHideAndForward.ps1`; `users0330.txt`, `users0401 -first.txt`, `users0401.txt`, `users-hide-gal.txt` |
| Project marked complete; next-actions converted to mop-up mode | `_project-management/next-actions.md` | 5 hygiene items remain: [Source Tenant] forward rule removal, DMARC progression, ERP SMTP relay, Mimecast decommission, BitTitan secret renewal (by 2026-11-09) |

> *Commits: `a204f2f`, `91957cc`*

---

### 2026-04-01 — Day 1 post go-live support (2): additional users; Nitro Intune pkg; PM observations

user and user provisioned. Nitro scripts created. Scripts reorganised.
*All table rows in delivery session log.*

**Immediate next actions:**
- Continue Autopilot full rollout wave (WBS 3.3)
- Distribution groups (I09)
- Delta passes (mailbox + OneDrive)

> *Commit: `15c988b`*

---

### 2026-04-01 — Day 1 post go-live support: password reset investigation; CA policy finding

CA policy blocking custom password assignment. Workaround established.
*Scripts authored and execution results -- see delivery session log.*

| Action | Output / Result | Notes |
|--------|----------------|-------|
| Delivery index and status updated | `index.md`, `_delivery-status.md` | New summary doc registered; `m365-runbook-cutover-v01.md` last-updated corrected to 2026-03-31 |

**Immediate next actions:**
- Continue Autopilot full rollout wave (WBS 3.3) -- highest priority
- Delta passes (mailbox + OneDrive) for all remaining users
- Distribution groups (I09) -- still unresolved

> *Commit: `065ffe7`*

---

### 2026-03-31 — Domain cutover complete; UPNs updated; proceeding to Autopilot

Domain released from [Source Tenant], added to [Client].
*Scripts authored and execution details -- see delivery session log.*

| Action | Output / Result | Notes |
|--------|----------------|-------|
| `[client-domain]` added and verified in [Client] | WBS 2.7 task complete | |
| All [Client] user UPNs updated | WBS 2.7 task complete | |

**Immediate next actions:**
- Full Autopilot rollout wave -- per-user OneDrive gate + written acknowledgements + remaining device resets
- Delta passes (mailbox + OneDrive) for all remaining users
- Distribution groups (I09) -- ~90 groups still not recreated; email cutover blocker

> *Commit: `e19c019`*

---

### 2026-03-31 — Go-live day: final user provisioned; script bugs fixed; cutover underway

Go-live day (31 March 2026). Final user provisioned. Cutover runbook in active use.
*Script fixes and provisioning execution -- see delivery session log.*

| Action | Output / Result | Notes |
|--------|----------------|-------|
| I20 updated | user (7th user beyond original scope) added 2026-03-31 | All additional users now provisioned |

**Immediate next actions:**
- Execute mailbox + OneDrive delta passes (cutover -- time-critical)
- `[client-domain]` domain release from [Source Tenant] -> add + verify in [Client] -> update MX/SPF/DKIM
- Distribution groups (~90) -- I09 -- email cutover blocker

> *Commit: `c977917`*

---

### 2026-03-30 — SharePoint site recreation executed; permissions ready to apply

All remaining SharePoint Team sites recreated. Permissions script refactored.
*Execution details -- see delivery session log.*

**Immediate next actions:**
- Apply permissions: `powershell.exe -ExecutionPolicy Bypass -File .\Set-DstSharePointPermissions.ps1 -OwnerUpn "admin2@[destination-tenant].onmicrosoft.com"`
- [SP-Site-Src-2]: add owner manually in SPO Admin Center
- Distribution groups (~90) -- go-live blocker (I09), nothing started

> *Commit: `9f40d53`*

---

### 2026-03-30 — SharePoint recreation pre-flight: CSV corrected, approach decision pending

Pre-execution review. Option A vs Option B evaluated; CSV corrected.
*Analysis and file fixes -- see delivery session log.*

**Immediate next actions:**
- Choose Option A or Option B for SharePoint recreation, then execute
- Run `New-DstTeamSites.ps1` (10 sites correct in CSV)
- Re-apply permissions + re-submit BitTitan prestage per site
- Distribution groups (~90) -- go-live blocker (I09)

> *No commit*

---

### 2026-03-30 — 5 unplanned new users provisioned; script authentication hardened

5 additional users provisioned before cutover. Authentication approach standardised.

| Action | Output / Result | Notes |
|--------|----------------|-------|
| I20 + I21 raised in project_log.md; next-actions.md updated | — | I20 = 5 new users; I21 = SharePoint migration approach change to manual download/upload |

*Script fixes and provisioning execution -- see delivery session log.*

**I20 status:** Accounts created ✅ -- licences assigned ✅ -- OneDrive provisioning pending

**Immediate next actions:**
- Re-run `src/m365/Request-DstOneDriveProvisioning_v02.ps1` in ~1 hour (licence propagation window)
- Create BitTitan mailbox + OneDrive migration tasks for newly licensed users
- Move to SharePoint: recreate remaining 10 sites
- Distribution groups (~90) -- go-live blocker still open

> *No commit*

---

### 2026-03-28 — SharePoint Teams recreation: [SP-Group-1] test complete; 10 sites pending

SharePoint STS#3 -> M365 Group + Teams recreation approach decided. [SP-Group-1] test passed.

| Action | Output | Notes |
|--------|--------|-------|
| **D-026 decided**: delete STS#3 + recreate via `New-Team` | — | `New-Team -MailNickName {slug}` creates M365 Group + Teams + SharePoint at identical URL; BitTitan paths unchanged; permissions re-applied; prestage re-submitted |
| I08 resolved -- SharePoint Shared Document licences confirmed active | — | Licences active 2026-03-28; purchase initiated 2026-03-24 |

*Scripts authored and test execution -- see delivery session log.*

**Immediate next actions:**
- Wait for [SP-Group-1] prestage to show Completed (non-zero file count) in BitTitan
- Run `New-DstTeamSites.ps1` for remaining 10 sites
- Re-apply permissions + re-submit prestage for all 10 newly recreated sites
- Distribution groups (~90) -- I09 -- go-live blocker

> *Commit: `8d84630`*

---

### 2026-03-27 — SharePoint site permissions applied to [Client] destination

Two scripts authored and executed. Site permissions migrated for all 13 in-scope sites.
*Scripts and execution details -- see delivery session log.*

> *No commit*

---

### 2026-03-26 — Governance cleanup; medium-project template created

Governance-only session. `1_template-medium-project` scaffold extracted. File renames applied.
*File creation and renames -- see delivery session log.*

**Immediate next actions:**
- Apply group assignments in Intune portal (use `temp/profiles.txt`; create `SEC-[Client]-Firewall`)
- Recreate ~90 distribution groups in [Client] (I09 -- go-live dependency, 5 days)
- Run mailbox + OneDrive delta passes (window: 26-30 March)

> *Commit: `7a78367`*

---

### 2026-03-26 — Azure delivery set complete; M365 cutover runbook; vault clearance; governance tooling

Delivery-heavy session. Azure delivery document set complete. Index created. Commands renamed.

| Action | Commit | Notes |
|---|---|---|
| `_project-delivery/index.md` created | `7ba2f91`/`8a8dae3` | Full delivery document TOC -- m365, epm, az workstreams + archive |
| CLAUDE.md + README.md updated | `da302c2` | Reflect vault clearance, new `_project-delivery/` structure, azr prefix, index.md entry point |
| Slash commands renamed | `cce7151` | `end-session` -> `update-management`; `end-delivery` -> `update-delivery`; artefact_index overlap removed from update-delivery |

*Delivery documents produced and archive consolidation -- see delivery session log.*

**Azure delivery approach (D-022):** Component-based validation used for Azure (infrastructure already
deployed by [Provider] Azure team); no runbooks required. Two P1 go-live blockers remain (I01
ERP-SQL IRPending, I02 file share backup IRPending).

**Immediate next actions:**
- Apply group assignments in Intune portal (use `temp/profiles.txt`; create `SEC-[Client]-Firewall`)
- Recreate ~90 distribution groups in [Client] (I09 -- go-live dependency)
- Run mailbox + OneDrive delta passes (window: 26-30 March)

> *Commit: `35b27bc`*

---

### 2026-03-26 — Intune group assignments documented; Delivery Optimization settings defined

Preparation session. Group assignment decisions recorded.

| Action | Notes |
|---|---|
| D-020 recorded | Most profiles -> `All Devices` (Intune built-in virtual group) |
| D-021 recorded | `CFG-[Client]-OneDrive`, `CFG-[Client]-VPN-AzureGateway` -> `All Users`; `SEC-[Client]-BitLocker`, `SEC-[Client]-Firewall`, `CFG-[Client]-DeviceRestrict`, `CFG-[Client]-WiFiCert` -> `GRP-[Client]-AutopilotDevices`; Update rings split between `GRP-[Client]-AutopilotDevices` and `GRP-[Client]-PilotDevices` |

*Documents updated -- see delivery session log.*

**Immediate next actions:**
- Apply group assignments in Intune portal -- use `temp/profiles.txt` as the checklist
- Create and assign `SEC-[Client]-Firewall` (last unconfigured policy)
- Run mailbox + OneDrive delta passes (window closes 30 March)
- Distribution groups -- highest-priority unblocked task before cutover

> *Commit: `ca65d87`*

---

### 2026-03-25 — Intune security policies completed: BitLocker fix, Defender AV/EDR, WHfB, device restrictions

7 Intune policies applied. 6 WBS tasks ticked.

| Action | Notes |
|---|---|
| D-018 added | BitLocker silent encryption requires `Allow Warning For Other Disk Encryption = Block` + `Allow Standard User Encryption = Allow` together |
| D-019 added | WHfB standalone profile type removed from Intune July 2024; now configured via a second Account protection profile |
| WBS progress updated | 59 -> 65 / 114 tasks complete (6 tasks ticked this session) |

*Policy execution details -- see delivery session log.*

**Immediate next actions:**
- Recreate ~90 distribution groups in [Client] before 31 March cutover (I09 -- highest priority)
- Apply 2 manual Send-on-Behalf permissions -- location1s-wages1/location1s-wages2 to user (I10)
- Run mailbox + OneDrive delta passes (26-30 March window)
- Apply `SEC-[Client]-Firewall` -- only remaining outstanding Intune policy
- Review ASR audit report in Defender portal after 3-5 days before switching any rule to Block

> *Commit: `d3d6caa`*

---

### 2026-03-25 — Late-breaking changes: MX cutover confirmed 31 March; domain release actioned

Late-breaking client information received. Project plan updated.

| Document | Change |
|---|---|
| `_project/next-actions.md` | Rewritten: domain escalation removed (actioned); distribution groups elevated to critical; delta pass window updated to 26-30 Mar; Intune policy confirmation added |
| `_project/project_log.md` | R01 Open -> Mitigated; A01 Holding -> Confirmed; A08 updated; D01 notes updated; A10 (change champions) and A11 (1-week support) added |
| `_project/decision_log.md` | D-017 added: MX cutover confirmed 31 March, not 24 March |
| `_project/project_charter.md` | M6 milestone shifted to 31 Mar; two new assumptions (change champions, 1-week support); A01 updated to confirmed-in-progress |

*Vault/delivery document updates -- see delivery session log.*

**Immediate next actions:**
- Complete distribution group recreation in [Client] (~90 groups) -- go-live dependency (I09) -- 6 days to cutover
- Apply 2 manual Send-on-Behalf permissions: location1s-wages1 and location1s-wages2 -> user (I10)
- Run delta passes (mailbox + OneDrive) 26-30 March before cutover day
- Confirm Intune policies deployed and ready before device reset wave

> *Commit: `6b41c8b`*

---

### 2026-03-25 — Shared mailbox pre-stage troubleshooting; MigrationWiz support options

EWS timeout root cause diagnosed. Fix applied. Two mailboxes unblocked.
*Scripts and execution details -- see delivery session log.*

**Immediate next actions:**
- Escalate `[client-domain]` domain release to client -- CRITICAL PATH (R01/D01)
- Apply 2 manual Send-on-Behalf permissions: location1s-wages1 and location1s-wages2 -> user (I10)
- Run pilot delta passes -- mailbox + OneDrive (5-10 users)
- Plan distribution group recreation (~90 groups) (I09)
- Confirm SharePoint Shared Document licences active (D03/I08)

> *Commit: `6d21961`*

---

### 2026-03-24 — CLAUDE.md cleanup; dns_check.bat relocated; WBS progress update

Documentation housekeeping.

| Change | Detail |
|--------|--------|
| WBS ticked (user-confirmed) | 3 tasks marked complete: shared mailbox permissions applied (21 mailboxes), per-user OneDrive data validated and signed off (hard gate), Site Collection Admin rights granted on all 11 source/dest SharePoint sites |

*CLAUDE.md and file relocations -- see delivery session log.*

**Immediate next actions:**
- Resolve 4 remaining shared mailbox prestage issues -- WBS 2.3
- Escalate domain release to client -- D01 / R01 -- CRITICAL PATH
- Run pilot delta passes (5-10 users) -- mailbox + OneDrive -- WBS 2.3/2.4
- Plan distribution group recreation in [Client] (~90 groups) -- I09
- Confirm SharePoint Shared Document licences active

> *Commits: `f287fb5`, `7ee2e74`*

---

### 2026-03-24 — Fix root README: replace stale vault prefixes with current subdirectory paths

Single-file fix. *See delivery session log.*

**Immediate next actions:**
- Resolve 4 remaining shared mailbox prestage issues -- WBS 2.3
- Escalate domain release to client -- D01 / R01 -- CRITICAL PATH
- Run pilot delta passes (5-10 users) -- mailbox + OneDrive
- Plan distribution group recreation (~90 groups) -- I09

> *Commit: `7b22237`*

---

### 2026-03-24 — src/ restructure: WBS-aligned subdirectories; path updates across docs

`src/` reorganised from flat layout into WBS-aligned subdirectories.

| Change | Detail |
|--------|--------|
| `_project/artefact_index.md` | All 44 script rows updated with correct `src/azure/`, `src/endpoint-mgmt/`, or `src/m365/` prefix |

*Script moves and vault/doc path updates -- see delivery session log.*

**Immediate next actions:**
- Resolve 4 remaining shared mailbox prestage issues -- WBS 2.3
- Escalate domain release to client -- D01 / R01 -- CRITICAL PATH
- Run pilot delta passes (5-10 users)
- Plan distribution group recreation (~90 groups) -- I09

> *Commit: `b887fee`*

---

### 2026-03-24 — m365 folder rename; runbook status updates; split mailbox runbook

Vault `M365BitTitan/` folder renamed. Runbooks split and archived.
*All file changes -- see delivery session log.*

**Immediate next actions:**
- Resolve 4 remaining shared mailbox prestage issues (I08-adjacent investigation) -- WBS 2.3
- Confirm SharePoint Shared Document licences active in BitTitan portal -- I08 / D03
- Recreate distribution groups in [Client] (~90 groups) -- I09
- Initiate pilot migration (5-10 users -- mailbox + OneDrive delta pass)
- Escalate domain release to client -- D01 / R01
- Initiate Azure go-live blocker resolution -- I01, I02

> *Commits: `4c971af`, `4fe0cba`, `b0da714`, `6d0468a`*

---

### 24 March 2026 — wako-vault restructure: workstream folders + naming convention

Vault reorganised. Naming convention adopted across all ~50 documents.
*All file changes -- see delivery session log.*

**Immediate next actions:**
- Execute shared mailbox BitTitan pre-stage pass (WBS 2.3)
- Apply shared mailbox permissions (`Set-DstSharedMailboxPermissions.ps1`) (WBS 2.3)
- Recreate distribution groups in [Client] (~90 groups) -- I09
- Initiate pilot migration (5-10 users -- mailbox + OneDrive delta pass)
- Initiate Azure go-live blocker resolution (ERP-SQL backup seed, file share backup seed) -- I01, I02
- Escalate domain release to client -- D01 / R01
- Purchase SharePoint Shared Document licences -- I08

> *Commit: `a8fed66`*

---

### 24 March 2026 — Runbook file hygiene: rename and archive source doc

Source `.docx` archived. Runbook renamed.
*All file changes -- see delivery session log.*

**Immediate next actions:**
- Execute shared mailbox BitTitan pre-stage pass
- Apply shared mailbox permissions
- Recreate distribution groups (~90 groups) -- I09
- Initiate pilot migration
- Initiate Azure go-live blocker resolution -- I01, I02
- Escalate domain release -- D01 / R01
- Purchase SharePoint Shared Document licences -- I08

> *Commits: `e08b04e`, `c6f37e7`, `06935da`*

---

### 24 March 2026 — User mailbox and OneDrive pre-stage passes validated

User confirmed BitTitan MigrationWiz pre-stage passes completed for all 66 users.

| Document | Change |
|----------|--------|
| `_project/wbs.md` | 3 tasks ticked: user mailbox pre-stage validated, OneDrive provisioning verified, OneDrive pre-stage validated; counter 53 -> **56/114** |
| `_project/project_log.md` | I11 -> Resolved (all 66 OneDrive sites confirmed active); R03 notes updated (pre-stage done; device-reset sign-off still required); R04 notes clarified (permissions execution is post-full-migration step) |

*Tracker document updates -- see delivery session log.*

**Immediate next actions:**
- Execute shared mailbox BitTitan pre-stage pass (WBS 2.3)
- Apply shared mailbox permissions (`Set-DstSharedMailboxPermissions.ps1`) (WBS 2.3)
- Recreate distribution groups in [Client] (~90 groups) -- I09
- Initiate pilot migration (5-10 users -- mailbox + OneDrive delta pass)
- Complete remaining Intune policies: Firewall, Defender x3, Device Restrictions, WiFi, OneDrive profile
- Initiate Azure go-live blocker resolution (ERP-SQL backup seed, file share backup seed) -- I01, I02
- Escalate domain release to client -- D01 / R01
- Purchase SharePoint Shared Document licences -- I08

> *Commit: `c8f0376`*

---

### 24 March 2026 — Project governance structure established; session close

Project tracking migrated from `wako-vault/project-progress.md` to structured `_project/`
governance folder. Six governance documents created. Slash command created.

**Governance documents created:**

| Document | Content |
|----------|---------|
| `_project/project_charter.md` | 8-section PMI charter -- scope (14 included / 8 excluded), deliverables (11), timeline (M0-M7), 9 assumptions, 9 risks, 8 success criteria |
| `_project/wbs.md` | 114-task WBS across 3 workstreams; 49 tasks pre-ticked from project history |
| `_project/project_log.md` | RAID registers (8R, 9A, 17I, 9D) |
| `_project/decision_log.md` | 9 key decisions (D-001 to D-009) |
| `_project/requirements.md` | 42 SOW acceptance criteria from Section 5.4 |
| `_project/README.md` | Document index, workflow diagram, session start/end protocol |
| `.claude/commands/end-session.md` | Two-pass session-end slash command -- git evidence pass + conversation pass |

**Governance restructure (same session -- commit `636ff5d`):**

| Change | Detail |
|--------|--------|
| `_project/project_log.md` | Session Log section stripped; now RAID tables only (8R, 9A, 17I, 9D) |
| `_project/session_log.md` (new) | Detailed chronological diary -- 17 entries Feb-Mar 2026 newest-first |
| `_project/artefact_index.md` (new) | One-line inventory of every script and vault document; 60+ artefacts |
| `_project/README.md` | Updated to describe all 8 governance documents with workflow diagram |
| `wako-vault/project-progress.md` | Deprecation notice added; retained read-only as historical archive |
| `.claude/commands/end-session.md` | Rewritten -- Step 4A writes to `session_log.md`; Step 4E updates `artefact_index.md` |
| `.claude/commands/update-progress.md` | Deleted -- fully superseded by `/end-session` |

*Root README.md creation -- see delivery session log.*

**Immediate next actions:**
- Verify OneDrive provisioning status (`Get-DstOneDriveProvisioningStatus.ps1`) -- I11
- Validate user mailbox pre-stage progress (all ~66 at >= 95%, no blocking errors)
- Execute shared mailbox BitTitan pre-stage pass
- Apply shared mailbox permissions (`Set-DstSharedMailboxPermissions.ps1`)
- Recreate distribution groups in [Client] (~90 groups) -- I09
- Complete remaining Intune policies: Firewall, Defender x3, Device Restrictions, WiFi, OneDrive profile
- Initiate Azure go-live blocker resolution (ERP-SQL backup seed, file share backup seed) -- I01, I02
- Escalate domain release to client -- D01 / R01
- Purchase SharePoint Shared Document licences -- I08

> *Commits: `b62c28a`, `636ff5d`, `7735f0a`*

---

### 23 March 2026 — SharePoint: Communication Sites Added, Intranet Library Discovery, Runbook v04

Communication sites added to scope. Scripts updated. License cost revised to $375 USD.
*Scripts, execution results, and runbook update -- see delivery session log.*

> *Commit: `fad4e34`*

---

### 23 March 2026 — SharePoint Migration: Scope Confirmed, Destination Sites Created, Library Paths Verified

SharePoint workstream unblocked. Licensing gap identified.

| Event | Notes |
|-------|-------|
| I08 opened | Shared Document licences required separately from User Bundle -- must purchase before BitTitan can run SharePoint pre-stage |

*Scripts and execution results -- see delivery session log.*

> *Commit: `784e441`*

---

### 20 March 2026 — Azure Infrastructure Discovery: Full Suite and As-Built Docs

Azure discovery complete. Multiple go-live blockers and security gaps identified.
*Scripts, execution results, and as-built documents -- see delivery session log.*

> *Commit: `ec5f8dc`*

---

### 20 March 2026 — EWS Throttling Relief Applied; SharePoint Runbook Rewritten

EWS throttling relief applied (90-day window). SharePoint runbook rewritten.
*See delivery session log.*

> *Commit: `91b5f77`*

---

### 20 March 2026 — Azure VPN Gateway Intune Profile (CFG-[Client]-VPN-AzureGateway)

VPN deployment failure diagnosed and resolved. Correct XML format identified.
*See delivery session log.*

> *Commit: `91b5f77`*

---

### 19 March 2026 — Shared Mailbox Permission Re-Application Pipeline

Two-script pipeline authored.
*See delivery session log.*

> *Commit: `d0c6ed3`*

---

### 19 March 2026 — EWS Mailbox Size Limits Fix (ErrorMessageSizeExceeded)

EWS size limit fix applied to both tenants.
*See delivery session log.*

> *Commit: `d0c6ed3`*

---

### 19 March 2026 — SharePoint Migration Add-On: Project Setup & Pre-Checks

SharePoint confirmed as separately agreed add-on workstream.
*See delivery session log.*

> *Commit: `d0c6ed3`*

---

### 18 March 2026 — OneDrive Pre-Stage: Source Site Unlock, Account Enablement, and Procedure Update

Two blockers resolved. Three scripts authored and executed.
*See delivery session log.*

> *Commit: `f25b1d9`*

---

### 18 March 2026 — Shared Mailbox Migration Pipeline and Domain Correction

23 shared mailboxes created in [Client]. Domain name correction applied across 10 files.
*Scripts and execution details -- see delivery session log.*

> *Commit: `00f0e43`*

---

### 17 March 2026 — BitTitan OneDrive Endpoint Auth Correction and Provisioning Troubleshooting

OneDrive endpoint auth model corrected (delegated PKCE, not AppID+Secret).
*See delivery session log.*

> *Commit: `0a3bd9d`*

---

### 17 March 2026 — OneDrive Migration: Pre-Stage Procedure and Provisioning Scripts

`Request-DstOneDriveProvisioning.ps1` executed for all 66 users (66/66, 0 failures).
*See delivery session log.*

> *Commit: `7857462`*

---

### 16 March 2026 — BitTitan MigrationWiz Pre-Stage Setup and Execution

BitTitan project stood up. Test mailbox pre-staged and validated.
*Configuration steps and execution details -- see delivery session log.*

> *Commit: `442915a`*

---

### 13 March 2026 — Licence Assignment, Group Membership Script, and Migration Trackers

66 users licensed via `Grp-M365-BusinessPremium` group-based licensing.
*Scripts and migration trackers -- see delivery session log.*

> *Commits: `31def5d`, `feb50ee`, `af3f437`*

---

### 13 March 2026 — Intune As-Built Guide and Additional Security Policies Completed

4 security policies completed. Production hash import confirmed complete.
*Intune configuration and documents -- see delivery session log.*

> *Commits: `4b56125`, `4b756b2`, `feb50ee`*

---

### 12 March 2026 — Security and PII Data Hygiene

PII CSVs and SAS tokens removed from git tracking. `.gitignore` hardened.
*See delivery session log.*

> *Commits: `8f985fb`, `2e0fcf6`*

---

### 11–12 March 2026 — Intune Bootstrap, Autopilot Hash Pipeline, Test Device Validated

Intune configured end-to-end. Test device enrolled successfully.
*Configuration, scripts, and test results -- see delivery session log.*

> *Commits: `3c8877d`, `dfd77e7`, `4b56125`*

---

### 10 March 2026 — MFA Configuration Scripts

MFA scripts authored (v01-v03). v03 recommended.
*See delivery session log.*

> *Commits: `e247e7f`, `5de5d16`*

---

### 10 March 2026 — User Account Import Pipeline

Import scripts authored.
*See delivery session log.*

> *Commit: `c270ec1`*

---

### 10 March 2026 — Intune Profile Export and OneDrive Policy Documentation

Scripts authored.
*See delivery session log.*

> *Commit: `f85014a`*

---

### 9 March 2026 — M365 Inventory and Data Collection

Full [Source Tenant] tenant inventory collected.
*Scripts and execution results -- see delivery session log.*

> *Commit: `5599ea8`*

---

### March 2026 — Autopilot Hash Collection Infrastructure

Hash collection script deployed via Intune to all [Source Tenant] devices.
*See delivery session log.*

---

### 2–7 March 2026 — Device Design Overhaul; M365 Design Session 02

Major design pivot: Manual Disjoin/Rejoin -> Windows Autopilot (full device reset).

**Key design decisions:**
- Method B (Autopilot) selected from 55-dimension method comparison
- OneDrive is the sole data preservation mechanism; local device data irrecoverably lost at reset
- Per-user completeness gate established (hard gate -- no exceptions)
- Written user acknowledgement required before device reset

*Documents produced -- see delivery session log.*

> *Commits: `ad76f5f`, `842110c`, `f2d073a`, `988900c`, `3263021`, `0da557c`, `1357a16`*

---

### Late February – Early March 2026 — Engagement Initiation; Design Foundation

- SOW received from [Provider] (23 Feb 2026, 30-day validity). ~60-70 users. Key contacts: Chris Smith ([Client]), Peter Loader ([Provider])
- Architecture established: cloud-only Entra ID, Exchange Online, BitTitan Office-to-Office, EOP
- MDM User Scope identified as highest-risk configuration item
- KFM deferred (out of scope for this engagement)

*Documents and initial configuration -- see delivery session log.*

> *Commits: `ab75b58`, `532b880`, `a341221`, `c4c7881`, `bf36325`, `d3b53ba`*

---
