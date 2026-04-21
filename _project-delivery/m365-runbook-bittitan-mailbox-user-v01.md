# BitTitan MigrationWiz Runbook — User Mailbox Pre-Stage

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | Exchange Online user mailbox pre-stage — bulk copy of ~63 user mailboxes from [Source Tenant] to [Client]; no MX cutover |
| **Source tenant** | [Source Tenant] (`[client-domain]`) |
| **Destination tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Status** | Completed ✅ — pre-stage 2026-03-24; delta passes completed at cutover 2026-03-31 |
| **Go-live status** | Completed 31 March 2026 |
| **Related docs** | [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) · [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) · [`m365-runbook-bittitan-onedrive-prestage-v02.md`](m365-runbook-bittitan-onedrive-prestage-v02.md) |
| **Last updated** | 2026-04-09 |

> ✅ **Pre-stage complete — all users in scope** *(2026-03-24)*
> All user mailboxes have completed the pre-stage pass. Proceed to delta passes during rollout week.

> **What this procedure covers:**
> Setting up the BitTitan MigrationWiz project and running the first pre-stage pass for user mailboxes. The goal is to bulk-copy email data from the [Source Tenant] source tenant into the new [Client] tenant. At the end of this procedure, source mailboxes remain live and unchanged — no user impact, no MX change.
>
> **What this procedure does NOT cover:**
> Shared mailbox migration (see `wako-vault/m365/m365-runbook-bittitan-mailbox-shared-v01.md`), MX cutover, DNS changes, domain release, OneDrive migration, or the delta pass at cutover. Those are covered in separate runbooks.

> **What the pre-stage pass migrates:**
> **Email only.** Calendar, contacts, tasks, and notes are intentionally excluded from the pre-stage pass — they change frequently and would be stale by cutover. These items are migrated in the Full (Delta) pass at cutover time.

---

## Important: Changes to How BitTitan Connects to Microsoft 365

> **ApplicationImpersonation is deprecated.**
> Microsoft began removing the ApplicationImpersonation role from Exchange Online in February 2025. The procedure in this document uses the **modern replacement: Entra ID app registration with OAuth/API permissions**. Do not follow older guides that reference ApplicationImpersonation — they will not work reliably on current tenants.

> **No dedicated migration account is required.**
> This procedure uses the **API-only authentication model**. Your existing Global Admin account is used once interactively (in a browser) to register an app in Entra and grant consent. After that, BitTitan connects using only the app credentials (AppID + TenantID + Client Secret) — your admin account is not stored in BitTitan and MFA on your account is not a problem.

> **EWS must be explicitly enabled.**
> From April 2025, Microsoft requires Exchange Web Services (EWS) to be explicitly enabled at both the organisation level and the per-user level in Exchange Online. This must be verified before running migrations.

---

## Prerequisites Checklist

Before starting, confirm the following are in place:

| # | Item | Owner | Status |
|---|------|-------|--------|
| 1 | BitTitan account provisioned and licensed (~70 seats) | [Provider] | ✅ Confirmed |
| 2 | Global Admin access to [Source Tenant] M365 tenant | [Provider] | ✅ Confirmed |
| 3 | Global Admin access to [Client] M365 tenant | [Provider] | ✅ Confirmed |
| 4 | All ~63 user mailboxes created and licensed (M365 Business Premium) in [Client] tenant | [Provider] | ✅ Confirmed |
| 5 | Mailbox list CSV ready (source email → destination email mapping) | [Provider] | To be generated — see note below |

> **Mailbox mapping CSV:** A PowerShell script will be provided separately to generate this CSV by querying the [Source Tenant] source tenant and matching users to their destination `.onmicrosoft.com` addresses. The CSV is needed for the bulk import in Part 5 but is not required to complete Parts 1–4.

---

## Part 1 — Verify EWS Is Enabled in Both Tenants
*✅ Completed 2026-03-16*

Exchange Web Services (EWS) is the protocol BitTitan uses to read mailbox data. It must be enabled at the organisation level in both tenants. Run the following from **PowerShell 7** (`pwsh`) — you will need the `ExchangeOnlineManagement` module.

### 1.1 Check and Enable EWS in Source Tenant ([Source Tenant])

```powershell
# Connect to [Source Tenant] Exchange Online
Connect-ExchangeOnline -UserPrincipalName <your-[source-tenant]-admin@[source-tenant-domain]>

# Check current EWS org setting
Get-OrganizationConfig | Select-Object EwsEnabled

# If EwsEnabled is False or null, enable it:
Set-OrganizationConfig -EwsEnabled $true

# Verify EWS is not blocked at the application level
Get-OrganizationConfig | Select-Object EwsApplicationAccessPolicy
# If this returns 'EnforceBlockList' or 'EnforceAllowList', check whether MigrationWiz is blocked
# For a clean migration setup, the safest state is no application access policy (null/default)

# Disconnect when done
Disconnect-ExchangeOnline -Confirm:$false
```

> ✅ **Confirmed 2026-03-16:** `EwsEnabled` was null (unset) — set to `True`. `EwsApplicationAccessPolicy` is blank (no policy) — no action required.



### 1.2 Check and Enable EWS in Destination Tenant ([Client])

```powershell
# Connect to [Client] Exchange Online
Connect-ExchangeOnline -UserPrincipalName <your-[client]-admin@[destination-tenant].onmicrosoft.com>

# Check and enable EWS
Get-OrganizationConfig | Select-Object EwsEnabled
Set-OrganizationConfig -EwsEnabled $true

Disconnect-ExchangeOnline -Confirm:$false
```

> ✅ **Confirmed 2026-03-16:** EWS enabled.

> **Note:** The per-user EWSEnabled setting defaults to True for new mailboxes. If you have reason to believe it was set to False on specific users, run:
> `Get-CASMailbox -ResultSize Unlimited | Where-Object {$_.EWSEnabled -eq $false} | Select-Object PrimarySmtpAddress`
> And re-enable with: `Set-CASMailbox -Identity <upn> -EWSEnabled $true`

---

## Part 2 — Register the BitTitan App in Source Tenant ([Source Tenant])
*✅ Completed 2026-03-16*

Instead of a migration admin account with ApplicationImpersonation, BitTitan now uses an **Entra ID (Azure AD) app registration** with OAuth credentials. You register one app per tenant. These steps are performed in the **[Source Tenant]** tenant.

> **You will sign in interactively as your Global Admin for these steps. MFA is fine — this is a one-time browser action. Your credentials are not stored anywhere.**

### 2.1 Create the App Registration

1. Open a browser and go to: `https://entra.microsoft.com`
2. Sign in with your **[Source Tenant] Global Admin** account.
3. In the left navigation, go to **Applications → App registrations**.
4. Click **+ New registration**.
5. Fill in:
   - **Name:** `MigrationWiz – [Source Tenant] Source`
   - **Supported account types:** Accounts in this organisational directory only (Single tenant)
   - **Redirect URI:** Leave blank
6. Click **Register**.
7. You are now on the app's Overview page. **Copy and save** the following — you will need them later:
   - **Application (client) ID** — referred to as `AppID`
   - **Directory (tenant) ID** — referred to as `TenantID`

### 2.2 Add API Permissions

1. In the left menu of the app, click **API permissions**.
2. Click **+ Add a permission**.
3. Click **APIs my organisation uses** tab (or search for "Office 365 Exchange Online").
4. Select **Office 365 Exchange Online**.
5. **Add Delegated permission:**
   - Select **Delegated permissions**
   - Expand **EWS**
   - Check `EWS.AccessAsUser.All`
   - Click **Add permissions**
6. **Add Application permission:**
   - Click **+ Add a permission** again
   - Select **Office 365 Exchange Online** again
   - Select **Application permissions**
   - Expand **Other permissions** (or search for `full_access_as_app`)
   - Check `full_access_as_app`
   - Click **Add permissions**

### 2.3 Grant Admin Consent

1. Back on the API permissions page, click **Grant admin consent for [[Source Tenant]]**.
2. Click **Yes** to confirm.
3. Both permissions should now show a green tick under the Status column: **Granted for [[Source Tenant]]**.

> If the Grant admin consent button is greyed out, ensure you are signed in with a Global Admin account.

### 2.4 Create a Client Secret

1. In the app's left menu, click **Certificates & secrets**.
2. Click **+ New client secret**.
3. Fill in:
   - **Description:** `MigrationWiz Pre-Stage 2026`
   - **Expires:** 6 months (or 12 months — choose a period that covers the full migration project)
4. Click **Add**.
5. **Immediately copy the secret Value** shown in the table — this is your `Client Secret`. It is **only visible once**. If you navigate away without copying it, you must create a new secret.

> **Record these three values securely:**
> - `AppID` (from step 2.1)
> - `TenantID` (from step 2.1)
> - `Client Secret` (from this step) — **store in password vault only; do not record in this document**

---

## Part 3 — Register the BitTitan App in Destination Tenant ([Client])
*✅ Completed 2026-03-16*

Repeat the same process as Part 2, but signed in to the **[Client]** tenant. This creates a separate app registration that BitTitan will use to write to destination mailboxes.

> **Sign in interactively as your [Client] Global Admin. MFA is fine — same one-time browser action as Part 2.**

### 3.1 Create the App Registration

1. Go to: `https://entra.microsoft.com`
2. Sign in with your **[Client] Global Admin** account.
3. Go to **Applications → App registrations → + New registration**.
4. Fill in:
   - **Name:** `MigrationWiz – [Client] Destination`
   - **Supported account types:** Single tenant
5. Click **Register**.
6. Copy and save:
   - **Application (client) ID** (`AppID`)
   - **Directory (tenant) ID** (`TenantID`)

### 3.2 Add API Permissions

Identical to Part 2, steps 2.2:
- Add **Delegated** → **EWS** → `EWS.AccessAsUser.All`
- Add **Application** → **Other permissions** → `full_access_as_app`

### 3.3 Grant Admin Consent

Click **Grant admin consent for [[Client]]** and confirm.

### 3.4 Create a Client Secret

Identical to Part 2, step 2.4. Copy and save the Client Secret immediately.

> **Record separately for destination tenant:**
> - `AppID` ([Client])
> - `TenantID` ([Client])
> - `Client Secret` ([Client]) — **store in password vault only; do not record in this document**



---

## Part 4 — Create the BitTitan Project
*✅ Completed 2026-03-16 — Project: "[Client] – Mailbox Pre-Stage 1 – Mar 2026"*

### 4.1 Log In to BitTitan

1. Open a browser and go to: `https://app.bittitan.com`
2. Sign in with your BitTitan account credentials.
3. You will land on the **MigrationWiz Dashboard**.

### 4.2 Create a New Mailbox Migration Project

1. Click **+ New Project** (or **Create Project**).
2. Select **Mailbox** as the project type.
3. Give the project a clear name:
   - `[Client] – Mailbox Pre-Stage 1 – Mar 2026`
4. You will be prompted to configure Source and Destination endpoints. Proceed to Part 5.

---

## Part 5 — Configure Endpoints
*✅ Completed 2026-03-16 — both endpoints tested successfully*

Endpoints are the connection definitions BitTitan uses to authenticate to each tenant. You configure them once and they can be reused across multiple project runs.

### 5.1 Configure the Source Endpoint ([Source Tenant])

1. Under **Source**, click **Add Endpoint** (or select an existing one).
2. Select endpoint type: **Microsoft 365** (Exchange Online).
3. Fill in:
   - **Endpoint name:** `[Source Tenant] – Source`
4. In the **Modern Authentication / OAuth** section (expand Advanced settings if needed):
   - **Application ID:** paste the [Source Tenant] `AppID` from Part 2
   - **Tenant ID:** paste the [Source Tenant] `TenantID` from Part 2
   - **Application Secret:** paste the [Source Tenant] `Client Secret` from Part 2
5. Leave the admin username and password fields **blank** — these are not used in the API-only model.
6. Click **Save** then **Test Endpoint**.

> The endpoint test should return a success message. If it fails:
> - Confirm admin consent was granted (green ticks in Entra → API permissions)
> - Confirm EWS is enabled at org level (Part 1)
> - Confirm the Client Secret value was copied correctly and has not expired
> - Double-check the AppID and TenantID were copied from the correct tenant ([Source Tenant], not [Client])

### 5.2 Configure the Destination Endpoint ([Client])

1. Under **Destination**, click **Add Endpoint**.
2. Select: **Microsoft 365**.
3. Fill in:
   - **Endpoint name:** `[Client] – Destination`
4. In the **Modern Authentication / OAuth** section:
   - **Application ID:** paste the [Client] `AppID` from Part 3
   - **Tenant ID:** paste the [Client] `TenantID` from Part 3
   - **Application Secret:** paste the [Client] `Client Secret` from Part 3
5. Leave the admin username and password fields **blank**.
6. Click **Save** then **Test Endpoint**.

---

## Part 6 — Add Mailboxes

### 6.1 Add a Test Mailbox Manually (Do This First)

Before bulk-importing all users, test with a single low-risk pilot mailbox (ideally IT staff):

1. Inside the project, click **+ Add** or **Add Mailbox**.
2. Enter:
   - **Source email:** `firstname.lastname@[client-domain]` (the user's current address in the [Source Tenant] tenant)
   - **Destination email:** `firstname.lastname@[destination-tenant].onmicrosoft.com` (the matching account in the new tenant)
3. Click **Save**.

> **Naming note:** Destination addresses use `.onmicrosoft.com` because the `[client-domain]` domain is still held in the [Source Tenant] tenant. Once the domain is released and re-verified in [Client], user UPNs will be updated — but for pre-stage purposes `.onmicrosoft.com` is correct.

### 6.2 Bulk Import All Mailboxes via CSV

Once the test mailbox is validated, import all remaining users via CSV:

1. Prepare a CSV file with the following format (no spaces in column headers):

   ```
   SourceEmail,DestinationEmail
   adam.smith@[client-domain],adam.smith@[destination-tenant].onmicrosoft.com
   jane.doe@[client-domain],jane.doe@[destination-tenant].onmicrosoft.com
   ```

   > A PowerShell script to generate this CSV from tenant data will be provided separately.

2. In the project, click **Import** (or **Add → Import from CSV**).
3. Upload the CSV file and review the preview.
4. Click **Import**.

All mailboxes should now appear in the project list with status **Not Started**.

---

## Part 7 — Configure Pre-Stage Migration Settings

### 7.1 What the Pre-Stage Pass Migrates

| Item type | Pre-Stage pass | Full (Delta) pass at cutover |
|-----------|---------------|------------------------------|
| Email | ✅ Yes | ✅ Yes (incremental) |
| Calendar | ❌ No | ✅ Yes |
| Contacts | ❌ No | ✅ Yes |
| Tasks | ❌ No | ✅ Yes |
| Notes | ❌ No | ✅ Yes |

Calendar, contacts, tasks, and notes change frequently. BitTitan deliberately excludes them from the pre-stage to avoid migrating stale data. They will be migrated in the Full pass at cutover.

### 7.2 Configure Project Settings

1. Inside the project, open **Settings** (gear icon or Edit Project).
2. Confirm the following:

| Setting | Value | Notes |
|---------|-------|-------|
| Source endpoint | [Source Tenant] – Source | Configured in Part 5 |
| Destination endpoint | [Client] – Destination | Configured in Part 5 |
| Item types | Email only (default for pre-stage) | Calendar/contacts excluded by design |
| Max item size | 150 MB | Matches Exchange Online limit |
| Date range | Leave blank | Migrate full mailbox history |
| Exclude Deleted Items | Recommended: Yes | Reduces volume; deleted items are not critical |
| Exclude Junk Email | Recommended: Yes | Reduces noise |

3. Save settings.

---

## Part 8 — Run the Pre-Stage Migration
*✅ Completed — all users in scope pre-staged 2026-03-24*

### 8.1 Start Migration for the Test Mailbox

1. Select the test mailbox (tick the checkbox next to it).
2. Click **Start Migration**.
3. When prompted to select a migration type, choose **Pre-Stage Migration** (not Full Migration).
4. You will be asked to select a date cutoff — this tells BitTitan to only migrate items **older than** the selected date in this first pass:
   - For the pre-stage, select a date that captures the bulk of historical data, e.g. **90 days ago** or **All data** depending on your preference.
   - Selecting "All data" (no date filter) is appropriate for the first pre-stage pass — it seeds the full mailbox history.
5. Confirm and click **Start**.

> The migration will show as **Running**. The first pass on a large mailbox can take several hours. You do not need to watch it — check back later.

### 8.2 Validate the Test Mailbox

Once the test mailbox shows **Completed** or **Completed with Errors**:

1. Open a browser, go to `https://outlook.office.com`
2. Sign in as the test user (`firstname.lastname@[destination-tenant].onmicrosoft.com`).
3. Confirm:
   - [ ] Emails visible in Inbox, Sent Items, and other folders
   - [ ] Email count and approximate age of oldest items looks correct
4. In BitTitan, review the error count for this mailbox. A small number of errors (corrupt items, oversized attachments) is normal. A high error rate warrants investigation before proceeding.

### 8.3 Start Bulk Pre-Stage for All Mailboxes

Once the test mailbox is validated:

1. Select **all mailboxes** (header checkbox).
2. Click **Start Migration → Pre-Stage Migration**.
3. Set the date filter to cover all historical data (or the same cutoff used for the test mailbox).
4. Confirm.

> BitTitan will queue and run migrations in parallel. Large mailboxes take longer. The dashboard updates automatically — check progress periodically.

---

## Part 9 — Monitor Progress
*✅ Completed — all users in scope*

### 9.1 Dashboard Columns

| Column | Meaning |
|--------|---------|
| **Status** | Not Started / Running / Completed / Completed with Errors / Failed |
| **Items Migrated** | Count of successfully migrated items |
| **Errors** | Count of items that failed |
| **Last Migration** | Timestamp of most recent pass |
| **Data Migrated (GB)** | Volume transferred |

### 9.2 Handling Errors

| Status | Action |
|--------|--------|
| Completed | No action needed |
| Completed with Errors | Review error list — most are oversized items or corruption in source; acceptable if count is low |
| Failed | Investigate the error log; fix the underlying issue (permissions, endpoint credentials, EWS); retry |

To **retry** any mailbox: select it and click **Start Migration** again. BitTitan is incremental — it will only process items not already successfully migrated.

### 9.3 Running Additional Incremental Passes

The pre-stage is a point-in-time copy. New email arriving after the pre-stage run is not automatically synced. To reduce the delta at cutover, run additional incremental passes periodically:

1. Select all mailboxes.
2. Click **Start Migration → Pre-Stage Migration**.
3. BitTitan runs incrementally — only new items since the last run are copied.

> Recommended cadence: run an incremental pass weekly until the cutover week, then run one final pass the day before cutover.

---

## Part 10 — Post Pre-Stage Checks
*✅ Completed — all users in scope passed 2026-03-24*

Once all mailboxes show **Completed** or **Completed with Errors**:

| Check | Target | Action if not met |
|-------|--------|-------------------|
| Overall error rate | < 5% of items | Investigate and retry affected mailboxes |
| Failed mailboxes | 0 | Must be resolved before cutover |
| Spot-check 3–5 mailboxes | Destination inbox contains expected emails | Sign in as user via OWA and visually verify |
| Large mailboxes (> 20 GB) | Completed — may have taken longer | Verify all passes completed; schedule extra time for delta at cutover |
| BitTitan licence consumption | All mailboxes consuming a licence | Verify in BitTitan dashboard or account settings |

---

## Part 11 — SharePoint Site Inventory (Pre-Assessment)

### 11.1 Scope Note

SharePoint content migration runs as a separate BitTitan project of type "Documents". The inventory work below was completed as groundwork — the artefacts are retained for reference.

---

### 11.2 Scripts Used

All three scripts are **READ-ONLY** and were run against the **[Source Tenant] source tenant**. They require **Windows PowerShell 5.1** and the `Microsoft.Online.SharePoint.PowerShell` module.

| Script | Description |
|--------|-------------|
| `src/m365/Get-SrcSharePointInventory.ps1` | Exports all SharePoint site collections and personal OneDrive sites from the [Source Tenant] source tenant |
| `src/m365/Get-SrcSharePointPermissions.ps1` | Exports detailed site permissions — one row per site/group/user combination |
| `src/m365/Get-SrcSharePointPermissions_v02.ps1` | Refined permissions export — excludes system groups, aggregates members per site/group into a single row |

---

### 11.3 Artefacts Produced

All output files are in `src/output/m365-related/`.

| File | Description |
|------|-------------|
| `sharepoint-sites.csv` | 197 SharePoint site collections — URL, template, storage usage, owner, last modified date, sharing capability |
| `onedrive-sites.csv` | Personal OneDrive for Business sites for all [Source Tenant] users |
| `sharepoint-permissions-dst.csv` | Aggregated permissions — 93 rows; one row per site/group pairing; all members consolidated into a `DstMembers` column |
| `permissions-errors.csv` | Sites that returned errors during the permissions export; review before any migration scope decision |

---

## Reference — App Registration Credentials to Record

Store all of the following in the project secure password vault (e.g., IT Glue, Keeper, or equivalent):

### Source Tenant ([Source Tenant])

| Item                    | Value                                                    |
| ----------------------- | -------------------------------------------------------- |
| App name                | `MigrationWiz – [Source Tenant] Source`                  |
| Application (client) ID |                                                          |
| Directory (tenant) ID   |                                                          |
| Secret ID               |                                                          |
| Client secret value     | **Stored in project password vault — not recorded here** |
| Client secret expiry    | `2026-12-09`                                             |

### Destination Tenant ([Client])

| Item                    | Value                                                    |
| ----------------------- | -------------------------------------------------------- |
| App name                | `MigrationWiz – [Client] Destination`                    |
| Application (client) ID |                                                          |
| Directory (tenant) ID   |                                                          |
| Secret ID               |                                                          |
| Client secret value     | **Stored in project password vault — not recorded here** |
| Client secret expiry    | `2026-12-09`                                             |

> **Client secret expiry warning:** Both secrets expire **2026-12-09**. Set a calendar reminder for **2026-11-09** (4 weeks prior) to renew both secrets in Entra and update the endpoints in MigrationWiz before they expire. An expired secret silently breaks all running migrations.

---

## Part 12 — Fix: ErrorMessageSizeExceeded (EWS Mailbox Size Limits)
*✅ Applied 2026-03-19 — [Client] destination (all 90 mailboxes) and [Source Tenant] source (66 in-scope mailboxes)*

**When to run:** When BitTitan reports `ErrorMessageSizeExceeded` on any mailbox folders (Inbox, Sent Items, Deleted Items, or any other folder). This error appearing across all folders — not just a few items — indicates the size limit fix has not yet been applied.

### 12.1 What causes this error

BitTitan MigrationWiz reads and writes mailbox content using **EWS (Exchange Web Services)**, not SMTP. EWS is subject to per-mailbox `MaxSendSize` and `MaxReceiveSize` limits. New Exchange Online tenants default to approximately 35-36 MB on these properties. Any item over that threshold is rejected by EWS with `ErrorMessageSizeExceeded` — even though SMTP may accept the same message.

The fix is to raise `MaxSendSize` and `MaxReceiveSize` to **150 MB** (the Exchange Online maximum) on all existing mailboxes. The MailboxPlan is also updated so any newly created mailboxes inherit the higher limits.

**Important:** `Set-MailboxPlan` is forward-looking only — it does NOT update existing mailboxes. `Set-Mailbox` applied to each existing mailbox is the operative fix. `Set-TransportConfig` does not exist in Exchange Online and is irrelevant here.

### 12.2 Step 1 — Apply fix to destination ([Client]) first

Run the fix on the destination tenant before touching source. This is lower risk: fixing the write side alone resolves failures for items that are within the EWS service-layer ceiling but over the mailbox attribute limit.

```powershell
# From the repo root, PowerShell 7:
pwsh -ExecutionPolicy Bypass -File .\src\Set-DstMailboxSizeLimits.ps1
```

Sign in with your [Client] Global Admin or Exchange Admin account when prompted.

**Verify the output:**
- All mailboxes should show `Applied` or `AlreadyAt150MB` in the Action column
- Zero errors — if any mailboxes errored, check the Error column in the output CSV and retry

Wait approximately 2 minutes for Exchange Online to propagate the new limits before retrying BitTitan.

### 12.3 Step 2 — Check source limits ([Source Tenant]) before making any changes

Run the read-only check against the [Source Tenant] source tenant:

```powershell
pwsh -ExecutionPolicy Bypass -File .\src\Get-SrcMailboxSizeLimits.ps1
```

Sign in with your [Source Tenant] Global Admin or Exchange Admin account when prompted.

Review the output CSV (`output\<timestamp>\[source-tenant]-mailbox-size-limits-<timestamp>.csv`):

| NeedsUpdate column | Meaning | Action |
|--------------------|---------|--------|
| All `False` | All [Source Tenant] mailboxes already at 150 MB | No source changes needed |
| Any `True` | One or more mailboxes below 150 MB | Proceed to Step 3 |

### 12.4 Step 3 — Apply fix to source ([Source Tenant]) only if needed

Only run these commands if Step 2 showed `NeedsUpdate = True` for any mailboxes. Apply only to in-scope users -- do not enumerate the full [Source Tenant] tenant.

```powershell
# Connect to [Source Tenant] Exchange Online
Connect-ExchangeOnline -Device -ShowBanner:$false

# Apply to in-scope users only (scoped to migration CSV)
$users = Import-Csv '.\input\[client]-users-inscope2.csv'
foreach ($u in $users) {
    Set-Mailbox -Identity $u.userPrincipalName -MaxSendSize 150MB -MaxReceiveSize 150MB
}

# Verify
foreach ($u in $users) {
    Get-Mailbox -Identity $u.userPrincipalName |
        Select-Object DisplayName, MaxSendSize, MaxReceiveSize
}

Disconnect-ExchangeOnline -Confirm:$false
```

If the Get-SrcMailboxSizeLimits check showed all mailboxes already at 150 MB, skip this step entirely.

### 12.5 Step 4 — Retry failed items in BitTitan

1. Open the BitTitan project in MigrationWiz.
2. Select all items that show errors (filter by status if needed).
3. Click **Start** > **Retry Errors**.
4. Retry Errors re-processes only failed items — it does not re-migrate already-succeeded items and does not consume additional licenses for already-licensed mailboxes.

The `ErrorMessageSizeExceeded` errors should clear for items within the EWS service-layer ceiling.

### 12.6 Items that still fail after the fix (EWS service-layer ceiling)

If some items continue to fail with `ErrorMessageSizeExceeded` after applying the 150 MB mailbox limits, those items are genuinely over the EWS service-layer ceiling (~35 MB per item). This is an Exchange Online platform constraint — it cannot be resolved by adjusting mailbox properties.

To handle these items:

**Option A — Skip in BitTitan (recommended for migration completion):**
1. In the BitTitan project, go to **Advanced Options**.
2. Add: `MaxItemSize=150` (value in MB — BitTitan will skip items over this size and report them as skipped rather than failed).
3. Re-run the migration pass. Review the skipped items report.

**Option B — Handle out-of-band:**
- Export oversized items from [Source Tenant] source to PST (Outlook or Exchange Admin Center > Content search > Export).
- Import PST into the [Client] destination mailbox after migration.

### 12.7 EWS throttling (separate issue)

`ErrorMessageSizeExceeded` is a size issue. If you also see errors such as `ErrorExceededConnectionCount`, `ErrorServerBusy`, or HTTP `503` responses, those are **EWS throttling** — a different problem with a different fix.

See **Annex A.1** for the full procedure to request and verify EWS throttling relief.

---

## Annex A — Troubleshooting

### A.1 Slow Destination Write Speed — EWS Throttling

**Symptoms**

- BitTitan Performance Analysis flags **"Speed Difference (Destination)"** as orange or red
- Destination write speed is significantly lower than source read speed (e.g. ~1,150 MB/hour destination vs ~2,240 MB/hour source)
- Error codes in migration logs: `ErrorExceededConnectionCount`, `ErrorServerBusy`, HTTP `503`

**Cause**

Microsoft Exchange Online applies EWS throttling by default. Migration jobs are lower priority than mail flow and client connectivity, so the destination tenant throttles inbound EWS writes. This is a Microsoft platform behaviour — BitTitan itself does not throttle.

**Note on expected performance**

Destination speeds of ~750–1,150 MB/hour per mailbox are within BitTitan's normal range for Exchange Online destinations. The "Speed Difference (Destination)" flag fires whenever the destination is slower than the source — not because the absolute speed is below a threshold. A flagged result does not necessarily mean something is wrong, but throttling relief will improve throughput toward the upper end of the normal range.

**Fix — Request EWS Throttling Relief**

This is a self-service request via the Microsoft 365 Admin Center. Auto-approved, no Microsoft support case needed. Takes approximately 15 minutes to take effect.

1. Sign in to [Microsoft 365 Admin Center](https://admin.microsoft.com) as a **Global Admin** on the [Client] tenant
2. Go to **Support -> New service request**
3. Search for **"Increase EWS Throttling Policy"**
4. Select the diagnostic result that appears
5. Choose a duration — select **90 days** to cover the full migration window including post-cutover cleanup
6. Confirm — no further action required

> ✅ **Applied 2026-03-20:** EWS throttling relief requested on [Client] tenant for 90 days.

**How to verify relief is already active**

Re-run the same diagnostic (steps 1–4 above). If relief is already in effect, the tool will confirm the current state rather than applying it again. Alternatively, check **Support -> View service requests** for a completed request named "Increase EWS Throttling Policy".

**Renewal**

The policy automatically reverts after the selected window. If migration runs extend beyond the relief window, repeat the same steps to request a new period.

---

## What Comes Next (Out of Scope for This Procedure)

| Step | Description |
|------|-------------|
| Mailbox mapping CSV | PowerShell script to generate source → destination CSV from tenant data (to be provided) |
| Shared mailbox migration | See [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) — creation, BitTitan import, validation, permission re-application |
| OneDrive pre-stage | Separate BitTitan project using the OneDrive/Document migration project type |
| Domain release | [Source Tenant] IT releases `[client-domain]`; domain added to [Client]; user UPNs updated |
| MX cutover | MX record switched to [Client] EOP — separate runbook |
| Full (Delta) pass | Final BitTitan pass per user batch during rollout week — migrates email delta + calendar + contacts |
| Post-cutover validation | Per-user checks per the validation checklist in [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) |

---

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version |
| v02 | 2026-04-09 | [Admin 2] | Post go-live update — status updated to completed; delta passes confirmed at cutover 2026-03-31 |

---

## Sources

- [Exchange Online (M365) to Exchange Online Mailbox Migration Guide – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/6488570876955-Exchange-Online-Microsoft-365-to-Exchange-Online-Microsoft-365-Mailbox-Migration-Guide)
- [M365 Tenant to Tenant Migrations – Performing Migration using API permissions – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/34337683587867-M365-Tenant-to-Tenant-Migrations-Performing-Migration-using-API-permissions)
- [M365 Mailbox and Archive Migrations – Performing Migration using only API permissions – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/27481872521115-M365-Mailbox-and-Archive-Migrations-Performing-Migration-using-only-API-permissions)
- [Authentication Methods for Microsoft 365 Migrations – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/360034124813-Authentication-Methods-for-Microsoft-365-All-Products-Migrations)
- [Migration Strategies – Types & Best Practices – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/115015201588-Migration-Strategies-Types-Best-Practices)
- [MigrationWiz: the Migration Process – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/115008106227-MigrationWiz-the-Migration-Process)
- [ErrorMessageSizeExceeded – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/115008100807-ErrorMessageSizeExceeded)
- [Prepare Tenant to Receive Large Items – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/1260800882530-Prepare-Tenant-to-Receive-Large-Items)
- [How to Disable EWS Throttling in Exchange Online – BitTitan Help Center](https://help.bittitan.com/hc/en-us/articles/12001669149851-How-to-Disable-EWS-Throttling-in-Exchange-Online)
