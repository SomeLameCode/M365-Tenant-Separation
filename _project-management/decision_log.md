# Decision Log — [Client] M365 Tenant Separation

> **Purpose:** Records key decisions made during the project — what was decided, what alternatives
> were considered, and why. Prevents re-litigating settled choices in future sessions.
>
> **When to add an entry:** Any time a non-obvious choice is made that a future session might
> question or reverse without knowing the reasoning.
>
> **Format:** Newest entries at the top. Each entry uses the next available D-NNN ID.

---

### D-036 · 2026-04-20 — [Provider] to own Phase 2 Autopilot re-enrolment for 18 incorrectly enrolled devices

**Decision:** [Provider] strongly recommends owning the Phase 2 remediation for 18 devices that were enrolled but not correctly configured via Autopilot, rather than leaving this activity to the client.

**Alternatives considered:**
- Client-led remediation — client executes the Autopilot re-enrolment process independently; high risk given that the original incorrect enrolments resulted from client-managed rollout without [Provider] oversight.
- Joint delivery — client and [Provider] share execution; adds coordination overhead without the assurance of expert ownership.

**Rationale:** The original device rollout was client-managed; limited [Provider] oversight contributed to 18 of 65 devices being incorrectly enrolled. These devices have no Intune policies applied and are unmanaged. Correct Autopilot re-enrolment requires resetting devices through OOBE again, which carries data loss risk if OneDrive is not verified first. [Provider] ownership ensures the process is executed correctly and documented. Captured as E-OI-01 in epm-asbuilt-devices-v01.md and I24 in project_log.md.

---

### D-035 · 2026-04-17 — MigrationWiz app registrations to be removed, not renewed

**Decision:** Both `MigrationWiz - [Source Tenant] Source` and `MigrationWiz - [Client] Destination` Entra app registrations should be deleted from their respective tenants, not renewed when the client secret expires.

**Alternatives considered:**
- Renew the [Client] destination app registration secret before 2026-12-09 expiry — unnecessary; migration is complete and BitTitan will not be used again.

**Rationale:** Migration is complete. Retaining OAuth app registrations with broad EWS permissions (`full_access_as_app`) on both tenants is an unnecessary attack surface. Removing them reduces risk with no operational downside.

---

### D-034 · 2026-04-17 — `New-MailboxExportRequest` / PST export-import not available in Exchange Online

**Decision:** PST-based mailbox copy via `New-MailboxExportRequest` / `New-MailboxImportRequest` is not a viable approach for Exchange Online. BitTitan MigrationWiz intra-tenant project is the correct method.

**Alternatives considered:**
- EXO PowerShell PST export/import via Azure Blob Storage — blocked: both cmdlets are on-premises Exchange Server only; they have never existed in Exchange Online. `Get-Command -Noun MailboxExportRequest` returns empty; no workaround exists.
- Third-party PST tools — unnecessary given BitTitan is already licensed and configured.

**Rationale:** Root cause confirmed via Microsoft documentation and community sources. `New-MailboxExportRequest` is documented explicitly as on-premises only. The `Copy-DstSharedMailboxContent.ps1` script was authored before this was confirmed and is retained as a reference but superseded by BitTitan.

---

### D-033 · 2026-04-17 — Script names removed from customer-facing as-built deliverable

**Decision:** All [Provider] `.ps1` script names removed from `m365-asbuilt-tenant-v01.md` and replaced with generic terms ("custom automation", "scripted solution") throughout.

**Alternatives considered:**
- Retain script names in the document — rejected; customer could claim ownership of or access to the scripts based on their inclusion in a handover document.

**Rationale:** [Provider]'s automation scripts are proprietary IP. Including named script files in a customer handover document could create ambiguity about ownership or access rights. Generic references ("custom automation") describe what was done without exposing the tooling. Scripts remain committed to the repo under [Provider]'s control.

---

### D-032 · 2026-04-02 — [Source Tenant] GAL hide and SMTP forward must use on-premises AD PowerShell, not Exchange Online

**Decision:** `Set-SrcGalHideAndForward.ps1` uses `Set-ADUser` with Exchange AD schema attributes (`msExchHideFromAddressLists`, `msExchGenericForwardingAddress`, `deliverAndRedirect`) run from a domain-joined machine, rather than Exchange Online `Set-Mailbox`.

**Alternatives considered:**
- `Set-Mailbox -HiddenFromAddressListsEnabled` via Exchange Online — blocked: returns "The action 'Set-Mailbox' can't be performed on the object because the object is being synchronized from your on-premises organization."

**Rationale:** [Source Tenant] uses AD Connect hybrid sync. Exchange Online rejects direct attribute writes on synced objects — the authoritative source is on-premises Active Directory. Setting Exchange attributes (`msExchHideFromAddressLists`, `msExchGenericForwardingAddress`) directly in AD via `Set-ADUser` on a domain-joined machine achieves the same outcome and replicates to Exchange Online via the next AD Connect delta sync cycle (~30 min). No additional credentials required — uses the operator's current Windows session.

---

### D-031 · 2026-04-01 — Password resets use Auth Methods API; custom passwords cannot be set in this tenant

**Decision:** All admin-initiated password resets in the [Client] tenant must use `POST /users/{id}/authentication/passwordMethods/{id}/resetPassword` (requires `UserAuthenticationMethod.ReadWrite.All`). The operator shares the system-generated temp password with the user, who changes it on first logon.

**Alternatives considered:**
- `PATCH /users/{id}` with `passwordProfile.password` -- blocked: returns 403 `Authorization_RequestDenied` for all callers including Global Admin with `User.ReadWrite.All` + `Directory.ReadWrite.All`. Confirmed via token inspection (scopes present, GA role active, target account has no privileged roles, account enabled with licence).
- MSOnline `Set-MsolUserPassword` -- not available: module not installed; proxy blocks legacy auth endpoint.
- Entra portal custom password -- not available: portal shows no custom password option, confirming tenant-level CA policy enforcement.

**Rationale:** A Conditional Access policy configured in the [Client] tenant blocks the `passwordProfile` PATCH endpoint and enforces system-generated temp passwords with mandatory first-logon change. The Auth Methods API is not blocked by this policy and provides a fully scripted path. `Set-DstUserPassword-Rest.ps1` implements this approach with no module dependency (pure REST, device code auth).

---

### D-030 · 2026-03-31 — Read-only scripts using Get-MgUser in a loop also use browser-based auth (exception to D-027)

**Decision:** `Get-SrcUserEntraAtributes.ps1` (and any future read-only script that calls `Get-MgUser` or other high-level Graph cmdlets in a loop) uses browser-based interactive auth instead of device code flow. `TenantId` is always passed explicitly.

**Alternatives considered:**
- Keep device code flow (`-UseDeviceAuthentication`) as per D-027 — broken: `DeviceCodeCredential` token renewal fails on the first `Get-MgUser` call after initial auth, throwing "Object reference not set to an instance of an object". The script connects successfully but every subsequent API call fails.
- Manual token passing via `-AccessToken` — viable but adds complexity; requires a separate token acquisition step before the main script logic.

**Rationale:** D-027 stated read-only scripts retain device code flow, but testing shows the `DeviceCodeCredential` SDK bug is not limited to write operations via `Invoke-MgGraphRequest` — it also affects `Get-MgUser` and other high-level cmdlets when called in a foreach loop. Browser-based auth handles token renewal correctly in all cases. The rule in D-027 is refined: browser auth is the default for any script that makes repeated Graph calls in a loop, regardless of read/write nature.

---

### D-029 · 2026-03-30 — Keep [SP-Group-2b] slug; no cleanup of manually recreated site

**Decision:** The [Client] Expert User Group site, manually recreated via Teams UI, landed at slug `[SP-Group-2b]` instead of `[SP-Group-2]`. The `2` slug is kept as-is; no deletion and recreation at the clean slug.

**Alternatives considered:**
- Option B: Delete the `[SP-Group-2b]` Teams team (cascades to M365 Group + SharePoint), force-purge from Entra deleted items, purge original URL from SPO recycle bin, recreate via `New-DstTeamSites.ps1` with correct MailNickName -- would recover the clean slug but requires destroying and rebuilding the team, manually recreating 4 channel sites, and re-applying permissions

**Rationale:** End users access the team via the Teams app and never see the URL slug. The `2` suffix has no user-facing impact. Avoiding Option B saves time and eliminates the risk of losing the team configuration and channel structure the day before go-live. Permissions CSV updated to target `[SP-Group-2b]`.

---

### D-028 · 2026-03-30 — Use Invoke-MgGraphRequest (REST) instead of high-level Graph cmdlets for write operations

**Decision:** Scripts that create or modify resources in Entra/Graph (`New-MgUser`, `Get-MgUserDrive`, etc.) use `Invoke-MgGraphRequest` with raw REST calls instead of the high-level cmdlet wrappers.

**Alternatives considered:**
- Keep `New-MgUser` / `Get-MgUserDrive` -- broken: high-level cmdlets are incompatible with the current Graph module's DeviceCodeCredential token renewal; produce "Object reference not set to an instance of an object" on every write call
- Use `-AccessToken` parameter to pass token explicitly -- viable but complex; requires separate token acquisition step

**Rationale:** `Invoke-MgGraphRequest` works reliably with all auth modes (browser and device code). High-level cmdlets in the current Graph SDK version fail to renew tokens when using `DeviceCodeCredential`, rendering write operations non-functional. REST calls also remove the dependency on sub-modules (`Microsoft.Graph.Users`, `Microsoft.Graph.Files`), leaving only `Microsoft.Graph.Authentication`.

---

### D-027 · 2026-03-30 — Write scripts use browser-based auth; read-only scripts use device code flow

**Decision:** Scripts that make write API calls (`Import-DstUsers.ps1`, `Request-DstOneDriveProvisioning_v02.ps1`) use browser-based interactive auth (`Connect-MgGraph` without `-UseDeviceAuthentication`). All read-only scripts retain device code flow (`-UseDeviceAuthentication`).

**Alternatives considered:**
- Device code flow for all scripts -- broken for write scripts: `DeviceCodeCredential` token renewal fails silently after initial auth; `Invoke-MgGraphRequest` POST/GET calls throw on every API call
- Browser auth for all scripts -- works but loses the device code UX preference

**Rationale:** `DeviceCodeCredential` in the current Graph SDK version does not reliably cache refresh tokens for subsequent calls in a loop. Browser-based auth (`InteractiveBrowser` token type) handles token renewal correctly. `-TenantId` is always passed to ensure the sign-in is scoped to the correct tenant regardless of cached sessions. Documented in `CLAUDE.md` as the project standard.

---

### D-026 · 2026-03-28 — SharePoint STS#3 sites deleted and recreated as M365 Group + Teams sites

**Decision:** Delete all 11 [Client] STS#3 SharePoint sites and recreate them as full M365 Group-connected Teams sites using `New-Team` (MicrosoftTeams PowerShell module). Test on [SP-Group-1] first, then roll out to all 11 sites.

**Approach:** `New-DstTeamSites.ps1` per site: delete STS#3 site, purge from recycle bin (releases URL immediately), run `New-Team -MailNickName {slug}` which provisions M365 Group + Teams + SharePoint site at the identical URL. BitTitan connector paths unchanged.

**Alternatives considered:**
- Groupify via PnP PowerShell -- failed: PnP Management Shell auth threading error in [Client] tenant
- Groupify via Microsoft Graph beta endpoint -- failed: `Invoke-MgGraphRequest` token caching bug after `Connect-MgGraph` (Graph SDK submodule version mismatch)

**Rationale:** Delete-and-recreate is simpler and more reliable than groupify. The `New-Team -MailNickName` approach guarantees the same SharePoint site URL, so BitTitan connector paths are unchanged. Prestage re-run takes ~1 day. Permissions script re-runs unchanged.

---

### D-025 · 2026-03-28 — SharePoint sites groupified post-prestage using PnP + Graph ([SP-Group-1] test case)

**Decision:** The 11 [Client] SharePoint sites (created as STS#3, no M365 Group) are converted to full M365 Group-connected Teams sites after each site's BitTitan prestage completes, using `Convert-DstSiteToTeams.ps1`. [SP-Group-1] is the first test case.

**Approach (two phases per site):**
- Phase 1: `Invoke-PnPSiteGroupify` (PnP.PowerShell, PS7) connects the existing STS#3 site to a new M365 Group. Site URL, document library path, and SharePoint group permissions are unchanged.
- Phase 2: `PUT /groups/{id}/team` via Microsoft Graph creates the Teams team. M365 Group owners/members are then added separately for Teams access.

**Alternatives considered:**
- Create sites as M365 Group-connected from the start -- ruled out because BitTitan MigrationWiz does not require group connectivity; STS#3 provides identical document library structure and was simpler to provision.
- SharePoint Admin Center UI -- workable for a single site but not repeatable for 11 sites.

**Rationale:** STS#3 was the right choice for the migration phase. Now that prestage is done and users are ready to start working in Teams, groupify connects the migrated content to Teams without touching BitTitan connector paths or existing SharePoint permissions.

---

### D-024 · 2026-03-27 — SharePoint permissions migration uses two-phase Graph + SPO approach

**Decision:** Source site permissions are re-exported via Microsoft Graph (Phase 1: `Get-SrcStarSitePermissions.ps1`, PS7) then applied to [Client] via SPO cmdlets (Phase 2: `Set-DstSharePointPermissions.ps1`, PS5.1). UPN mapping is done inline (replace `@[client-domain]` → `@[destination-tenant].onmicrosoft.com`) without a separate mapping file.

**Alternatives considered:**
- Single-script approach using SPO cmdlets only — ruled out because SPO cannot resolve Azure AD Group GUIDs (used in M365 Group-connected Teams sites) to individual UPNs; Graph is required for GUID resolution
- Separate UPN mapping CSV file — unnecessary because the alias prefix is identical in both tenants; inline replacement is simpler and eliminates a dependency file

**Rationale:** The existing `Get-SrcSharePointPermissions_v02.ps1` output was missing all 11 [Client] Team sites and could not resolve M365 Group members to UPNs. A targeted Phase 1 re-export against only the 13 in-scope sites via Graph produces per-user UPNs directly in the CSV, making Phase 2 straightforward SPO membership calls. PS7 is required for Phase 1 (Graph module) and PS5.1 is used for Phase 2 (SPO module compatibility).

---

### D-023 · 2026-03-26 — Delivery governance files prefixed with `_` to sort above WBS docs

**Decision:** `_delivery-status.md`, `_delivery-log.md`, and `_acceptance-register.md` are renamed with a `_` prefix so they appear above all WBS delivery documents (`m365-*`, `epm-*`, `azr-*`) in file browsers and directory listings.

**Alternatives considered:**
- Numeric prefix (`00-`, `01-`, `02-`) — explicit ordering but more visually noisy
- Letter prefix (e.g. `a-`) — less conventional, less clear intent

**Rationale:** Underscore prefix is already established in the same folder (`_archive/`), making the convention consistent. These three files are singleton governance files read at session start — they should be immediately visible at the top of the folder without scrolling past delivery docs.

---

### D-022 · 2026-03-26 — Azure validation uses component-based pass/fail rows, not test cases

**Decision:** `azr-validation-migration-v01.md` uses 66 infrastructure component rows (Pass / Pending / Blocker) rather than numbered test cases (TC-NNN) as used in M365 and EPM validation records.

**Alternatives considered:**
- TC-based format matching m365-validation and epm-validation — consistent with other workstreams but inappropriate: Azure infrastructure was already deployed by the [Provider] team; there is no pre-go-live test execution window to document
- No validation document — rejected; component state must be documented for acceptance sign-off and handover

**Rationale:** The Azure workstream is post-deployment documentation, not pre-go-live testing. Component rows (deployed / not yet complete / blocked) accurately reflect the as-built state. TC-based format implies a test execution pass that did not occur. The distinction is noted in the document header.

---

### D-021 · 2026-03-26 — Delivery Optimization profile uses LAN peering with subnet restriction and 25% background cap

**Decision:** `CFG-[Client]-WinUpdate` is configured with: DO Download Mode = HTTP blended with peering behind the same NAT (1); DO Restrict Peer Selection By = Subnet mask (1); DO Percentage Max Background Bandwidth = 25%; DO Allow VPN Peer Caching = Disabled; DO Min Battery Percentage Allowed To Upload = 40%. All other settings left not configured.

**Alternatives considered:**
- Group mode (DO Download Mode = 2) — requires on-prem AD or explicit Group ID; not applicable to a cloud-only tenant
- Business hours bandwidth throttling — considered but the 25% background percentage cap is sufficient at this org size
- Absolute KB/s bandwidth limits — percentage-based is more portable across varying link speeds

**Rationale:** LAN mode with subnet restriction is right-sized for a single-site 60-70 user org with no Microsoft Connected Cache server. The 25% background cap protects the business internet link during business hours without an additional business-hours schedule. VPN peer caching disabled to prevent P2P traffic routing through the Always-On Azure VPN tunnel. Battery floor protects laptops. Terminology verified against current Microsoft Learn documentation (UI labels changed from "LAN" / "Subnet" shorthand).

---

### D-020 · 2026-03-26 — Most Intune profiles assigned to All Devices built-in virtual group, not GRP-[Client]-AutopilotDevices

**Decision:** The majority of Intune profiles are assigned to the `All Devices` built-in virtual group. Exceptions: `CFG-[Client]-OneDrive` and `CFG-[Client]-VPN-AzureGateway` → `All Users`; `SEC-[Client]-BitLocker`, `SEC-[Client]-Firewall`, `CFG-[Client]-DeviceRestrict`, `CFG-[Client]-WiFiCert` → `GRP-[Client]-AutopilotDevices`; `UPD-[Client]-Standard` → `GRP-[Client]-AutopilotDevices` (exclude `GRP-[Client]-PilotDevices`); `UPD-[Client]-Pilot` → `GRP-[Client]-PilotDevices` only.

**Alternatives considered:**
- All profiles to `GRP-[Client]-AutopilotDevices` (original placeholder) — requires all devices to be group members before policies apply; less flexible
- All profiles to `All Devices` — simpler, but not appropriate for update rings (which need split pilot/standard targeting) or device-scoped security policies where `GRP-[Client]-AutopilotDevices` membership acts as an additional gate

**Rationale:** `All Devices` is the correct default for most configuration and security policies in a cloud-only tenant of this size — every enrolled device should receive the baseline, AV, ASR, EDR, and core configuration profiles regardless of group membership. User-targeted profiles (OneDrive, VPN) go to `All Users` since they deliver per-user settings. Update rings retain explicit group targeting to enable the pilot/standard split. Firewall and BitLocker retain `GRP-[Client]-AutopilotDevices` targeting as a conservative gate while these are confirmed stable.

---

### D-019 · 2026-03-25 — WHfB configured via Account protection profile, not standalone WHfB profile type

**Decision:** `SEC-[Client]-WHfB` is created as a second Account protection profile alongside `SEC-[Client]-AccountProtect`, not as a standalone "Windows Hello for Business" profile.

**Alternatives considered:**
- Use the standalone Windows Hello for Business profile type (not available — removed)
- Add WHfB settings into the existing `SEC-[Client]-AccountProtect` profile (would require editing an already-applied policy)

**Rationale:** Microsoft removed the standalone WHfB profile type from Intune as of July 2024. WHfB settings are now exposed within the Account protection profile template. Creating a second Account protection profile containing only WHfB settings is valid and keeps concerns separated — Credential Guard in `SEC-[Client]-AccountProtect`, WHfB in `SEC-[Client]-WHfB`. Intune merges both on the device.

---

### D-018 · 2026-03-25 — BitLocker silent encryption requires two specific settings together

**Decision:** To enable silent BitLocker encryption (no user-visible popup), both `Allow Warning For Other Disk Encryption = Block` and `Allow Standard User Encryption = Allow` are required in `SEC-[Client]-BitLocker`.

**Alternatives considered:**
- Configure only `Allow Warning For Other Disk Encryption = Block` (insufficient — encryption still prompts for elevation on Entra-joined devices)
- Leave at defaults (causes the popup notification that prompted the issue)

**Rationale:** `Allow Warning For Other Disk Encryption = Block` suppresses the notification and triggers silent encryption. `Allow Standard User Encryption = Allow` is the companion setting that allows the encryption process to complete without an admin elevation prompt on cloud-only Entra-joined devices. Both are required together; either alone is insufficient.

---

### D-017 · 2026-03-25 — MX cutover confirmed as 31 March 2026, not 24 March

**Decision:** MX DNS cutover will occur on 31 March 2026 (go-live day), not at the start of a rollout week beginning 24 March as originally planned. Delta passes are to be completed in the preceding days (26--30 March).

**Alternatives considered:**
- Begin rollout week on 24 March with progressive per-batch migrations; MX switch on 31 March with 5 days of parallel operation in between
- Maintain original 24 March rollout start date

**Rationale:** Client informed [Provider] on 2026-03-25 (6 days before go-live) that TTL reduction and domain release were being actioned this weekend, making a 24 March MX switch impossible. 31 March is the fixed go-live date. All delta passes must complete in the window 26--30 March; cutover and MX switch occur on go-live day itself. One week of post-cutover support confirmed by client. Client will also provide change champions to support users through the transition.

---

### D-016 · 2026-03-25 — Defer Operations1 and Operations1 [State-1] rather than blocking pre-stage sign-off

**Decision:** Operations1 and Operations1 [State-1] shared mailboxes are formally deferred -- they will be initialised in a separate MigrationWiz batch at a later date. The remaining 21/23 mailboxes are treated as pre-stage complete for planning purposes.

**Alternatives considered:**
- Continue blocking pre-stage sign-off until all 23 are complete
- Apply additional support options (`InitializationTimeout=4`) immediately and retry

**Rationale:** These two mailboxes have only 22 folders each and are not expected to benefit significantly from the EWS timeout fix that resolved Location1 North/South. Both are low-volume operational mailboxes with no evidence of content that is time-critical before cutover. Holding the entire pre-stage milestone for 2 low-risk mailboxes is disproportionate given the 6-day go-live countdown. BitTitan support case provides a parallel resolution path.

---

### D-015 · 2026-03-25 — Apply ExtendedEwsTimeout=1 per-mailbox, not project-wide

**Decision:** The MigrationWiz support option `ExtendedEwsTimeout=1` was applied at the individual mailbox level (not the project level) to the 4 failing shared mailboxes.

**Alternatives considered:**
- Apply at project level (Edit Project -> Advanced Options) -- simpler, one change
- Apply per-mailbox via individual item Advanced Options

**Rationale:** The 19 successfully pre-staged shared mailboxes and all user mailboxes are in the same project. Applying `ExtendedEwsTimeout=1` project-wide could slow any future retry or delta pass for those already-completed mailboxes. Per-mailbox application isolates the change to only the 4 items that need it and avoids unintended side effects on completed migrations.

---

### D-014 · 2026-03-24 — Split combined mailbox runbook into separate user and shared mailbox runbooks

**Decision:** `m365-runbook-bittitan-mailbox-prestage-v07.md` (which covered both user and shared mailbox migration in Parts 1–10 and Part 11 respectively) was split into two new v01 runbooks: `m365-runbook-bittitan-mailbox-user-v01.md` and `m365-runbook-bittitan-mailbox-shared-v01.md`. The shared mailbox runbook references the user runbook for auth/project setup (Parts 1–5) rather than duplicating that content.

**Alternatives considered:**
- Keep combined runbook — single document, no cross-referencing required
- Split but duplicate auth/project setup in both documents

**Rationale:** Problems encountered during pre-stage are fundamentally different between user and shared mailboxes (e.g. shared mailboxes require destination creation, different licence slot considerations, delegated permission re-application pipeline). A combined document obscures this distinction and makes it harder to use as a field reference. Shared mailboxes also have 4 outstanding issues still under investigation — a separate document allows that workstream to be tracked and updated independently without noise from the user mailbox section. Duplicating Parts 1–5 was rejected because those sections are identical and any credential update would need to be made in two places.

---

### D-013 · 2026-03-24 — Name superseded-versions folder `_archive/` not `_obsolete/`

**Decision:** The folder for superseded vault documents is named `wako-vault/_archive/`.

**Alternatives considered:**
- `_obsolete/` — already used at repo root; carries a negative/dismissive connotation
- `_archive/` — neutral, industry-standard, sorts to top of file explorer via underscore prefix

**Rationale:** `_archive/` conveys intentional retention for audit/history rather than "this is garbage". The underscore prefix ensures it sorts above workstream folders in Obsidian and Explorer. Consistent with the repo-root `_obsolete/` convention but with a better name.

---

### D-012 · 2026-03-24 — Adopt `{wbs}-{doctype}-{topic}-v{N}.md` vault naming convention

**Decision:** All `wako-vault/` documents follow the pattern `{wbs}-{doctype}-{topic}-v{N}.md`. WBS codes: `m365`, `epm`, `az`, `prj`. Version suffix always present. Documented in `wako-vault/naming-convention.md`.

**Alternatives considered:**
- Option A: `{wbs}-{doctype}-{topic}.md` — no version in filename; shortest names; loses explicit version signal
- Option B: `{wbs}_{doctype}-{topic}.md` — underscore between workstream and content; closer to existing `ww_`/`zz_` pattern but mixed separator discipline required
- Option C (chosen): `{wbs}-{doctype}-{topic}-v{N}.md` — fully hyphen-separated; version always explicit

**Rationale:** Version always visible in the filename without opening the document. Every filename encodes workstream, document type, subject, and revision — sufficient to identify the document from a directory listing alone. The extra `-vN` overhead is acceptable given the vault is a long-lived reference store.

---

### D-011 · 2026-03-24 — Rename master runbook to yy_[client]-master-runbook.md

**Decision:** The master operational runbook was renamed from `yy_[client]-scafolds-migration-runbook.md` to `yy_[client]-master-runbook.md`.

**Alternatives considered:**
- Keep the old name with typo — rejected; typo inconsistent with project naming
- Rename to `yy_[client]-migration-runbook.md` — just fix typo, no other change
- Rename to `yy_[client]-master-runbook.md` — fix typo, align convention, signal all-workstream scope

**Rationale:** "Master" explicitly signals that this is the single runbook covering all workstreams (vs. the workstream-specific procedures like `bittitan-prestage-setup-v07.md`). Dropping `-migration-` reduces redundancy (every file in this vault relates to migration). Name now matches the `yy_[client]-device-intune-asbuilt.md` convention (no hyphen between star/scaffolds).

---

### D-010 · 2026-03-24 — Split project_log.md into RAID-only + _session-log.md + artefact_index.md

**Decision:** `project_log.md` was restructured to contain RAID tables only. A new `_session-log.md` holds the detailed session diary (previously split across `project_log.md` and `project-progress.md`). A new `artefact_index.md` holds the one-line script and document inventory (previously the Document Index in `project-progress.md`). `project-progress.md` was deprecated and retained read-only.

**Alternatives considered:**
- Keep everything in `project_log.md` — RAID tables + session diary in one file (original structure)
- Merge all narrative into `project-progress.md` and keep `_project/` as RAID-only from the start
- Single "everything" document (no split)

**Rationale:** RAID tables and session narrative have different audiences, growth patterns, and update cadences. RAID rows are bounded (they resolve and close); session entries grow monotonically. A combined file grows unbounded and conflates a management health view with an engineering diary. Separate files allow each to be read and updated independently. The Document Index belongs with governance artefacts (in `_project/`) rather than buried inside an engineering diary.

---

### D-009 · 2026-03-19 — SharePoint migration confirmed as add-on workstream outside original SOW

**Decision:** SharePoint site content migration is included in the engagement as a separately agreed add-on scope item. 11 Team sites are in scope; Communication sites are deferred.

**Alternatives considered:**
- Exclude SharePoint entirely — original SOW scope did not include document library migration
- Migrate all SharePoint sites including Communication sites

**Rationale:** Client required SharePoint content migration after SOW was signed. Scope was separately agreed with [Provider]. Communication sites deferred due to complexity and time constraints. The add-on is tracked as a distinct workstream (WBS 2.6) with its own licensing requirement (Shared Document licences).

---

### D-008 · 2026-03-17 — BitTitan OneDrive endpoints use delegated PKCE auth, not Entra app registrations

**Decision:** BitTitan OneDrive source and destination endpoints are configured using delegated permissions (Tenant ID + admin consent button). No Entra app registrations were created for OneDrive migration. Entra apps erroneously created following the v01 procedure were deleted.

**Alternatives considered:**
- Entra app registrations with `Sites.FullControl.All` and Graph permissions — this was the v01 procedure approach, which turned out to be inapplicable
- Application permissions model using a service account UPN + Tenant ID (no Entra app registration, but requires a dedicated migration service account)

**Rationale:** BitTitan's OneDrive endpoint UI does not expose an AppID + Client Secret field. The two available options are delegated PKCE (BitTitan's own registered app; admin consents once) or application permissions (service account). Delegated was chosen: no long-lived secret to rotate, no service account lifecycle risk, simpler setup. The v01 procedure's Entra app registration steps were superseded and documented in Annex A of `bittitan-onedrive-prestage-v02.md`.

---

### D-007 · 2026-03-16 — BitTitan mailbox auth uses Entra app registration + OAuth; no ApplicationImpersonation

**Decision:** BitTitan mailbox source and destination endpoints authenticate via API-only OAuth (Entra app registration — AppID + TenantID + Client Secret). No dedicated migration service account is used. ApplicationImpersonation is not configured.

**Alternatives considered:**
- ApplicationImpersonation role assigned to a dedicated service account — the pre-2025 standard approach
- Global Admin credentials directly in BitTitan endpoint configuration

**Rationale:** Microsoft deprecated the ApplicationImpersonation management role in February 2025; it can no longer be assigned in new tenants. API-only OAuth is the current Microsoft-recommended replacement: no MFA exclusions required, no service account to manage, blast radius separation between source app ([Source Tenant]) and destination app ([Client]). Client secrets expire 2026-12-09; calendar reminder set.

---

### D-006 · 2026-03-12 — Autopilot hardware hash collection runs under SYSTEM context

**Decision:** The Autopilot hardware hash collection script (`Get-SrcDeviceHash.ps1`) is deployed via Intune as a device script running under the SYSTEM account, not under the logged-in user.

**Alternatives considered:**
- Run as logged-in user
- Run as a local admin account via scheduled task

**Rationale:** The MDM WMI bridge class `MDM_DevDetail_Ext01` — the only reliable source for the Autopilot hardware hash — returns data exclusively when queried under the SYSTEM account. Under any user context, including local administrator, the WMI query returns empty results. SYSTEM context is not a preference; it is a hard technical requirement.

---

### D-005 · 2026-03-09 — Two-phase migration model (Pilot + Rollout) adopted

**Decision:** Migration is structured as two phases: Pilot (5-10 users, week of 2026-03-17) and Rollout (~55-65 remaining users, week of 2026-03-24). MX DNS cutover occurs on Day 1 of Rollout; a [Source Tenant] forward rule covers unmigrated users through the week.

**Alternatives considered:**
- Original three-wave model: Pilot / Wave 1 / Wave 2 with 4-day gaps between waves

**Rationale:** Three waves added operational complexity (three separate cutover events, three BitTitan delta pass windows) without meaningfully reducing risk at the ~60-70 user scale. Two phases retain a small controlled Pilot gate before committing the full user base, while compressing the timeline to fit within the fixed 31 Mar go-live. The forward rule on [Source Tenant] eliminates the need for a clean wave boundary within Rollout week.

---

### D-004 · 2026-03-07 — SMS MFA selected over Microsoft Authenticator app

**Decision:** MFA for all [Client] users is configured as SMS (primary) + Voice (fallback). Microsoft Authenticator app is not used.

**Alternatives considered:**
- Microsoft Authenticator app push notifications (TOTP or passwordless)
- Third-party TOTP apps (Google Authenticator, Authy)

**Rationale:** Users are undergoing a full device transition — corporate devices are wiped via Autopilot and returned to a clean state. During the transition window, a user's only enrolled MFA device may be the very device being reset. Microsoft Authenticator requires an enrolled device to approve sign-ins; if that device is mid-reset, the user is locked out. SMS works on any mobile phone number regardless of device state and requires no app installation. The Registration Campaign (zero-snooze) ensures every user registers before first sign-in.

---

### D-003 · 2026-03-02 — Hard gate: per-user OneDrive 100% validated before device reset authorised

**Decision:** No device reset (Autopilot OOBE) may proceed for any user until their OneDrive migration has been individually validated at >= 95% completion and explicitly signed off. There are no batch approvals and no exceptions.

**Alternatives considered:**
- Batch validation: validate a random sample of users, then proceed for the rest
- Trust BitTitan's reported completion status without independent per-user verification

**Rationale:** Autopilot full reset is irreversible. Once a device is wiped, any local data not in OneDrive is permanently gone. A single undetected migration failure or unmigrated folder before reset results in unrecoverable data loss. The hard gate is the only protection against this. Written per-user sign-off additionally creates an audit trail and ensures the user explicitly accepts responsibility for any local data they have not placed in OneDrive.

---

### D-002 · 2026-03-02 — OneDrive for Business is the sole data preservation path; local device data not preserved

**Decision:** Only data already resident in a user's [Source Tenant] OneDrive for Business account will be carried forward to [Client]. Local device data (Desktop, Documents, Downloads, or any folder not synced to OneDrive) is permanently lost at Autopilot reset. KFM (Known Folder Move) is deferred and out of scope.

**Alternatives considered:**
- Manual per-device data backup before reset (USB drive, network share, local NAS)
- Enabling KFM to redirect Desktop/Documents to OneDrive before migration begins

**Rationale:** Direct consequence of D-001 (Autopilot full reset selected). The client explicitly accepted this condition. KFM was considered but deferred — it requires configuration lead time and there is insufficient time within the engagement window. Manual backup was rejected as operationally complex and inconsistent at 60-70 user scale with no guaranteed completion. Users are responsible for ensuring their data is in [Source Tenant] OneDrive before their reset is authorised; this is captured in the per-user written acknowledgement required by D-003.

---

### D-001 · 2026-03-02 — Windows Autopilot (full OOBE reset) selected over Manual Disjoin/Rejoin

**Decision:** The device migration method is Windows Autopilot with full OOBE reset. The original design (Manual Disjoin/Rejoin) was replaced.

**Alternatives considered:**
- Manual Disjoin/Rejoin: device leaves [Source Tenant] Entra domain, enters a Workgroup transitional state, then joins [Client] Entra. Local user data preserved. No wipe.

**Rationale:** The client explicitly required that local device data not be preserved. Manual Disjoin/Rejoin preserves local data and leaves residual [Source Tenant] configuration, profiles, and cached credentials on the device. A 55-dimension method comparison was produced (`ww_[client]-device-design-disjoin.md`). Autopilot was selected because: it guarantees a clean device state with no legacy artefacts; it delivers a fully Intune-managed device from day one; and it is the method that most directly satisfies the client's requirement. The trade-off is higher pre-migration effort (hash collection, Intune configuration) and the requirement for OneDrive migration to be complete before reset — both accepted.
