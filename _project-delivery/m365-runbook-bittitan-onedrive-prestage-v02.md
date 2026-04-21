# BitTitan MigrationWiz Runbook — OneDrive Pre-Stage

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | OneDrive for Business pre-stage — bulk copy of ~63 user OneDrive accounts from [Source Tenant] to [Client]; no device reset or domain release |
| **Source tenant** | [Source Tenant] (`[client-domain]`) |
| **Destination tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Status** | Completed ✅ — pre-stage 2026-03-24; delta passes completed at cutover 2026-03-31 |
| **Go-live status** | Completed 31 March 2026 |
| **Related docs** | [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) · [`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md) · [`m365-runbook-bittitan-sharepoint-prestage-v02.md`](m365-runbook-bittitan-sharepoint-prestage-v02.md) |
| **Last updated** | 2026-04-09 |

> ✅ **Completed — all users in scope** *(pre-stage 2026-03-24; delta passes at cutover 2026-03-31)*
> All user OneDrive accounts completed. BitTitan was unreliable throughout — mopup passes required (M7).
>
> **Post go-live note on hard gate (D08):** The per-user OneDrive validation gate was not enforced in production. Written acknowledgements were not collected before device resets proceeded. This is a process deviation — see EPM D08.

> **Changes from v02 (2026-03-18):**
> Annex B added: lessons learned from the first pre-stage attempt on 2026-03-18 (source site locks, account enablement order, destination access model, visual readiness check). New Part 3 added: Prepare Source OneDrive Sites -- unlock [Source Tenant] sites and pre-add BitTitan admin before running any migration pass. New Part 1.0 added: enable [Client] user accounts before requesting OneDrive provisioning. Prerequisites checklist updated with rows 7-9. Part 8 updated with pre-flight check note.

> **Changes from v01:**
> Annex A added (end of document). Parts 2-3 (Entra app registration steps) are superseded by the delegated permissions model actually used in practice -- see Annex A for the full explanation, correction, and security considerations. All other parts (1, 4-10) are unchanged and remain valid.

> **What this procedure covers:**
> Setting up a separate BitTitan MigrationWiz project for OneDrive for Business and running the first pre-stage pass. The goal is to bulk-copy each user's OneDrive content from the [Source Tenant] source tenant into the new [Client] tenant. At the end of this procedure, source OneDrives remain live and unchanged -- no user impact.
>
> **What this procedure does NOT cover:**
> Device resets, domain release, mailbox migration, SharePoint team sites, shared drives, or the delta pass at cutover. Those are covered in separate runbooks.

> **What the pre-stage pass migrates:**
> **All files and folders in each user's OneDrive for Business.** No date filter is applied -- the full OneDrive contents are copied. Sharing links are **not** migrated; only direct-access permissions (files shared directly with named users or groups) are carried across.

> **Critical dependency -- hard gate:**
> OneDrive migration completeness is a hard gate before any device reset is authorised. A device reset without a confirmed OneDrive migration means irrecoverable data loss. No exceptions.

---

## Important: This Is a Different Migration Type to Mailbox

> **A separate BitTitan project is required.**
> The mailbox migration uses Exchange Web Services (EWS) and Exchange-specific API permissions. OneDrive migration uses a different endpoint type and a different authentication model. The existing mailbox endpoints cannot be reused for OneDrive.

> **Note on app registrations (v01 correction):**
> v01 of this document described creating Entra app registrations with SharePoint/Graph permissions (Sites.FullControl.All etc.) and entering AppID + Client Secret into BitTitan. This model applies to Exchange/mailbox endpoints -- it does **not** apply to the current BitTitan OneDrive/SharePoint endpoint UI. The OneDrive endpoint dialog does not expose AppID or Client Secret fields. See Annex A for the full explanation and the authentication model actually used.

> **No EWS check required.**
> EWS is Exchange-specific. OneDrive migration does not use EWS -- skip straight to Part 1.

---

## Prerequisites Checklist

Before starting, confirm the following are in place:

| # | Item | Owner | Status |
|---|------|-------|--------|
| 1 | BitTitan account provisioned and licensed (~70 seats, shared with mailbox project) | [Provider] | Confirmed |
| 2 | Global Admin access to [Source Tenant] M365 tenant | [Provider] | Confirmed |
| 3 | Global Admin access to [Client] M365 tenant | [Provider] | Confirmed |
| 4 | All ~63 users licensed with M365 Business Premium in [Client] (OneDrive included in licence) | [Provider] | Confirmed |
| 5 | OneDrive for Business provisioned for all destination users | [Provider] | Verify -- see Part 1 |
| 6 | User mapping CSV ready (source UPN -> destination UPN) | [Provider] | To be generated -- same CSV used for mailbox migration |
| 7 | All [Client] user accounts enabled in Entra (AccountEnabled = true) before OneDrive provisioning is requested | [Provider] | Required -- disabled accounts do not produce usable OneDrive sites; see Part 1.0 |
| 8 | All [Source Tenant] source OneDrive sites verified in Unlock state | [Provider] | Required -- locked sites (NoAdditions/ReadOnly) block BitTitan with a 403 error; see Part 3 |
| 9 | BitTitan delegated admin (`admin2-adm@[SOURCE-TENANT-DOMAIN]`) pre-added as Site Collection Admin on all source OneDrive sites | [Provider] | Required -- prevents BitTitan from failing mid-migration when it attempts to add itself; see Part 3 |

> **User mapping CSV:** The same source -> destination UPN mapping CSV generated for the mailbox migration can be reused here. The CSV format is identical: `SourceEmail, DestinationEmail`. Each row maps one user's [Source Tenant] OneDrive to their [Client] OneDrive by UPN.

---

## Part 1 -- Verify OneDrive Provisioning in Destination Tenant

OneDrive for Business is provisioned automatically when a user first signs in to the destination tenant, or can be pre-provisioned via PowerShell. **Migration will fail for any user whose OneDrive has not been provisioned.** Verify before proceeding.

> **Important -- use Windows PowerShell 5.1, not PS7:**
> The `Microsoft.Online.SharePoint.PowerShell` module only works in Windows PowerShell 5.1 (`powershell.exe`). All scripts in this section must be run with `powershell.exe -ExecutionPolicy Bypass`, not `pwsh`. The SharePoint admin portal (`https://[destination-tenant]-admin.sharepoint.com`) must also have been opened at least once in a browser by a Global Admin before the SPO module can connect -- SharePoint Online admin is not pre-activated on a brand-new tenant until first visited.

Three scripts handle this step. All read from `src\input\dst-users-import_v02.csv` and write output CSVs to `output\<timestamp>\`.

### 1.0 Enable [Client] User Accounts First

> **This step must be completed before requesting OneDrive provisioning.**
> Users are imported with `AccountEnabled = FALSE` as a security measure. Requesting OneDrive provisioning against a disabled account may succeed as a queued request, but the site will not become fully usable (storage details visible, writable by BitTitan) until the account is enabled. Enable all accounts first, then proceed to 1.1.

```
pwsh -ExecutionPolicy Bypass -File .\src\Set-DstUsersAccountEnabled.ps1
```

Output: `output\<timestamp>\dst-users-account-enabled-<timestamp>.csv`
Columns: `DisplayName`, `UserPrincipalName`, `PreviousState`, `Action` (Enabled / AlreadyEnabled / Error), `Error`

> Requires PowerShell 7 (`pwsh`) and the `Microsoft.Graph` module. Authenticates interactively as a [Client] Global Admin or User Administrator.

> Completed 2026-03-18: bulk enablement of remaining users after user was enabled manually. Re-run is safe (already-enabled accounts are skipped).

### 1.1 Pre-Provision OneDrive for All Users

Runs `Request-SPOPersonalSite` for each user -- triggers SharePoint Online to create each user's OneDrive site. The cmdlet is idempotent; re-running it against already-provisioned users has no effect.

```
powershell.exe -ExecutionPolicy Bypass -File .\src\Request-DstOneDriveProvisioning.ps1
```

Output: `output\<timestamp>\onedrive-provisioning-request-<timestamp>.csv`
Columns: `UserPrincipalName`, `DisplayName`, `Status` (Requested / Failed), `ErrorMessage`

> First run 2026-03-17: 66/66 users, 0 failures -- but sites were not usable because accounts were still disabled at the time. Re-run 2026-03-18: 66/66 users after accounts were enabled; sites began provisioning and becoming usable from this point.

> Allow up to 24 hours for all OneDrive sites to fully provision, though most sites appear within minutes on a small tenant.

### 1.2 Verify Provisioning Status for All Users

Checks each user's expected OneDrive URL and reports whether the site is active. Run this after waiting for provisioning and repeat until all users show `Provisioned`.

```
powershell.exe -ExecutionPolicy Bypass -File .\src\Get-DstOneDriveProvisioningStatus.ps1
```

Output: `output\<timestamp>\onedrive-provisioning-status-<timestamp>.csv`
Columns: `UserPrincipalName`, `DisplayName`, `OneDriveUrl`, `Status` (Provisioned / NotProvisioned / Error), `StorageQuotaMB`, `ErrorMessage`

> **Gate:** All users must show `Provisioned` before configuring the BitTitan project in Parts 4-5. Keep the status CSV as evidence.

---

## Parts 2-3 -- Entra App Registration (SUPERSEDED -- See Annex A)

> **These steps do not apply to the current BitTitan OneDrive endpoint UI.**
> The BitTitan OneDrive/SharePoint endpoint dialog does not expose AppID or Client Secret fields.
> The delegated permissions model was used instead. See Annex A for the full explanation.
>
> Any Entra app registrations created following v01 (`MigrationWiz -- [Source Tenant] OneDrive Source`,
> `MigrationWiz -- [Client] OneDrive Destination`) are not usable in BitTitan and may be deleted.

---

## Part 3 -- Prepare Source OneDrive Sites ([Source Tenant])

> **This step is required before running any BitTitan migration pass.**
> If skipped, BitTitan will fail on source credential check with a 403 error and/or fail to add itself as site admin. See Annex B.1 for the full explanation.

Personal OneDrive sites in the [Source Tenant] tenant can be in a locked state (NoAdditions, ReadOnly, or NoAccess). This happens when the associated [Source Tenant] account is disabled, has been soft-deleted, or has a compliance hold. SharePoint Online automatically locks personal sites in these conditions. A locked source site blocks BitTitan from adding its admin account, which cascades into a 403 credential check failure.

Two scripts handle this step. Both use the Windows PowerShell 5.1 SPO module and the status CSV produced by the first script. Run from the `src\` directory.

### 3.1 Check Lock State of All Source OneDrive Sites

```
powershell.exe -ExecutionPolicy Bypass -File .\Get-SrcOneDriveSiteStatus.ps1
```

Reads `input\[client]-users-inscope2.csv`, derives each user's [Source Tenant] OneDrive URL, and calls `Get-SPOSite` to retrieve `LockState`, `StorageUsageMB`, and `LastContentModifiedDate`.

Output: `output\<timestamp>\[source-tenant]-onedrive-site-status-<timestamp>.csv`
Columns: `DisplayName`, `UserPrincipalName`, `SiteUrl`, `LockState`, `StorageUsageMB`, `LastContentModifiedDate`, `Status`, `Error`

LockState values: `Unlock` (healthy), `NoAdditions` (write-blocked), `ReadOnly`, `NoAccess` (fully locked).

> **Note:** `Get-SPOSite.LockState` may report `Unlock` for a site that is effectively in `NoAdditions` state. The unlock script in step 3.2 always force-calls `Set-SPOSite -LockState Unlock` on every site as a safe, idempotent measure -- do not skip step 3.2 even if all sites appear to show `Unlock`.

### 3.2 Unlock All Source Sites and Pre-Add BitTitan Admin

```
powershell.exe -ExecutionPolicy Bypass -File .\Set-SrcOneDriveUnlock.ps1 `
    -StatusCsv ".\output\<timestamp>\[source-tenant]-onedrive-site-status-<timestamp>.csv" `
    -AdminLoginName "admin2-adm@[SOURCE-TENANT-DOMAIN]"
```

For each site in the status CSV, this script:
1. Calls `Set-SPOSite -LockState Unlock` (on every site, regardless of reported lock state)
2. Calls `Set-SPOUser -IsSiteCollectionAdmin $true` to add `admin2-adm` as Site Collection Admin

Pre-adding the admin prevents BitTitan from needing to add itself mid-migration (which requires an unlocked site). This is the same account used for the [Source Tenant] source endpoint delegated consent.

Output: `output\<timestamp>\[source-tenant]-onedrive-unlock-<timestamp>.csv`
Columns: `DisplayName`, `UserPrincipalName`, `SiteUrl`, `PreviousLockState`, `UnlockAction`, `AdminAction`, `Error`

> **Destination not required:** The equivalent step is NOT needed for the [Client] destination. The GA account that consented the destination endpoint (`admin2@[destination-tenant].onmicrosoft.com`) has implicit admin access to all personal OneDrive sites in the [Client] tenant via the Global Admin role. No per-site assignment is needed.

> Completed 2026-03-18: all 66 source sites unlocked and `admin2-adm` added as Site Collection Admin.

---

## Part 4 -- Create the BitTitan Project

### 4.1 Log In to BitTitan

1. Open a browser and go to: `https://app.bittitan.com`
2. Sign in with your BitTitan account credentials.
3. You will land on the **MigrationWiz Dashboard**.

### 4.2 Create a New Document Migration Project

1. Click **+ New Project** (or **Create Project**).
2. Select **Document** as the project type (this is BitTitan's project type for OneDrive for Business -- do not select Mailbox).
3. Give the project a clear name:
   - `[Client] -- OneDrive Pre-Stage 1 -- Mar 2026`
4. You will be prompted to configure Source and Destination endpoints. Proceed to Part 5.

---

## Part 5 -- Configure Endpoints

The OneDrive endpoint dialog presents two authentication options. Delegated permissions (PKCE consent) was used for this project. See Annex A for the full explanation of both options.

### 5.1 Configure the Source Endpoint ([Source Tenant])

1. Under **Source**, click **Add Endpoint** (or select an existing one).
2. Select endpoint type: **Microsoft 365 -- OneDrive for Business** (not Exchange Online).
3. Fill in:
   - **Endpoint name:** `[Source Tenant] -- OneDrive Source`
4. Select **Use delegated permissions**.
5. Enter the **Tenant ID:** 
6. Click the consent button -- a browser window will open. Sign in as the **[Source Tenant] Global Admin** and approve the consent request.
7. Click **Save** then **Test Endpoint**.

### 5.2 Configure the Destination Endpoint ([Client])

1. Under **Destination**, click **Add Endpoint**.
2. Select: **Microsoft 365 -- OneDrive for Business**.
3. Fill in:
   - **Endpoint name:** `[Client] -- OneDrive Destination`
4. Select **Use delegated permissions**.
5. Enter the **Tenant ID:** 
6. Click the consent button -- sign in as the **[Client] Global Admin** and approve.
7. Click **Save** then **Test Endpoint**.

> Both endpoints configured and tested 2026-03-17.

---

## Part 6 -- Add OneDrive Users

**Scope:** Individual user OneDrive accounts only. This procedure does not cover SharePoint team sites, shared libraries, or group storage -- those are out of scope for this engagement.

### 6.1 Add a Test User Manually (Do This First)

Before bulk-importing all users, test with a single low-risk pilot user (ideally IT staff):

1. Inside the project, click **+ Add** or **Add User**.
2. Enter:
   - **Source email:** `firstname.lastname@[client-domain]` (the user's current UPN in the [Source Tenant] tenant)
   - **Destination email:** `firstname.lastname@[destination-tenant].onmicrosoft.com` (the matching account in the new tenant)
3. Click **Save**.

> BitTitan maps each user's OneDrive by their UPN -- the email field here identifies the OneDrive owner, not a mailbox. The same UPN format applies.

### 6.2 Bulk Import All Users via CSV

Once the test user is validated, import all remaining users:

1. Prepare a CSV file with the following format:

   ```
   SourceEmail,DestinationEmail
   adam.smith@[client-domain],adam.smith@[destination-tenant].onmicrosoft.com
   jane.doe@[client-domain],jane.doe@[destination-tenant].onmicrosoft.com
   ```

   > The same user mapping CSV used for the mailbox project can be reused here -- same format, same columns.

2. In the project, click **Import** (or **Add -> Import from CSV**).
3. Upload the CSV and review the preview.
4. Click **Import**.

All users should appear in the project list with status **Not Started**.

---

## Part 7 -- Configure Pre-Stage Migration Settings

### 7.1 What the Pre-Stage Pass Migrates

| Item type | Pre-Stage pass | Delta pass at cutover |
|-----------|---------------|-----------------------|
| Files and folders | Yes (full copy) | Yes (incremental -- new and changed only) |
| Direct-access permissions (named users/groups) | Yes | Yes |
| Sharing links | No | No -- sharing links are never migrated |
| External shares | No | No |
| File version history | Optional (configure below) | Same as pre-stage |

> **Sharing links caveat:** Files shared via a link (anyone-with-the-link or specific-link) will have no sharing link in the destination OneDrive after migration. Only direct-access permissions (where a specific named user or group was added to the file/folder) are migrated. Users who rely on sharing links will need to recreate them in the destination. Communicate this to end users before cutover.

### 7.2 Configure Project Settings

1. Inside the project, open **Settings** (gear icon or Edit Project).
2. Confirm the following:

| Setting | Value | Notes |
|---------|-------|-------|
| Source endpoint | [Source Tenant] -- OneDrive Source | Configured in Part 5 |
| Destination endpoint | [Client] -- OneDrive Destination | Configured in Part 5 |
| Migrate file versions | No (recommended for pre-stage) | Versions significantly increase migration time and volume; can be enabled for the delta pass if required |
| Migrate permissions | Yes | Migrates direct-access ACLs; sharing links are not migrated regardless of this setting |
| Max file size | 250 GB | SharePoint Online limit; leave at default |
| Date range filter | None (leave blank) | Migrate all OneDrive content -- no date filtering for OneDrive pre-stage |

3. Save settings.

---

## Part 8 -- Run the Pre-Stage Migration
*✅ Completed — all users in scope pre-staged 2026-03-24*

### 8.0 Pre-Flight Check Before First Migration Run

Before starting migration for any user, confirm:

| Check | How to verify |
|-------|--------------|
| Source site unlocked and admin added | Part 3 completed; check `[source-tenant]-onedrive-unlock-<timestamp>.csv` -- UnlockAction and AdminAction both not `Failed` |
| Destination site provisioned | Part 1 completed; user shows "Storage used: 0 MB of 1024 GB" in M365 admin portal under Users -> user -> OneDrive tab |
| Destination site showing storage details (not "can't show settings") | Visual check in admin portal -- see Annex B.4 |
| User account enabled in [Client] | Part 1.0 completed; `Set-DstUsersAccountEnabled.ps1` output shows `AlreadyEnabled` or `Enabled` |

### 8.1 Start Migration for the Test User

1. Select the test user (tick the checkbox next to them).
2. Click **Start Migration**.
3. When prompted, choose **Pre-Stage Migration** (not Full Migration).
4. No date filter is needed -- select **All data** / leave the date field blank.
5. Confirm and click **Start**.

> The migration will show as **Running**. The first pass on a large OneDrive can take several hours depending on volume. You do not need to watch it -- check back later.

### 8.2 Validate the Test User

Once the test user shows **Completed** or **Completed with Errors**:

1. Open a browser, go to `https://onedrive.live.com` or `https://portal.office.com`
2. Sign in as the test user (`firstname.lastname@[destination-tenant].onmicrosoft.com`).
3. Navigate to OneDrive.
4. Confirm:
   - [ ] Top-level folder structure is present
   - [ ] Files visible in key folders match source
   - [ ] Approximate file count and total size looks correct
   - [ ] A sample of files can be opened successfully
5. In BitTitan, review the error count for this user. A small number of errors (locked files, OneNote notebooks) is normal. A high error rate warrants investigation before proceeding.

### 8.3 Start Bulk Pre-Stage for All Users

Once the test user is validated:

1. Select **all users** (header checkbox).
2. Click **Start Migration -> Pre-Stage Migration**.
3. Leave the date filter blank (all data).
4. Confirm.

> BitTitan will queue and run migrations in parallel. Large OneDrives (users with many GB) take longer. The dashboard updates automatically -- check progress periodically.

---

## Part 9 -- Monitor Progress
*✅ Completed — all users in scope*

### 9.1 Dashboard Columns

| Column | Meaning |
|--------|---------|
| **Status** | Not Started / Running / Completed / Completed with Errors / Failed |
| **Items Migrated** | Count of successfully migrated files |
| **Errors** | Count of files that failed |
| **Last Migration** | Timestamp of most recent pass |
| **Data Migrated (GB)** | Volume transferred |

### 9.2 Handling Errors

| Status | Action |
|--------|--------|
| Completed | No action needed |
| Completed with Errors | Review error list -- common causes: files locked by the user, OneNote notebooks in use, file path too long (SharePoint 400-character limit); acceptable if count is low |
| Failed | Investigate the error log; confirm endpoint consent is still valid; check OneDrive is provisioned for that user; retry |

To **retry** any user: select them and click **Start Migration** again. BitTitan is incremental -- it will only process files not already successfully migrated.

### 9.3 Running Additional Incremental Passes

The pre-stage is a point-in-time copy. Files created or modified after the pre-stage run are not automatically synced. To reduce the delta at cutover, run additional incremental passes:

1. Select all users.
2. Click **Start Migration -> Pre-Stage Migration**.
3. BitTitan runs incrementally -- only new and changed files since the last run are copied.

> Recommended cadence: run an incremental pass weekly until the cutover week, then run one final pass the day before cutover for each user batch as they are scheduled for device reset.

---

## Part 10 -- Post Pre-Stage Checks
*✅ Completed — all users in scope passed 2026-03-24*

Once all users show **Completed** or **Completed with Errors**:

| Check | Target | Action if not met |
|-------|--------|-------------------|
| Overall error rate | < 5% of files | Investigate and retry affected users |
| Failed users | 0 | Must be resolved before any device reset is authorised |
| Spot-check 3-5 users | Destination OneDrive contains expected files and folders | Sign in as user via OneDrive web and visually verify |
| Large OneDrives (> 50 GB) | Completed -- may take significantly longer | Verify all passes completed; schedule extra time for delta at cutover |
| BitTitan licence consumption | All users consuming a licence | Verify in BitTitan dashboard or account settings |

> **Hard gate -- no exceptions:**
> Per-user OneDrive migration must be **100% confirmed** (Completed status, spot-check passed) before the device reset procedure is authorised for that user. The Autopilot reset wipes all local device data. If a user's OneDrive has not been migrated, that data is irrecoverable. Do not proceed with device reset under any time pressure until this gate is satisfied.
>
> **Post go-live note:** Gate not enforced in production — written acknowledgements were not collected before device resets proceeded (EPM D08 deviation).

---

## What Comes Next (Out of Scope for This Procedure)

| Step | Description |
|------|-------------|
| Weekly incremental passes | Run OneDrive pre-stage incrementally on a weekly cadence until the cutover week |
| Per-user delta pass | Run a final incremental pass for each user batch immediately before their device reset is scheduled |
| Per-user validation gate | Confirm Completed status + spot-check before authorising device reset -- no exceptions |
| Autopilot device reset | Separate procedure -- not started until OneDrive gate is cleared per user |
| Domain release | `[client-domain]` released from [Source Tenant], added to [Client] -- separate runbook |
| Sharing links | Communicate to users that sharing links must be recreated in the destination OneDrive |

---

---

## Annex B -- Lessons Learned: 2026-03-18 First Pre-Stage Attempt

> **Purpose of this annex:** Documents issues encountered and resolved during the first attempt to run a BitTitan OneDrive pre-stage pass on 2026-03-18. Intended as a troubleshooting reference for future passes and similar migrations.

---

### B.1 -- Source OneDrive Sites Were Locked (NoAdditions State)

**Symptom:**
BitTitan reported the following errors on the source server side:

```
Your migration failed while checking source credentials. Cannot Flush Client Context:
The remote server returned an error: (403) Forbidden.: If user is using delegated
permission app, please ensure the admin credential used has Global Admin or SharePoint
Admin role.

We couldn't add user admin2-adm@[SOURCE-TENANT-DOMAIN] as site admin for site
https://[source-tenant]-my.sharepoint.com/personal/user_[client]_com_au
because site is locked, please make sure the user is added as site admin manually.
```

**Root cause:**
The [Source Tenant] OneDrive personal sites were in a locked state (`NoAdditions` or `ReadOnly`). SharePoint Online automatically locks personal OneDrive sites when the associated account is disabled, in a soft-deleted state, has exceeded its storage quota, or is under a compliance hold. In this migration, the [Client] accounts (`@[client-domain]`) exist in the [Source Tenant] tenant but are being separated out -- some accounts were in a state that triggered the automatic lock.

The 403 error is a cascade: the root cause is the site lock, not a permissions gap. Even the [Source Tenant] Global Admin cannot add a Site Collection Admin to a locked site via the standard API, which causes the 403.

**Important nuance:**
`Get-SPOSite.LockState` may return `Unlock` for a site that is effectively blocked in `NoAdditions` state. Do not trust the LockState property alone -- always force-unlock every site before running BitTitan.

**Fix:**
1. Run `Get-SrcOneDriveSiteStatus.ps1` to enumerate all source sites and their lock states
2. Run `Set-SrcOneDriveUnlock.ps1 -StatusCsv <path> -AdminLoginName admin2-adm@[SOURCE-TENANT-DOMAIN]`
   -- this force-calls `Set-SPOSite -LockState Unlock` on every site (idempotent) and pre-adds the admin

Both scripts use the `Microsoft.Online.SharePoint.PowerShell` module on Windows PowerShell 5.1.
The unlock operation does not affect file content.

**Resolved:** 2026-03-18. All 66 source sites unlocked and admin pre-added.

---

### B.2 -- [Client] User Accounts Must Be Enabled Before OneDrive Provisions Usably

**Symptom:**
OneDrive provisioning was requested on 2026-03-17 via `Request-DstOneDriveProvisioning.ps1` (66/66 users, 0 failures). However, when checking the M365 admin portal the next day, all destination OneDrive pages showed:

> "We can't show the OneDrive settings. If this is a new user, their OneDrive might not be set up yet. Try again in a few minutes."

Only user's OneDrive showed actual storage details -- user was the one account that had been manually enabled in Entra before the check.

**Root cause:**
All users were imported with `AccountEnabled = FALSE` (by design, as a security measure). Requesting `Request-SPOPersonalSite` against a disabled account queues the provisioning request, but SharePoint Online does not fully activate the personal site until the account is enabled. The site exists in a provisioning-pending or non-usable state.

**Fix order (correct sequence):**
1. Enable accounts: `pwsh -ExecutionPolicy Bypass -File .\src\Set-DstUsersAccountEnabled.ps1`
2. Request provisioning: `powershell.exe -ExecutionPolicy Bypass -File .\src\Request-DstOneDriveProvisioning.ps1`
3. Wait up to 24 hours, then verify: `powershell.exe -ExecutionPolicy Bypass -File .\src\Get-DstOneDriveProvisioningStatus.ps1`

**Script note:**
`Update-MgUser -UserId $upn -AccountEnabled $true` does not work in the installed Graph module version. Use `-BodyParameter @{ accountEnabled = $true }` instead.

**Resolved:** 2026-03-18. Accounts enabled in bulk; provisioning re-requested; sites became usable.

---

### B.3 -- Destination Sites Do Not Need Explicit Site Admin Pre-Assignment

**Question:** Should `admin2@[destination-tenant].onmicrosoft.com` be explicitly added as Site Collection Admin on all [Client] destination OneDrive sites (equivalent to what was done on the source)?

**Answer: No.**

The [Client] destination endpoint uses delegated permissions (PKCE consent) granted by `admin2`, who is a Global Admin. In SharePoint Online, a Global Admin has implicit admin access to all personal OneDrive sites in the tenant -- no per-site Site Collection Admin assignment is required. BitTitan's delegated token carries this access automatically.

The source-side pre-assignment was necessary only because the [Source Tenant] sites were locked, preventing BitTitan from adding itself mid-migration. The destination sites are newly provisioned, unlocked, and covered by the GA token.

The "Get access to files / Create link to files" button visible in the M365 admin portal (Users -> user -> OneDrive tab) is a UI convenience for generating a browser sharing link so an admin can browse files. It has no effect on BitTitan and does not need to be clicked.

---

### B.4 -- How to Confirm a User Is Ready for Migration (Visual Check)

In the M365 admin portal (admin.microsoft.com -> Users -> Active users -> select user -> OneDrive tab):

**Ready (provisioned and usable):**
```
Storage used
X% (X MB of 1024 GB)
Edit
Sharing
...
```
Source should show non-zero storage (user has files). Destination should show 0 MB (empty, ready to receive).

**Not ready (not provisioned or account disabled):**
```
We can't show the OneDrive settings. If this is a new user, their OneDrive might not be
set up yet. Try again in a few minutes.
```
If this persists after 24 hours, check that the account is enabled (see B.2) and re-run the provisioning request script.

---

*Annex B added: 2026-03-18*

---

## Sources

- [OneDrive to OneDrive for Business (with Versions and Metadata) migration guide -- BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/6221954561179-OneDrive-to-OneDrive-for-Business-with-Versions-and-Metadata-migration-guide)
- [Using Delegated Permissions for OneDrive, SharePoint, and Teams migrations -- BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/360038153373-Using-Delegated-Permissions-for-OneDrive-SharePoint-and-Teams-migrations)
- [Authentication Methods for Microsoft 365 (All Products) Migrations -- BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/360034124813-Authentication-Methods-for-Microsoft-365-All-Products-Migrations)
- [MigrationWiz -- Permission Requirements -- BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/360041202494-MigrationWiz-Permission-Requirements)

---

## Annex A -- Authentication Model Correction: How BitTitan OneDrive Endpoints Actually Work

> **Purpose of this annex:** v01 of this procedure described creating Entra app registrations with SharePoint/Graph API permissions and entering AppID + Client Secret into BitTitan. During actual endpoint configuration it was discovered that this model does not apply to OneDrive/SharePoint endpoints in the current BitTitan UI. This annex documents what the UI actually presents, what was used, and the security considerations.

---

### A.1 -- What the BitTitan Endpoint Dialog Actually Shows

When creating or editing a Microsoft 365 OneDrive for Business endpoint in MigrationWiz, the authentication section presents exactly **two options**:

| Option | Fields shown |
|--------|-------------|
| **Use delegated permissions** | Tenant ID + consent button (opens browser for GA sign-in) |
| **Use application permissions** | Migration service account UPN + Tenant ID |

There is **no field** for Application ID or Client Secret in either option. The custom Entra app registration model (AppID + Client Secret) documented in Parts 2-3 of v01 applies to **mailbox (Exchange Online) endpoints** -- it is not available for OneDrive/SharePoint endpoints in the current BitTitan UI.

---

### A.2 -- Parts 2-3 of v01 Do Not Apply -- What to Do with the Entra App Registrations

The Entra app registrations created following v01 instructions:
- `MigrationWiz -- [Source Tenant] OneDrive Source` (with `Sites.Read.All` + Graph read permissions)
- `MigrationWiz -- [Client] OneDrive Destination` (with `Sites.FullControl.All` + Graph write permissions)

These apps **cannot be entered into BitTitan**. They are not usable for OneDrive migration in the current tool and may be deleted from Entra ID to avoid clutter and unnecessary broad permissions sitting idle.

To delete: Entra admin centre -> Applications -> App registrations -> find each app -> Delete.

---

### A.3 -- Delegated Permissions: What It Is and What Was Used

**What it is:**
BitTitan uses its own registered Azure application and the PKCE (Proof Key for Code Exchange) OAuth 2.0 authorization code flow. When you click the consent button:
- BitTitan's application requests permissions from your tenant
- The Global Admin signs in interactively and grants consent
- BitTitan's application receives a refresh token (90-day rolling window) and short-lived access tokens (1-hour lifetime)
- BitTitan stores the token on its side; you never see or manage a client secret

This is BitTitan's recommended modern approach for OneDrive and SharePoint migrations.

**What was used for this project:**
- Source tenant consent: granted by [Source Tenant] Global Admin, 2026-03-17
- Destination tenant consent: granted by [Client] Global Admin (`admin2@[destination-tenant].onmicrosoft.com`), 2026-03-17
- Both endpoints tested and confirmed working

---

### A.4 -- Application Permissions (BitTitan Terminology): What It Means for OneDrive

In BitTitan's OneDrive/SharePoint endpoint UI, "Application permissions" does **not** mean Entra app registration. It means a **migration service account**: a dedicated licensed Microsoft 365 user account that BitTitan impersonates when reading source data and writing to the destination.

Requirements for this model:
- A licensed M365 account (must have SharePoint/OneDrive in its licence)
- The account must be a SharePoint Administrator or Site Collection Admin on all OneDrives in scope
- The account UPN and Tenant ID are entered into BitTitan

This is the older model. Delegated permissions (PKCE consent) is the current recommended approach and does not require a dedicated service account or licence consumption.

---

### A.5 -- Security Considerations for Delegated Permissions

The following risks apply because the migration session is tied to the consenting Global Admin accounts:

| Risk | Detail |
|------|--------|
| **Consenting account disabled or deleted** | The refresh token is tied to that account. If the account is disabled or deleted in Entra, BitTitan cannot refresh the token after expiry -- migrations will fail silently at the next token renewal. Do not disable or delete the consenting GA accounts until all migration passes (pre-stage + all delta passes) are fully complete. |
| **MFA / Conditional Access prompting** | BitTitan refreshes tokens silently (no interactive browser session). If a Conditional Access policy requires interactive MFA for the consenting account, token refresh will fail mid-migration. Verify that no CA policy targets the consenting GA account in a way that requires a sign-in prompt outside of a user-present session. |
| **Token expiry window** | Refresh tokens have a 90-day rolling window -- each successful refresh extends the window. The full [Client] migration timeline (pre-stage + pilot + rollout, ending late March 2026) is well within this window. No manual re-consent is expected unless a risk above materialises. |
| **Consent scope** | BitTitan's application has been granted access to OneDrive/SharePoint data in both tenants. This is normal and expected for this type of migration -- the scope is equivalent to what any migration tool requires. The consent can be reviewed and revoked in Entra -> Enterprise applications after migration is complete. |

**Recommended actions:**

| Action | Detail |
|--------|--------|
| Verify CA policy on consenting accounts | Entra -> Conditional Access -> review which policies apply to the consenting GA accounts; confirm none require interactive MFA in an automated/service context |
| Keep consenting accounts active | Do not disable, delete, or change MFA settings on the GA accounts that granted consent until all delta passes are confirmed complete |
| Revoke consent post-migration | After all migration is confirmed complete, revoke BitTitan's enterprise application consent in both tenants: Entra -> Enterprise applications -> search for BitTitan -> Permissions -> Revoke |

---

### A.6 -- Summary: Current State and Actions

| Item | Status / Action |
|------|----------------|
| Delegated permissions -- source endpoint | Configured and tested (2026-03-17) -- no action needed |
| Delegated permissions -- destination endpoint | Configured and tested (2026-03-17) -- no action needed |
| Entra app registrations from v01 | Delete from Entra -- not usable in BitTitan for OneDrive |
| CA policy check on consenting GA accounts | Verify no policy forces interactive MFA on GA accounts during migration window |
| Consenting account lifecycle | Keep both GA accounts active, enabled, and licensed through end of March 2026 |
| Post-migration consent revocation | Schedule: revoke BitTitan enterprise app consent in both tenants after final delta passes are confirmed |
| Proceed to Parts 4-8 | Project, user mapping, pre-stage settings, execution -- no changes from v01 |

---

*Annex A added: 2026-03-17*

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-17 | [Admin 2] | Initial version |
| v02 | 2026-03-18 | [Admin 2] | Added Annex B (lessons learned from first pre-stage attempt); added Part 3 (unlock source sites); added Part 1.0 (enable accounts before provisioning); updated prerequisites |
| v03 | 2026-04-09 | [Admin 2] | Post go-live update -- status updated to completed; delta passes confirmed at cutover; hard gate deviation (D08) noted; BitTitan reliability issues noted (M7) |
