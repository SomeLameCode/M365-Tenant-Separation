# BitTitan MigrationWiz Runbook — Shared Mailbox Pre-Stage

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | Exchange Online shared mailbox pre-stage — 23 shared mailboxes; destination creation, BitTitan migration, permission re-application |
| **Source tenant** | [Source Tenant] (`[client-domain]`) |
| **Destination tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Status** | All 23 complete ✅ — Operations1 + Operations1 [State-1] migrated post-cutover via MigrationWiz (M1) |
| **Go-live status** | Completed 31 March 2026 |
| **Related docs** | [`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md) · [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) |
| **Last updated** | 2026-04-09 |

> **Post go-live status (2026-04-09)**
> All 23 shared mailboxes migrated. Pre-stage for 21/23 completed 2026-03-25. Operations1 and Operations1 [State-1] were deferred at cutover and subsequently migrated via MigrationWiz post go-live. See Part 5.1 for full troubleshooting history.
>
> **Issues encountered post-cutover (M6):** Faulty churn data caused shared mailbox mismatches and incorrect display names in [Client]. Display names were corrected by adding email aliases. Mismatched mailboxes required content to be resent to affected users.

> **Prerequisite -- authentication and project setup:**
> Parts 1-5 of the user mailbox runbook ([`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md))
> apply unchanged to shared mailboxes and are **not repeated here**:
> - Part 1 -- EWS enabled in both tenants [x] Completed 2026-03-16
> - Parts 2-3 -- Entra app registrations created ([Source Tenant] source + [Client] destination) [x]
> - Part 4 -- BitTitan project created [x]
> - Part 5 -- Endpoints configured [x]
>
> The `full_access_as_app` permission already granted to the Entra apps covers all mailboxes
> in the tenant including shared mailboxes -- no additional permissions or consent are required.
> The same BitTitan project and endpoints are reused for shared mailboxes.
>
> **This runbook covers shared mailbox-specific steps only.**

---

## Overview

[Client] has **23 shared mailboxes** in the [Source Tenant] source tenant that must be migrated alongside user mailboxes. The shared mailbox list is in `src/input/shared-mailbox.csv`.

**Key differences from user mailboxes:**

| Aspect | User mailboxes | Shared mailboxes |
|--------|---------------|-----------------|
| M365 licence required | Yes (Business Premium) | No (up to 50 GB without licence) |
| BitTitan licence slot consumed | Yes | Yes -- 23 additional seats required |
| Auto-provisioned in destination | Yes (with user account) | No -- must be created manually before BitTitan can write |
| Delegated access permissions migrated by BitTitan | N/A | No -- must be re-applied manually (see Part 7) |

> **Location4 Branch -- both entries confirmed in scope:**
> The two "Location4 Branch" entries in the shared mailbox CSV are distinct mailboxes:
> - `Location4-old@[client-domain]` (Exchange alias: Location4) -- marked **inactive** in Exchange Admin Center but contains **1.34 GB** of historical data. Last logon 17/03/2026. Migrate to `Location4-old@[destination-tenant].onmicrosoft.com`.
> - `[client]_Location7@[client-domain]` -- the active Location4 Branch mailbox. Migrate to `[client]_Location7@[destination-tenant].onmicrosoft.com`.
>
> Both are included in the PowerShell creation script (Part 2) and the BitTitan mapping CSV (Part 3).

---

## Part 1 -- Get Source PrimarySmtpAddress for Each Shared Mailbox

The CSV file (`src/input/shared-mailbox.csv`) contains UPNs ending in `@[destination-tenant].onmicrosoft.com`. For BitTitan, you need the **PrimarySmtpAddress** -- which is typically `alias@[client-domain]` for shared mailboxes that have the custom domain assigned.

> [x] **Completed 2026-03-19:** Source addresses exported by `Get-SrcSharedMailboxExport.ps1`. Results are in `src/output/shared-mailboxes-inventory/`. The BitTitan mapping CSV was produced as part of this export -- see Part 3.

If you need to re-run this export:

```powershell
# Connect to [Source Tenant] Exchange Online (device login -- no hardcoded UPN)
Connect-ExchangeOnline -Device -ShowBanner:$false

# Get all shared mailboxes with their primary SMTP address
Get-Mailbox -RecipientTypeDetails SharedMailbox -ResultSize Unlimited |
    Select-Object DisplayName, PrimarySmtpAddress, UserPrincipalName |
    Sort-Object DisplayName |
    Export-Csv -Path "shared-mailboxes-source.csv" -NoTypeInformation -Encoding UTF8

Disconnect-ExchangeOnline -Confirm:$false
```

> Use the `PrimarySmtpAddress` column as the **SourceEmail** in the BitTitan mapping CSV (Part 3). The UPN column is for reference only.

---

## Part 2 -- Create Shared Mailboxes in [Client] Exchange Online

Shared mailboxes must exist in the destination before BitTitan can write to them.

> [x] **Completed 2026-03-19:** All 23 shared mailboxes created using `src/m365/Import-DstSharedMailboxes.ps1`. Results are in `src/output/<timestamp>/shared-mailbox-results.csv`.

Use `Import-DstSharedMailboxes.ps1` for this step. The script is idempotent -- safe to re-run if any mailboxes need to be created after a partial failure.

```powershell
# Pilot first (creates Location1 North Branch only -- validate before full run)
pwsh -File .\src\Import-DstSharedMailboxes.ps1 -PilotOnly

# Full run after pilot confirmed (already-created mailboxes are skipped automatically)
pwsh -File .\src\Import-DstSharedMailboxes.ps1
```

The script:
- Creates each mailbox with `New-Mailbox -Shared`
- Sets `HiddenFromGAL` and enables EWS per mailbox
- Outputs a results CSV to `output/<timestamp>/shared-mailbox-results.csv` with status `Created | Skipped | Failed` per row

Verify in Exchange Admin Center -> Recipients -> Shared (23 entries expected).

> **EWS for shared mailboxes:** The org-level `EwsEnabled = True` set in Part 1 of the user mailbox runbook applies to shared mailboxes automatically. No per-mailbox EWS action is required.

---

## Part 3 -- Prepare the Shared Mailbox Mapping CSV

> [x] **Completed 2026-03-19:** The BitTitan mapping CSV was generated automatically by `Get-SrcSharedMailboxExport.ps1` as part of the shared mailbox inventory run.

The ready-to-use file is at:

```
src/output/shared-mailboxes-inventory/bittitan-shared-mapping.csv
```

No manual preparation is required -- use this file directly in Part 4.

> **Note on alias differences:** Several shared mailboxes have different aliases in [Client] compared to the source tenant (e.g. `Location2@[client-domain]` -> `[client]_Location2@...`, `estimating@[client-domain]` -> `[client]_estimating@...`, `Location4@[client-domain]` -> `[client]_Location7@...`). The mapping CSV accounts for all of these correctly. Do not edit it manually unless a specific mailbox address has changed after the inventory was run.

---

## Part 4 -- Add Shared Mailboxes to the Existing BitTitan Project

No new project or endpoints are needed. Add the shared mailboxes to the **existing** mailbox migration project:

1. Open `https://app.bittitan.com` and navigate to the project `[Client] - Mailbox Pre-Stage 1 - Mar 2026`.
2. Click **Add -> Import from CSV**.
3. Upload `src/output/shared-mailboxes-inventory/bittitan-shared-mapping.csv`.
4. Review the preview -- confirm source and destination addresses look correct.
5. Click **Import**.

The shared mailboxes now appear in the project list alongside user mailboxes, with status **Not Started**.

> **Licence check:** Before starting migration, confirm the BitTitan account has enough seats to cover the additional 23 shared mailboxes. Go to **Account -> Licences** (or the BitTitan admin portal) and verify available slots. If insufficient, purchase additional seats before proceeding.

---

## Part 5 -- Run Pre-Stage for Shared Mailboxes
*✅ Completed -- all 23 done; Operations1 + Operations1 [State-1] migrated post-cutover (2026-03-25 / post-cutover)*

Shared mailboxes can be migrated at the same time as user mailboxes, or in a separate batch. To run shared mailboxes separately:

1. In the project mailbox list, **filter or sort** by destination address to identify the shared mailboxes.
2. Select only the shared mailboxes (tick their checkboxes).
3. Click **Start Migration -> Pre-Stage Migration**.
4. Set the date filter to **All data** (no date cutoff) -- same as for user mailboxes.
5. Confirm and click **Start**.

> Shared mailboxes tend to be smaller than user mailboxes and will typically complete faster. Monitor progress on the dashboard.

> **Pre-stage troubleshooting:** 4 mailboxes initially failed with "destination endpoint failed to respond". 2 were resolved by applying MigrationWiz support options (see Part 5.1). Operations1 and Operations1 [State-1] are deferred and must not be included in the cutover batch until they are completed and validated.

---

## Part 5.1 -- Pre-Stage Troubleshooting: "Destination Endpoint Failed to Respond"

### Background

Four shared mailboxes repeatedly failed pre-stage with the error:

> *"This migration has failed because the source or destination endpoint failed to respond."*

The error indicated the **destination** endpoint. Resubmitting without changes did not resolve the issue. 19 other shared mailboxes and all user mailboxes migrated successfully using the same endpoint configuration, ruling out a project-wide auth or permissions problem.

**Diagnostic check (2026-03-25):**

Script `src/m365/Get-DstSharedMailbox-Troubleshooting.ps1` was run against all 4 destination mailboxes (input: `src/input/shared-mailboxes-troubleshooting.csv`). The script connects to [Client] Exchange Online and checks per-mailbox EWS status, recipient type, size limits, and folder count.

| Check | All 4 result |
|---|---|
| Mailbox exists as SharedMailbox | PASS |
| EWSEnabled | PASS (True) |
| MaxSend / MaxReceive size | PASS (org default, >= 50 GB) |
| Folder count > 1000 | PASS (Location1 North: 695, Location1 South: 915, Steel Ops: 22, Steel Ops [State-1]: 22) |

Destination configuration was confirmed clean. The issue is not a misconfiguration.

### Root Cause

MigrationWiz's EWS folder enumeration involves multiple individual API calls. The 15-minute total job window reported in the error message contains these calls, each governed by a separate per-call timeout (default: **5 minutes**). Mailboxes with large folder structures require more round-trips to enumerate all folders. If any single EWS call exceeds 5 minutes, the job fails -- even if the total 15-minute window has not elapsed.

Location1 South (915 destination folders) and Location1 North (695 folders) were most exposed to this, as their partially-migrated destination content required longer folder enumeration on each retry.

### MigrationWiz Support Options

These options are set per mailbox in MigrationWiz:
**Mailbox -> Edit -> Advanced Options -> Support Options -> enter command -> click + -> Save -> Resubmit**

They can be stacked -- set `ExtendedEwsTimeout=1` first; add `InitializationTimeout=4` only if needed.

---

#### ExtendedEwsTimeout=1

**What it does:** Increases the per-EWS-call timeout from **5 minutes to 10 minutes**.

**When to use:**
- The "destination endpoint failed to respond" error appears consistently on the same mailbox
- All destination mailbox config checks pass (EWS enabled, correct type, folder count < 1000)
- This is the **first escalation step** -- try this alone before adding other options

**Important:** This does NOT change the 15-minute total job timeout. It doubles the headroom for each individual EWS call within that window. For mailboxes with many folders requiring multiple round-trips, this is often enough to resolve the timeout.

**Scope:** Apply per mailbox, not project-wide. Applying project-wide would slow the retry of already-completed mailboxes if they are ever resubmitted.

---

#### InitializationTimeout=4

**What it does:** Increases the total job initialisation window from the default (1 hour) to **4 hours**.

Accepted values: `2`, `4`, or `8` (hours). Values above 100 are interpreted as milliseconds.

**When to use:**
- `ExtendedEwsTimeout=1` alone did not resolve the failure after resubmit
- The mailbox has an unusually large folder count (approaching or exceeding 1000 folders) that requires sustained EWS enumeration beyond the default window
- Stack this on top of `ExtendedEwsTimeout=1` rather than using it alone

**Scope:** Per mailbox. Same Advanced Options -> Support Options method as above.

---

### Outcome (2026-03-25)

| Mailbox | Destination address | Folder count | Resolution | Status |
|---|---|---|---|---|
| Location1 North Branch | Location1North@[destination-tenant].onmicrosoft.com | 695 | ExtendedEwsTimeout=1 | Pre-stage complete |
| Location1 South Branch | Location1South@[destination-tenant].onmicrosoft.com | 915 | ExtendedEwsTimeout=1 | Pre-stage complete |
| Operations1 | Operations1@[destination-tenant].onmicrosoft.com | 22 | Deferred → migrated post-cutover | ✅ Complete |
| Operations1 [State-1] | Operations1vic@[destination-tenant].onmicrosoft.com | 22 | Deferred → migrated post-cutover | ✅ Complete |

Location1 North and Location1 South completed pre-stage successfully after `ExtendedEwsTimeout=1` was applied. Operations1 and Operations1 [State-1] were not on the critical path for cutover and were run as a separate batch post go-live — both migrated successfully via MigrationWiz (M1).

### Escalation Path (if still failing)

1. **BitTitan support case** -- attach the CSV output from `Get-DstSharedMailbox-Troubleshooting.ps1` as evidence that destination config is clean. This shifts the investigation to BitTitan's infrastructure team.
2. **Microsoft native cross-tenant migration (`New-MigrationBatch`)** -- last resort fallback. Explicitly supports shared mailboxes without using EWS. Requires Azure app registration on both tenants and MailUser objects at the destination. Higher setup cost; only warranted if MigrationWiz cannot be unblocked after all options are exhausted.

---

## Part 6 -- Validate Shared Mailboxes
*✅ Completed -- all 23 validated*

Once shared mailboxes show **Completed** or **Completed with Errors**:

1. In the BitTitan dashboard, review the error count per shared mailbox. A small number of errors is normal.
2. Spot-check 2-3 shared mailboxes in destination OWA:
   - Sign in as a [Client] admin to `https://outlook.office.com`
   - Open another mailbox (e.g. `Location1North@[destination-tenant].onmicrosoft.com`)
   - Confirm emails are present, folders look correct
3. Confirm the following:

| Check | Target |
|-------|--------|
| Error rate per shared mailbox | < 5% of items |
| Failed shared mailboxes | 0 before cutover |
| Spot-check email content | Destination contains expected historical emails |

> **Permission export already completed.** Source delegated access permissions (Full Access, Send As, Send on Behalf) were exported from the [Source Tenant] tenant by `Get-SrcSharedMailboxExport.ps1`. The output file is at `src/output/shared-mailboxes-inventory/shared-mailbox-permissions.csv`. See Part 7 for the scripts that apply these permissions in [Client].

---

## Part 7 -- Re-Apply Shared Mailbox Permissions in [Client]

### 7.1 Overview

BitTitan migrates **email content only** -- delegated access permissions are not transferred. This part covers re-applying the permissions using two PowerShell scripts.

**Pipeline:**

```
shared-mailbox-permissions.csv   (exported from [Source Tenant] by Get-SrcSharedMailboxExport.ps1)
        |
        v
New-DstSharedMailboxPermissionsCsv.ps1   <-- Step 1: filter (offline, no tenant connection)
        |
        v
dst-shared-mailbox-permissions.csv       (filtered, ready-to-apply)
        |
        v
Set-DstSharedMailboxPermissions.ps1      <-- Step 2: apply (connects to [Client] EXO)
```

### 7.2 Step 1 -- Generate Filtered Permissions CSV (offline)

```powershell
# Run from repo root -- no tenant connection required
pwsh -File .\src\New-DstSharedMailboxPermissionsCsv.ps1
```

**What it does:**
- Reads `src/output/shared-mailboxes-inventory/shared-mailbox-permissions.csv` ([Source Tenant] source)
- Cross-references against `src/input/dst-users-import_v02.csv` and `src/input/shared-mailboxes-import.csv`
- Translates source mailbox addresses to [Client] destinations using `bittitan-shared-mapping.csv`

**Output:**
- `src/input/dst-shared-mailbox-permissions.csv` -- ready-to-apply (3 columns: `SharedMailboxDestination`, `Permission`, `TrusteeDestinationEmail`)
- `src/output/<timestamp>/shared-mailbox-permissions-skipped.csv` -- audit log of every excluded row

**Filtering -- what gets excluded:**

| Excluded reason | Examples |
|---|---|
| `SID` | `S-1-5-21-...` Windows security identifiers |
| `GUID` | `e8fa9b0d-deb1-...` Entra object GUIDs |
| `ExternalAccount` | `partner@[SOURCE-TENANT-DOMAIN]` (different tenant) |
| `DisplayNameTrustee` | `[User]`, `[User]` -- see Part 7.5 |
| `TrusteeNotMigrating` | Users not in [Client] (`VJovicic`, `TMatovu`, `crussell`, `Scali1`-`Scali4`, etc.) |

**Special case:** `erp` alias-only entries (SendOnBehalf rows) are automatically resolved to `erp@[destination-tenant].onmicrosoft.com` -- the `erp` shared mailbox is included in [Client].

### 7.3 Step 2 -- Pilot Run

> [x] **Completed 2026-03-19:** Pilot run executed against Location1 North Branch. Permissions validated in EAC before full run.

Before applying permissions to all mailboxes, validate with one:

```powershell
pwsh -File .\src\Set-DstSharedMailboxPermissions.ps1 `
     -PilotMailbox Location1North@[destination-tenant].onmicrosoft.com
```

**After the pilot run:**
1. Open EAC -> Recipients -> Shared -> Location1 North Branch -> **Manage mailbox delegation**
2. Verify:
   - Full Access: `user`, `MWulf`, `KHaken`, `HMcmullan`, `clandeta`, `SWiggins`, `erp` (7 users)
   - Send As: same set
   - Send on Behalf: `erp`
3. Review `output/<timestamp>/shared-mailbox-permission-results.csv` for any `Failed` rows
4. If all looks correct, proceed to full run

### 7.4 Step 3 -- Full Run (after pilot confirmed)

> [x] **Completed 2026-03-19:** Full permissions run completed via `Set-DstSharedMailboxPermissions.ps1`. All rows applied; results CSV at `src/m365/output/`.

```powershell
pwsh -File .\src\Set-DstSharedMailboxPermissions.ps1
```

- Processes all rows in `src/input/dst-shared-mailbox-permissions.csv`
- **Idempotent** -- permissions already in place are detected and logged as `AlreadyExists`; not re-applied
- Results CSV at `output/<timestamp>/shared-mailbox-permission-results.csv` -- status per row: `Applied | AlreadyExists | Failed`

### 7.5 Manual Permissions (display-name trustees)

Two SendOnBehalf permissions could **not** be resolved automatically because the [Source Tenant] source tenant stored only a display name (no UPN) for the trustee. Apply these manually after the full run:

| Mailbox ([Client]) | Permission | Trustee |
|---|---|---|
| `location1s-wages1@[destination-tenant].onmicrosoft.com` | SendOnBehalf | `user@[destination-tenant].onmicrosoft.com` |
| `location1s-wages2@[destination-tenant].onmicrosoft.com` | SendOnBehalf | `user@[destination-tenant].onmicrosoft.com` |

Apply via EAC (Recipients -> Shared -> mailbox -> Manage mailbox delegation -> Send on behalf -> Add) or via PowerShell:

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

Set-Mailbox -Identity location1s-wages1@[destination-tenant].onmicrosoft.com `
            -GrantSendOnBehalfTo @{Add='user@[destination-tenant].onmicrosoft.com'}

Set-Mailbox -Identity location1s-wages2@[destination-tenant].onmicrosoft.com `
            -GrantSendOnBehalfTo @{Add='user@[destination-tenant].onmicrosoft.com'}

Disconnect-ExchangeOnline -Confirm:$false
```

---


## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-19 | [Admin 2] | Initial version |
| v02 | 2026-03-25 | [Admin 2] | Added Part 5.1 -- troubleshooting detail for EWS timeout failures; updated status to 21/23 complete |
| v03 | 2026-04-09 | [Admin 2] | Post go-live update -- all 23 complete; Steel Ops migrated post-cutover; M6 issues (mismatches, wrong names) noted; permissions completion dates added |
