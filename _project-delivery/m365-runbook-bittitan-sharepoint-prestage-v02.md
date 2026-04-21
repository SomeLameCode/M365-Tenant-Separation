# BitTitan MigrationWiz Runbook — SharePoint Migration

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | SharePoint Online document library migration — 13 sites, 15 library line items; BitTitan Document Project setup and execution |
| **Source tenant** | [Source Tenant] (`[source-tenant].sharepoint.com`) |
| **Destination tenant** | [Client] (`[destination-tenant].sharepoint.com`) |
| **Target go-live** | 31 March 2026 |
| **Status** | Completed ✅ — all 10 Team sites + 2 Comm sites migrated; 2 sites required manual content migration (D-026) |
| **Go-live status** | Completed 31 March 2026 |
| **Related docs** | [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) · [`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md) · [`m365-runbook-bittitan-onedrive-prestage-v02.md`](m365-runbook-bittitan-onedrive-prestage-v02.md) |
| **Last updated** | 2026-04-09 |

| Rev | Date | Change |
|-----|------|--------|
| v01 | Mar 2026 | Initial draft |
| v02 | Mar 2026 | Reconciled against official BitTitan SharePoint migration guide: corrected connector endpoint URL format; corrected large-file handling (AO flags required, not manual); corrected version cap (max 25); added licensing section; added authentication mode (Delegated vs App-Based); added mandatory Region of Destination Tenant field; added Azure storage choice; added Verify Credentials step; added Document Set prerequisite; added Advanced Options reference; clarified permissions scope (item/folder level only vs site level); added metadata checkbox note; updated post-migration cleanup |
| v03 | 23 Mar 2026 | Scope confirmed (11 Team sites, Comm sites deferred); licensing gap identified (User Bundle licenses insufficient — Shared Document licenses required); destination sites created via `New-DstSharePointSites.ps1`; library paths verified via `Get-SrcSharePointLibraries.ps1`; Teams Wiki Data libraries excluded from scope; MigrationWiz line items confirmed and saved to `src/input/migrationwiz-document-lineitems.csv`; Annex A added |
| v04 | 23 Mar 2026 | Communication sites added to scope; Intranet library enumeration confirmed 3 libraries (Shared Documents, CD as "Corporate Directory", IT); destination Communication sites recreated with correct `SITEPAGEPUBLISHING#0` template; CD and IT libraries pre-created on destination Intranet site; license count updated to 15 ($375 USD); Annex B revised |
| v05 | 24 Mar 2026 | Licence purchase initiated — awaiting Shared Document licence delivery before migration passes can proceed |
| v06 | 28 Mar 2026 | Licences received (I08 resolved); all 11 Team sites recreated as M365 Group + Teams via `New-DstTeamSites.ps1` (D-026 -- STS#3 sites deleted and replaced to enable full Teams connectivity); [SP-Group-1] validated as test case; permissions re-applied via `Set-DstSharePointPermissions.ps1`; [SP-Group-1] prestage re-submitted; 10 remaining sites pending recreation |
| v07 | 2026-04-09 | Post go-live update -- all 10 Team sites + 2 Comm sites complete; 2 sites required manual content migration outside BitTitan (D-026); status updated |

> ✅ **Completed** *(post go-live 2026-04-09)*
> All 10 Team sites and 2 Communication sites migrated. 2 sites required manual content migration
> outside of BitTitan due to D-026 issues (STS#3 site recreation). Full migration pass
> completed at cutover. BitTitan was unreliable throughout -- mopup passes required (M7).

---

---

## 1. Scope & Assumptions

| Item                    | Detail                                                                                                                                                                                                        |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sites in scope          | Up to two site collections (URLs to be confirmed with [Source Tenant] IT)                                                                                                                                                |
| Migration type          | Document libraries — files, folders, metadata, item/folder-level versions and permissions                                                                                                                     |
| Site-level permissions  | **Not migrated** — site-level permissions cannot be migrated by MigrationWiz; set manually post-migration                                                                                                     |
| Item/folder permissions | Migrated by default alongside documents                                                                                                                                                                       |
| Version history         | Migrated; maximum 25 versions per file (BitTitan hard cap)                                                                                                                                                    |
| Site structure          | Destination sites must be created manually before migration runs                                                                                                                                              |
| Document Sets           | Supported; destination site must have the Document Set feature enabled before migration                                                                                                                       |
| SharePoint version      | SharePoint Online (both tenants)                                                                                                                                                                              |
| Migration passes        | Two-pass: Pre-Stage (before cutover week) + Full Migration (cutover day)                                                                                                                                      |
| Out of scope            | Site pages, lists, forms libraries, document library settings, workflows, site logos, custom web parts, Teams-connected site content, managed metadata, lookup columns, external data, site-level permissions |

> **Note:** SharePoint content migration was originally out of scope in the M365 design document. This runbook covers it as a separately agreed add-on (scope confirmed 2026-03-23 for 11 Team sites + Communication sites). See [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) for the design context.

---

## 2. Licensing

BitTitan MigrationWiz requires a **Shared Document License** for SharePoint Online to SharePoint Online document library migrations.

| License type | Data allowance | Notes |
|--------------|----------------|-------|
| Shared Document 50 GB | Up to 50 GB per document library | |
| Shared Document 100 GB | Up to 100 GB per document library | |

**Important:** Each license covers one document library up to the stated size. If a single document library contains more than 100 GB of data, purchase enough licenses to cover the total. For example, a 200 GB library requires two Shared Document 100 GB licenses.

Licenses are available immediately when purchased by credit card. Wire transfer requires payment receipt confirmation before licenses activate.

Run a **Trial Migration** (see §7) to verify credentials and assess scope before committing full migrations — trials do not consume licenses.

> **Licensing gap identified 23 March 2026:** The project holds **User Bundle licenses only** — these do not cover SharePoint Online to SharePoint Online document library migration. **Shared Document licenses are required.**
>
> **Update 24 March 2026:** Licence purchase has been initiated. Migration is blocked until licences are active in the BitTitan account. Verify licence availability under **Account → Licences** in the BitTitan portal before proceeding.
>
> **Recommendation: 11 x Shared Document 50 GB licenses at USD $25.00 each = USD $275.00 total.** All 11 libraries individually fit within the 50 GB cap (largest is [Client] Finance Team at 39.41 GB). See **Annex B** for the full cost analysis and purchase guidance.

---

## 3. Account & Permission Requirements

### 3.1 Why Global Admin alone is not sufficient

Global Administrator grants SharePoint Administrator rights (access to the SharePoint Admin Center, ability to manage sites). However, Global Admin does **not** automatically grant the account direct access to read and write **content** inside individual site collections.

BitTitan MigrationWiz authenticates as the admin account entered in the connector and attempts to read/write content in the document libraries directly. If that account is not an explicit **Site Collection Administrator** on both the source and destination sites, the migration fails with access denied errors.

> **Confirmed by BitTitan documentation:** "If using Delegated permissions with Global Admin user credentials, we recommend that the Global Admin should also be added as an administrator of the site collection."

### 3.2 Required permissions summary

| Tenant | Role required | How to confirm |
|--------|--------------|----------------|
| **[Source Tenant] (source)** | Global Admin | Already held |
| [Source Tenant] | SharePoint Admin | Included automatically via Global Admin |
| [Source Tenant] | **Site Collection Administrator on each source site** | Must be explicitly granted — see §4.1 |
| **[Client] (destination)** | Global Admin | Already held |
| [Client] | SharePoint Admin | Included automatically via Global Admin |
| [Client] | **Site Collection Administrator on each destination site** | Must be explicitly granted — see §5.2 |

### 3.3 Authentication mode

MigrationWiz supports two authentication modes for SharePoint migrations. **Delegated Authentication** is the simpler option and is appropriate for this engagement.

| Mode | Description | When to use |
|------|-------------|-------------|
| **Delegated Authentication** | Uses your Global Admin / SharePoint Admin credentials directly | Recommended for this migration — you hold GA on both tenants |
| App-Based Authentication | Uses a registered Entra application with the MigrationWiz-SharePoint-FullControl permission | Needed when credential-based auth is blocked or MFA cannot be bypassed |

For Delegated Authentication you will need the **Tenant ID** of each tenant when creating endpoints (see §6.3).

**To find a Tenant ID:**
- Microsoft Entra admin center → Identity → Overview → Properties → Tenant ID

### 3.4 MFA note

If MFA is enforced on the migration admin account, MigrationWiz may not be able to authenticate using delegated credentials. If authentication fails due to MFA:
- Use App-Based Authentication (register the MigrationWiz app in Entra), or
- Temporarily exclude the migration admin account from MFA Conditional Access policies during the migration window.

---

## 4. Pre-Migration Preparation – Source ([Source Tenant])

### 4.1 Grant Site Collection Administrator access on source sites

For each source site to be migrated:

**Option A – SharePoint Admin Center (browser)**

1. Sign in to `https://[source-tenant]-admin.sharepoint.com` with your [Source Tenant] Global Admin account.
2. Go to **Active sites**.
3. Locate and select the site (click the site name, not the URL).
4. In the right-hand panel, click **Membership** > **Site admins**.
5. Click **Add site admins**, enter your [Source Tenant] admin account, click **Save**.

**Option B – PowerShell (SPO module)**

```powershell
# Connect to [Source Tenant] SPO admin centre
Connect-SPOService -Url https://[source-tenant]-admin.sharepoint.com

# Add migration account as SC Admin on the source site
Set-SPOUser -Site "https://[source-tenant].sharepoint.com/sites/<SiteName>" `
            -LoginName "<your-account>@[source-tenant-domain]" `
            -IsSiteCollectionAdmin $true
```

Repeat for each source site. Confirm the account appears in the Site admins list before proceeding.

### 4.2 Record source site and library details

For each source site, record:

| Item | Value |
|------|-------|
| Site URL | `https://[source-tenant].sharepoint.com/sites/<SiteName>` |
| Document library display name | e.g., `Documents`, `Shared Documents` |
| Document library internal name | e.g., `Shared%20Documents` |
| Approximate total size (GB) | |
| Approximate item count | |
| Contains Document Sets? | Yes / No |
| Any excluded folders | |

> **Tip:** Size and item count can be found in SharePoint Admin Center → Active sites → select site → Storage.

> **Autodiscover timing note:** For sites with 3,000+ items (libraries plus subsites), the Autodiscover process can take 30 minutes to an hour. Root site URLs will enumerate all subsites. Teams Private Channel URLs will appear and must be manually removed before migration starts — Autodiscover cannot filter them automatically.

### 4.3 Verify no site is in a locked or read-only state

In SharePoint Admin Center → Active sites, confirm the site **Lock state** is **Unlocked**. A locked or read-only site will cause migration to fail.

> **Note from BT documentation:** "MigrationWiz-SharePoint-ReadOnly permission at the source is not supported and will show a permission error." The migration account must have full read access, not read-only.

### 4.4 Check for large files

Files larger than 15 GB require two Advanced Options to be set in MigrationWiz (see §6.7). Identify any files above 15 GB now so the Advanced Options can be configured before the first migration run.

---

## 5. Pre-Migration Preparation – Destination ([Client])

### 5.1 Create destination site collections

Destination sites must exist before migration runs. MigrationWiz can create subsites and document libraries during migration, but it will **not** create the top-level site itself (unless using the optional Site Provisioning step — see §6.6).

1. Sign in to `https://[destination-tenant]-admin.sharepoint.com` with your [Client] Global Admin account.
2. Go to **Active sites** > **Create**.
3. Choose site type (Team site or Communication site — match the source).
4. Set the site name, URL, and primary owner.
5. Confirm the site URL matches what you plan to enter in the migration item (§6.5).

**Option B — PowerShell (automated, all sites at once)**

A script was created to automate this step for all Team sites in scope. It reads the migration site list, creates each site (STS#3 template, same URL slug as source), and grants the owner Site Collection Administrator rights in a single run.

```powershell
# Requires: Microsoft.Online.SharePoint.PowerShell, Windows PowerShell 5.1
# Dry-run first:
powershell.exe -ExecutionPolicy Bypass -File .\src\New-DstSharePointSites.ps1 `
    -OwnerUpn <your-dst-admin-upn> -ListOnly

# For real:
powershell.exe -ExecutionPolicy Bypass -File .\src\New-DstSharePointSites.ps1 `
    -OwnerUpn <your-dst-admin-upn>
```

**Executed 23 March 2026** — all 11 Team sites created successfully. See Annex A for the full site list and confirmed destination URLs.

### 5.2 Grant Site Collection Administrator access on destination sites

For each destination site:

**Browser:**

1. In SharePoint Admin Center ([Client]), go to **Active sites**.
2. Select the destination site > **Membership** > **Site admins**.
3. Add your [Client] admin account as a site admin. Save.

**PowerShell:**

```powershell
Connect-SPOService -Url https://[destination-tenant]-admin.sharepoint.com

Set-SPOUser -Site "https://[destination-tenant].sharepoint.com/sites/<SiteName>" `
            -LoginName "<your-account>@[destination-tenant].onmicrosoft.com" `
            -IsSiteCollectionAdmin $true
```

### 5.3 Enable Document Set feature (if needed)

If any source library contains **Document Sets**, enable the Document Set feature on the destination site before migration:

1. Open the destination site.
2. Go to **Site settings** (gear icon) > **Site features**.
3. Find **Document Sets** and click **Activate**.

If this is not done before migration runs, Document Sets will fail to migrate.

### 5.4 Create destination document libraries (if needed)

If the destination library does not already exist:

1. Open the destination site in the browser.
2. Click **New** > **Document library**.
3. Name it to match the source library (or the agreed destination name).

If you want to preserve source library templates or column formatting, save templates from the source and apply them to destination libraries before migration.

### 5.5 Set up destination users and groups

If any source files/folders have permissions assigned to **SharePoint groups**, those groups must exist at the destination with the identical group name before migration. MigrationWiz will migrate group permissions only if a group with the same name exists at the destination — it will not create groups.

Individual user permissions migrate based on UPN prefix matching by default (e.g., `jsmith@[source-tenant-domain]` maps to `jsmith@[destination-tenant].onmicrosoft.com`). If UPN prefixes differ, configure `UserMapping` in Advanced Options (see §6.7).

### 5.6 Confirm SharePoint storage quota

Verify the destination tenant has sufficient storage. Check: SharePoint Admin Center ([Client]) → **Settings** → **Site storage limits**.

---

## 6. BitTitan MigrationWiz – Project Setup

### 6.1 Log in to MigrationWiz

Navigate to `https://migrationwiz.bittitan.com` and sign in with your BitTitan account.

### 6.2 Create a Document Project

1. Click **Go To My Projects** > **Create Project**.
2. Click **Document Project**.
3. Click **Next Step**.
4. Enter a project name, e.g., `[Source Tenant] to [Client] - SharePoint [SiteName]`.
5. Select or create a Customer.
6. Click **Next Step** to proceed to endpoint configuration.

### 6.3 Configure the Source Endpoint

> **Important:** The endpoint URL is the **regular SharePoint tenant URL**, not the Admin Center URL.

| Field          | Value                                                                                  |
| -------------- | -------------------------------------------------------------------------------------- |
| Endpoint name  | e.g., `[Source Tenant] SPO Source`                                                                |
| Endpoint type  | SharePoint Online                                                                      |
| SharePoint URL | `https://[source-tenant].sharepoint.com` (NOT the -admin URL)                             |
| Authentication | Delegated Permissions                                                                  |
| Tenant ID      | ([Source Tenant] Entra Tenant ID — find in Entra admin center → Identity → Overview → Properties) |

Click **Next Step** / **Add**, then follow the Application Permissions for SharePoint prompt to complete Delegated Authentication setup:
- Select **Use Delegated Permissions**.
- Enter the Tenant ID.
- Click **Next Step**.

### 6.4 Configure the Destination Endpoint

| Field                            | Value                                                                                                         |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Endpoint name                    | e.g., `[Client] SPO Destination`                                                                            |
| Endpoint type                    | SharePoint Online                                                                                             |
| SharePoint URL                   | `https://[destination-tenant].sharepoint.com` (NOT the -admin URL)                                      |
| Authentication                   | Delegated Permissions                                                                                         |
| Tenant ID                        | ([Client] Entra Tenant ID)                                                                                  |
| **Region of Destination Tenant** | **Australia** (or the correct region — this field is mandatory; leaving it blank prevents saving the project) |
| Azure Storage                    | Microsoft-provided (recommended — no setup required)                                                          |

> **Region of Destination Tenant is mandatory.** If this field is left blank, MigrationWiz will display "This field cannot be left blank" and prevent saving. To find the correct region: Entra admin center → Identity → Overview → Properties → Country or region.

> **Azure Storage:** Select **Microsoft-provided Azure storage** unless there is a specific requirement to use a custom Azure storage account. Microsoft-provided requires no configuration and is recommended for this migration.

Click **Save and Go to Summary**.

### 6.5 Add migration line items

Each line item maps one source document library to one destination document library.

Click **Quick Add** and enter:

| Field | Value |
|-------|-------|
| Source item | Path relative to the endpoint URL, e.g.: `sites/<SiteName>/Shared Documents` |
| Destination item | Path relative to the endpoint URL, e.g.: `sites/<SiteName>/Shared Documents` |

> **URL format note:** Because the endpoint is configured with the root tenant URL (`https://[source-tenant].sharepoint.com`), line items use the relative path from the root — do not repeat the full tenant URL in the item field.

Repeat for each document library. If a source site has multiple libraries, each is a separate line item.

### 6.6 Site provisioning (optional)

MigrationWiz can create destination sites as part of the migration if they do not already exist. This is optional — if you have already created destination sites manually (§5.1), skip this step.

If using site provisioning:

1. Add Advanced Option: `TestSharePointWithProjectConfigUrl=1` (allows credential verification even if destination site doesn't exist yet).
2. In the migration run dialog, select **Full Migration** > **Setting Up SharePoint** > **Sites Creation** only.
3. Once sites are created, run the data migration separately.

### 6.7 Advanced Options reference

Set Advanced Options via the project **Advanced Options** page. Key options for this migration:

| Option | Value | When to use |
|--------|-------|-------------|
| `LargeFileMigrations` | `1` | Required if any source files exceed 15 GB |
| `LargeFileMigrationsTimeout` | `7200000` | Set together with the above; value is in milliseconds (7,200,000 ms = 2 hours) |
| `InitializationTimeout` | `8` | Increases initialization timeout to 8 hours; use for large sites with many subsites |
| `TestSharePointWithProjectConfigUrl` | `1` | Use when destination site does not yet exist (site provisioning step) |
| `UserMapping` | `"name@[source-tenant-domain]->name@[destination-tenant].onmicrosoft.com"` | Use only if UPN prefixes differ between source and destination users |

---

## 7. Verify Credentials

Run a credential verification before any migration pass. This confirms connectivity for all line items and does **not** consume licenses.

1. Open the project in MigrationWiz.
2. Select all line items.
3. Click **Start** > **Verify Credentials**.
4. Wait for completion. Review the Status column.
5. Resolve any failed items before proceeding:
   - Access denied: re-check SC Admin permissions (§4.1 / §5.2)
   - Authentication error: re-check Tenant ID and delegated permissions setup (§6.3 / §6.4)
   - Site not found: re-check the line item URL path (§6.5)

Do not proceed to pre-stage until all items show a successful credential verification.

---

## 8. Pre-Stage Migration Pass

The pre-stage pass copies the bulk of content before cutover. It can be run multiple times without impact.

### 8.1 Start pre-stage

1. Select all migration items in the project.
2. Click **Start** > **Pre-Stage Migration**.
3. Ensure the checkboxes for **Documents**, **Document Permissions**, **Metadata**, and **Versioning** are all selected.
4. Set a date filter if desired (e.g., items modified in the last 90 days for speed — omit filter to migrate all content).
5. Click **Start Migration**.

> **Metadata note:** Select the Metadata checkbox on the **first** migration run only. Do not re-select it on delta or retry runs, as re-migrating metadata to already-migrated items can cause issues.

### 8.2 Monitor progress

- Refresh the project view to see item counts, bytes transferred, errors.
- Green status: complete. Yellow: in progress. Red: failed items exist.

### 8.3 Review and resolve errors

After the run completes, click on any failed items to see error details.

| Error | Cause | Fix |
|-------|-------|-----|
| Access denied / 403 | Migration account not SC Admin on site | Re-check §4.1 / §5.2 and retry |
| Large file timeout | File exceeds 15 GB and AO flags not set | Add `LargeFileMigrations=1` and `LargeFileMigrationsTimeout=7200000` in Advanced Options; retry |
| Path too long | File path exceeds SharePoint 400-character limit | Rename folders/files at source; re-run |
| Throttling / 429 | SPO rate limiting | MigrationWiz retries automatically; no action needed |
| Invalid characters in filename | Source filename contains characters invalid in SPO | Rename files at source |
| Document Set failed | Document Set feature not enabled at destination | Enable Document Set feature on destination site (§5.3); retry |
| Group permission not migrated | Destination group does not exist | Create matching group at destination (§5.5); retry |

After fixing errors, select failed items and click **Retry**.

### 8.4 Record pre-stage baseline

Note the completion date, total items migrated, total data size, and error count. This is your baseline for the cutover delta.

---

## 9. Full (Cutover) Migration Pass

Run this pass on cutover day, after users have stopped working in the source SharePoint site.

### 9.1 Confirm source site is no longer in active use

Coordinate with [Source Tenant] IT to confirm [Client] Scaffolding users have stopped accessing the source SharePoint site. Set the source site to **read-only** in SharePoint Admin Center to enforce this:

- SharePoint Admin Center ([Source Tenant]) → Active sites → select site → **Settings** → Lock state → **Read-only**.

This prevents new writes but allows MigrationWiz to continue reading from the site.

### 9.2 Run full migration

1. Select all migration items.
2. Click **Start** > **Full Migration**.
3. Ensure **Documents** and **Document Permissions** are selected. Do **not** re-select Metadata (already migrated in pre-stage). Versioning: select as needed.
4. Leave the date filter blank — this catches all delta since pre-stage.
5. Monitor to completion.
6. Resolve any remaining errors (same process as §8.3).

### 9.3 Confirm completion

- All items show green status.
- Item count and data size match source expectations (allow minor variance for skipped system files).
- Spot-check specific files in the destination library (see §10).

---

## 10. Post-Migration Validation

### 10.1 File and folder spot-checks

1. Open the destination document library in a browser.
2. Verify top-level folder structure matches source.
3. Open 5–10 files at random across different folders and confirm they open correctly.
4. Check that files modified recently (within the last week) are present — delta files are most likely to be missing if the final pass had issues.

### 10.2 Version history check

Open a file that has multiple versions. Click **Version history** and confirm earlier versions are present (up to 25 versions maximum).

### 10.3 File count comparison

| Check | Method |
|-------|--------|
| Source file count | SharePoint Admin Center ([Source Tenant]) → Active sites → select site → Storage → items |
| Destination file count | SharePoint Admin Center ([Client]) → same method |
| MigrationWiz reported count | Project view → Items succeeded |

Minor discrepancies are normal (system files, unsupported items). Large discrepancies indicate a problem — re-run or investigate.

### 10.4 Site-level permissions — manual re-application

Site-level permissions are not migrated by MigrationWiz (this is a BT platform limitation, not a design choice). Recreate site access manually:

1. Open the destination site.
2. Go to **Site settings** > **Site permissions** (or **Share**).
3. Add [Client] users or security groups with appropriate access levels (Owner / Member / Visitor).
4. Confirm users can log in to [Client] and access the site.

---

## 11. Cleanup

### 11.1 Remove temporary SC Admin access

If you added your migration account as Site Collection Administrator solely for the migration, remove it after validation:

**Source ([Source Tenant]):**

```powershell
Connect-SPOService -Url https://[source-tenant]-admin.sharepoint.com

Set-SPOUser -Site "https://[source-tenant].sharepoint.com/sites/<SiteName>" `
            -LoginName "<your-account>@[source-tenant-domain]" `
            -IsSiteCollectionAdmin $false
```

**Destination ([Client]):**

```powershell
Connect-SPOService -Url https://[destination-tenant]-admin.sharepoint.com

Set-SPOUser -Site "https://[destination-tenant].sharepoint.com/sites/<SiteName>" `
            -LoginName "<your-account>@[destination-tenant].onmicrosoft.com" `
            -IsSiteCollectionAdmin $false
```

### 11.2 Remove MigrationWiz app permissions (if App-Based Auth was used)

If App-Based Authentication was used instead of Delegated:

1. Go to Entra admin center (both tenants) → App registrations.
2. Locate the MigrationWiz registered application.
3. Remove or revoke the application permissions granted during setup.
4. Remove the MigrationWiz security group from both tenants if it was created.

### 11.3 Delete Azure storage containers (if custom Azure storage was used)

If you used custom Azure storage (not Microsoft-provided):

1. Go to the Azure portal → Storage Accounts → the account used for the migration.
2. Delete all containers created for this migration.
3. This prevents ongoing storage costs post-migration.

If Microsoft-provided Azure storage was used, no action is required.

### 11.4 Set source site to read-only or lock it

If the source site is no longer needed, lock it to prevent accidental use:

- SharePoint Admin Center ([Source Tenant]) → Active sites → select site → **Settings** → Lock state → **Read-only** or **No access**.

### 11.5 Archive the MigrationWiz project

In MigrationWiz, archive the project for record-keeping. Export the migration report (PDF or CSV) and save it to the project record.

---

*End of runbook*

---

## Annex A — Confirmed Migration Scope (23 March 2026, updated 23 March 2026)

### A.1 Scope decisions

| Decision | Detail |
|----------|--------|
| Template filter | 11 Team sites + 2 Communication sites |
| Communication sites included | Intranet (`/sites/home`), [Source Tenant] Australasia (`/sites/[SP-Site-Src-1]`) — document library content only |
| Teams Wiki Data libraries | **Excluded** from all sites — Teams wiki backend storage, proprietary format, not meaningful content for migration |
| Intranet CD library display name | Source: "Corporate Documents" (URL: `CD`). Destination pre-created as **"Corporate Directory"** (URL: `CD`). Display names differ but MigrationWiz routes by URL path — migration unaffected. |
| Site Collection Documents | **Excluded** ([Source Tenant] Training Portal only) — system library for site collection-level published content |
| [Client] - Productly Development | **On hold** — source site returned HTTP 403 during library enumeration; access issue to be investigated before this site can be pre-staged |

### A.1a Communication site caveats

MigrationWiz Document Project migrates **document library content only**. For Communication sites, this means:

| What IS migrated | What is NOT migrated |
|-----------------|----------------------|
| Files, folders, versions (up to 25) in document libraries | Site Pages library (modern pages, news posts, web parts) |
| Item-level permissions and metadata | Site branding, theme, logo, navigation |
| `Shared Documents` library (if present) | Hub site association — [Source Tenant] Australasia is the [Source Tenant] Hub; this does not transfer |

**Recommendation for [Source Tenant] Australasia** (`/sites/[SP-Site-Src-1]`): This site is the [Source Tenant] hub site — primarily [Source Tenant]-wide intranet and branding content. [Client]-user activity is minimal (5 views, 845 page views). Confirm with the client whether any document library content in this site is genuinely needed by [Client] before running a migration pass.

**Recommendation for Intranet** (`/sites/home`): 244 files, 0.88 GB, 0 [Client]-user views or edits. Likely [Source Tenant]-wide content. Same caveat as above — confirm with client before migrating.

### A.2 Library path discovery — display name vs URL path

A common source of confusion: the library name shown in the SharePoint browser UI is the **display name**, which differs from the **URL path name** that MigrationWiz requires.

| What you see in the browser | What MigrationWiz needs |
|-----------------------------|------------------------|
| `Documents` (display name) | `Shared Documents` (URL path) |

`Get-SrcSharePointLibraries.ps1` was run against all 11 Team sites on 23 March 2026 to confirm this. All sites use `Shared Documents` as the URL path. Results saved to `src/output/20260323-160225/sharepoint-libraries.csv`.

> **Library paths confirmed (23 March 2026):** `Get-SrcSharePointLibraries.ps1` was run against all 13 sites. [Source Tenant] Australasia has only `Shared Documents`. The Intranet site has **3 libraries** — see A.3 below.

### A.3 Confirmed site list

All 11 Team site destinations created 23 March 2026 via `New-DstSharePointSites.ps1`. Communication site destinations to be created on the same run once confirmed by client.

| Site name | Source URL slug | Source size (GB) | Destination URL | MigrationWiz SourceItem | MigrationWiz DestinationItem | Status |
|-----------|----------------|-------------------|-----------------|------------------------|------------------------------|--------|
| [Client] - Productly Development | `[SP-Site-Dst-7]` | 0 (unconfirmed) | `…/sites/[SP-Site-Dst-7]` | `sites/[SP-Site-Dst-7]/Shared Documents` | `sites/[SP-Site-Dst-7]/Shared Documents` | HOLD — 403 on source |
| STAR - Training and Videography | `[SP-Site-Dst-1]` | 15.35 | `…/sites/[SP-Site-Dst-1]` | `sites/[SP-Site-Dst-1]/Shared Documents` | `sites/[SP-Site-Dst-1]/Shared Documents` | Ready |
| [Client] ERP - BPoint Testing Team | `[SP-Site-Dst-2]` | 0.03 | `…/sites/[SP-Site-Dst-2]` | `sites/[SP-Site-Dst-2]/Shared Documents` | `sites/[SP-Site-Dst-2]/Shared Documents` | Ready |
| [Client] Expert User Group | `[SP-Group-2]` | 0.02 | `…/sites/[SP-Group-2]` | `sites/[SP-Group-2]/Shared Documents` | `sites/[SP-Group-2]/Shared Documents` | Ready |
| [Client] Finance Team | `[SP-Site-1]` | 39.41 | `…/sites/[SP-Site-1]` | `sites/[SP-Site-1]/Shared Documents` | `sites/[SP-Site-1]/Shared Documents` | Ready |
| [Client] Ground Up Scaffolding | `[SP-Site-Dst-5]` | 0 | `…/sites/[SP-Site-Dst-5]` | `sites/[SP-Site-Dst-5]/Shared Documents` | `sites/[SP-Site-Dst-5]/Shared Documents` | Ready |
| [Client] KPI Reporting | `[SP-Site-Dst-3]` | 2.12 | `…/sites/[SP-Site-Dst-3]` | `sites/[SP-Site-Dst-3]/Shared Documents` | `sites/[SP-Site-Dst-3]/Shared Documents` | Ready |
| [Client] SOP Nextgen | `[SP-Site-Dst-6]` | 0 | `…/sites/[SP-Site-Dst-6]` | `sites/[SP-Site-Dst-6]/Shared Documents` | `sites/[SP-Site-Dst-6]/Shared Documents` | Ready |
| [Client] Steel Scaffolding | `[SP-Site-Dst-4]` | 0.18 | `…/sites/[SP-Site-Dst-4]` | `sites/[SP-Site-Dst-4]/Shared Documents` | `sites/[SP-Site-Dst-4]/Shared Documents` | Ready |
| [Client] WHS | `[SP-Group-1]` | 0.08 | `…/sites/[SP-Group-1]` | `sites/[SP-Group-1]/Shared Documents` | `sites/[SP-Group-1]/Shared Documents` | Ready |
| [Source Tenant] Training Portal | `[SP-Site-Src-2]` | 8.80 | `…/sites/[SP-Site-Src-2]` | `sites/[SP-Site-Src-2]/Shared Documents` | `sites/[SP-Site-Src-2]/Shared Documents` | Ready |
| Intranet | `home` | 0.88 | `…/sites/home` | `sites/home/Shared Documents` | `sites/home/Shared Documents` | Ready |
| Intranet | `home` | — | `…/sites/home` | `sites/home/CD` | `sites/home/CD` | Ready — destination library pre-created as "Corporate Directory" (URL: CD) |
| Intranet | `home` | — | `…/sites/home` | `sites/home/IT` | `sites/home/IT` | Ready — destination library pre-created |
| [Source Tenant] Australasia (Hub) | `[SP-Site-Src-1]` | 0.87 | `…/sites/[SP-Site-Src-1]` | `sites/[SP-Site-Src-1]/Shared Documents` | `sites/[SP-Site-Src-1]/Shared Documents` | Ready |

Source root: `https://[source-tenant].sharepoint.com`
Destination root: `https://[destination-tenant].sharepoint.com`

Total confirmed data in scope: ~68 GB across 15 library line items (11 Team sites + 3 Intranet libraries + 1 [Source Tenant] Australasia; Productly Development size unconfirmed due to 403).

### A.4 MigrationWiz line items file

Ready-to-use CSV for MigrationWiz Quick Add bulk import:

```
src/input/migrationwiz-document-lineitems.csv
```

Columns: `SourceItem`, `DestinationItem`, `Notes`. Remove the `Notes` column (or header row) if MigrationWiz rejects the import.

### A.5 Open items before pre-stage can run

| # | Item | Owner | Notes |
|---|------|-------|-------|
| 1 | Purchase 15 x Shared Document 50 GB licenses | [Provider] / client | $375 USD total (15 libraries × $25). Without licenses no migration pass can start. See Annex B for size breakdown and purchase steps. |
| 2 | Resolve 403 on [Client] - Productly Development source site | [Source Tenant] IT | Check Lock state in [Source Tenant] SharePoint Admin Center; confirm site admin membership |
| 3 | Verify Credentials in MigrationWiz | Operator | Run against all confirmed line items before starting pre-stage; confirms SC Admin on both sides |

### A.6 Scripts and artefacts produced

| Artefact | Path | Purpose |
|----------|------|---------|
| Site creation script | `src/m365/New-DstSharePointSites.ps1` | Creates all Team sites in [Client]; PS 5.1, SPO module |
| Library enumeration script | `src/m365/Get-SrcSharePointLibraries.ps1` | Lists document libraries on source sites; PS 7, Microsoft.Graph |
| Migration scope input | `src/input/SharepointSitesToMigrate.csv` | Source of truth for sites in scope |
| MigrationWiz line items | `src/input/migrationwiz-document-lineitems.csv` | Confirmed SourceItem / DestinationItem paths for Quick Add |
| Library enumeration output | `src/output/20260323-160225/sharepoint-libraries.csv` | Full detail: display names, URL paths, hidden flags |
| Site creation log | `src/output/20260323-162154/dst-sp-sites-created.csv` | Confirms all 11 destination sites created successfully |

---

## Annex B — Licensing Cost Analysis (23 March 2026)

### B.1 License type required

SharePoint Online to SharePoint Online document library migration requires a **Shared Document license**. The User Bundle license held by the project covers mailbox and OneDrive migrations only and cannot be used for SharePoint document library migrations.

| License type | Covers SPO doc library migration? | Price (USD) | Data cap |
|---|---|---|---|
| **Shared Document 50 GB** | Yes | **$25.00 per library** | 50 GB per library |
| Shared Document 100 GB | Yes | ~$83–84 per library | 100 GB per library |
| User Bundle (Standard) | **No** | $14.00 per user | Unlimited (mailbox/OneDrive) |
| User Bundle (Enhanced) | **No** | $17.50 per user | Unlimited (mailbox/OneDrive) |

Prices sourced from BitTitan marketing pages and authorized resellers, March 2026. Licenses are annual (12 months from purchase date) and are consumed on first use. Volume discounts are available for education and non-profit — not applicable to this engagement.

### B.2 Per-library size analysis

Each Shared Document license covers **one document library** up to the stated data cap. The table below shows current source library sizes against the 50 GB cap.

| Site | Library | Source size (GB) | Fits 50 GB? | Headroom (GB) |
|------|---------|-----------------|------------|--------------|
| [Client] Finance Team | Shared Documents | 39.41 | Yes | 10.59 |
| STAR - Training and Videography | Shared Documents | 15.35 | Yes | 34.65 |
| [Source Tenant] Training Portal | Shared Documents | 8.80 | Yes | 41.20 |
| [Client] KPI Reporting | Shared Documents | 2.12 | Yes | 47.88 |
| [Client] Steel Scaffolding | Shared Documents | 0.18 | Yes | 49.82 |
| [Client] WHS | Shared Documents | 0.08 | Yes | 49.92 |
| [Client] ERP - BPoint Testing Team | Shared Documents | 0.03 | Yes | 49.97 |
| [Client] Expert User Group | Shared Documents | 0.02 | Yes | 49.98 |
| [Client] SOP Nextgen | Shared Documents | 0 | Yes | 50.00 |
| [Client] Ground Up Scaffolding | Shared Documents | 0 | Yes | 50.00 |
| [Client] - Productly Development | Shared Documents | 0 (unconfirmed) | Yes | 50.00 |
| Intranet | Shared Documents | ≤0.88 (site total) | Yes | ~49 GB |
| Intranet | CD (Corporate Directory) | ≤0.88 (site total) | Yes | ~49 GB |
| Intranet | IT | ≤0.88 (site total) | Yes | ~49 GB |
| [Source Tenant] Australasia | Shared Documents | 0.87 | Yes | 49.13 |
| **Total** | | **~68 GB** | | |

All 15 libraries currently fit within the 50 GB cap.

### B.3 Cost comparison

| Option | Description | Total cost (USD) |
|--------|-------------|-----------------|
| **Option A (recommended)** | 15 x Shared Document 50 GB | **$375.00** |
| Option B | 1 x Shared Document 100 GB (Finance) + 14 x Shared Document 50 GB | ~$433.61 |

**Option A is recommended.** [Client] Finance Team at 39.41 GB fits comfortably within the 50 GB cap. Even with moderate pre-stage delta growth, it is unlikely to exceed 50 GB before the cutover migration pass in March 2026. All other 14 libraries are well under 50 GB.

> **Watch point:** If the [Client] Finance Team library grows significantly during the pre-stage period (approaching 45+ GB), upgrade that single license to 100 GB before running the full migration pass. Monitor via SharePoint Admin Center → Active sites → [Client] Finance Team → Storage.

### B.4 Purchase guidance

1. Log in (or create a free account) at [migrationwiz.bittitan.com](https://migrationwiz.bittitan.com).
2. Go to **Buy** → **Shared Document** → select **50 GB** tier.
3. Purchase quantity: **15**.
4. Licenses activate immediately on credit card purchase. Wire transfer requires payment receipt confirmation before activation.
5. Assign licenses to the migration project items before starting any migration pass.

Alternatively, licenses can be purchased through BitTitan authorized resellers (e.g. Ingram Micro, Connection, Insight). Reseller pricing may differ slightly from direct purchase.

### B.5 Pricing sources

- BitTitan MigrationWiz — Shared Document Migrations: [bittitan.com/migrationwiz/shared-document-migrations](https://www.bittitan.com/migrationwiz/shared-document-migrations/)
- BitTitan MigrationWiz Licenses overview: [bittitan.com/blog/from-the-experts/migrationwiz-licenses](https://www.bittitan.com/blog/from-the-experts/migrationwiz-licenses/)
- Authorized reseller (Waits.biz) — 100 GB unit price reference: [shop.waits.biz/brands/bittitan](https://shop.waits.biz/brands/bittitan/)
- BitTitan Help Center — Which License Do I Need: [help.bittitan.com/hc/en-us/articles/36203678661531](https://help.bittitan.com/hc/en-us/articles/36203678661531-Which-Migration-License-Do-I-Need)

> **Note:** Prices verified March 2026. Confirm current pricing directly with BitTitan before purchasing, as list prices may change.

---

## Change History

See inline revision table at the top of this document (v01--v07).
