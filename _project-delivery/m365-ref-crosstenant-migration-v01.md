# Native Cross-Tenant Mailbox Migration — Reference

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | Last-resort fallback reference — Microsoft native `New-MigrationBatch` for shared mailboxes that cannot be migrated via MigrationWiz; not executed in this project |
| **Source tenant** | [Source Tenant] (`[client-domain]`) |
| **Destination tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Related docs** | [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) |
| **Go-live status** | Completed 31 March 2026 (this path not used — MigrationWiz succeeded) |
| **Last updated** | 2026-04-09 |

> **Status note:** MigrationWiz pre-stage failures on 4 shared mailboxes were resolved via
> `ExtendedEwsTimeout=1` support option (see [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md),
> Part 5.1). This native path was not required. It is documented here in case Operations1
> or Operations1 [State-1] cannot be completed via MigrationWiz when they are initialised later,
> or for future reference on similar projects.

---

## 1. What It Is

Microsoft's native cross-tenant mailbox migration is a built-in Exchange Online feature that moves
mailbox content directly between two M365 tenants without any third-party tool. It was introduced
in 2021 and is the only Microsoft-supported method for M365-to-M365 mailbox moves.

**Key characteristics:**

- Uses **Microsoft Graph API / REST** for data transfer -- not EWS. This means the EWS timeout
  issues that affect MigrationWiz do not apply.
- Supports **user mailboxes and shared mailboxes**. Shared mailboxes do not require an Exchange
  Online licence at the destination (same as with MigrationWiz).
- Runs as a **background migration batch** from the source tenant's Exchange Admin Centre or
  PowerShell. Conceptually equivalent to MigrationWiz's pre-stage + full migration passes combined.
- Requires a **per-mailbox migration licence** -- a one-time fee per mailbox being moved. This is
  separate from the MigrationWiz seats already purchased.
- Does **not** migrate delegate permissions (Full Access, Send As, Send on Behalf). These must
  be re-applied manually post-migration -- the same requirement as MigrationWiz.

---

## 2. Native Cross-Tenant vs MigrationWiz

| Aspect | MigrationWiz (BitTitan) | Native Cross-Tenant |
|---|---|---|
| Authentication | Entra app + EWS | Entra app + REST/Graph |
| EWS timeout failures | Yes -- our encountered issue | No -- different protocol |
| Shared mailbox support | Yes | Yes |
| Delegate permissions migrated | No -- manual re-apply | No -- manual re-apply |
| Existing licence cost | Already paid (MigrationWiz seats) | Extra -- per-mailbox migration licence |
| Setup complexity | Low (already configured) | High -- 6-step config on both tenants |
| Migration speed | Parallel, fast | Batch-based, slower |
| Destination object type at migration start | SharedMailbox | Must be MailUser |
| Destination object type after completion | SharedMailbox | SharedMailbox (auto-converted) |
| UI for monitoring | MigrationWiz dashboard | Exchange Admin Centre + PowerShell |
| Retry UI | Yes | No -- PowerShell only |

---

## 3. Prerequisites

### Both tenants

- **Azure app registration** with `Mailbox.Migration` application permission (admin-consented).
  This is a different permission scope from the `full_access_as_app` EWS app used by MigrationWiz
  -- a new app registration is required on each tenant.
- **OrganizationRelationship** configured between the two tenants (bidirectional -- one on each side).

### Source tenant ([Source Tenant])

- Migration endpoint created in Exchange Admin Centre -> Migration -> Endpoints (type: Cross-tenant)
- The endpoint points to the [Client] tenant using [Client]'s app registration credentials

### Destination tenant ([Client])

- OrganizationRelationship pointing back to [Source Tenant]
- For each mailbox being migrated: the destination object must be a **MailUser** (not a SharedMailbox)
  with two specific attributes stamped from the source:
  - `ExchangeGuid` -- must match the source mailbox GUID exactly
  - `LegacyExchangeDN` -- must match the source mailbox DN exactly (added as an X500 proxy address)

### Important: destination object preparation for this project

The mailboxes of concern (Operations1, Operations1 [State-1]) currently exist in [Client] as
`SharedMailbox` objects, created by `Import-DstSharedMailboxes.ps1` on 2026-03-19. The native
cross-tenant process requires them to be `MailUser` objects at the time the batch starts.

**Required steps before running the batch:**
1. Note whether any content has already been migrated to the destination by MigrationWiz.
   If content exists, decide whether to preserve it (manual export) or discard it.
2. Delete the existing destination SharedMailbox.
3. Re-create as a MailUser with `ExchangeGuid` and `LegacyExchangeDN` from the source.
4. Microsoft converts the MailUser back to SharedMailbox automatically when the batch completes.

> **Caution:** Deleting the destination SharedMailbox is irreversible. If MigrationWiz has already
> migrated content into it, that content will be lost unless exported first. For Operations1
> and Operations1 [State-1], no pre-stage was completed via MigrationWiz, so no content exists in
> the destination -- deletion is safe.

---

## 4. Step-by-Step Process

### Step 1 -- Register Azure apps on both tenants

On each tenant (run as Global Admin in Azure portal or via PowerShell):

1. Azure portal -> Entra ID -> App registrations -> New registration
2. Name: e.g. `CrossTenantMigration-Source` ([Source Tenant]) / `CrossTenantMigration-Dest` ([Client])
3. API permissions -> Add -> Microsoft Graph -> Application permissions -> `Mailbox.Migration`
4. Grant admin consent
5. Certificates & secrets -> New client secret -> copy the secret value immediately
6. Record: Application (client) ID, Directory (tenant) ID, Client secret value

### Step 2 -- Configure OrganizationRelationship (both tenants, run separately)

**[Source Tenant] source tenant** (sign in as [Source Tenant] admin):

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

New-OrganizationRelationship `
    -Name "[Source Tenant]-to-StarNewCo" `
    -DomainNames "[destination-tenant].onmicrosoft.com" `
    -MailboxMoveEnabled $true `
    -MailboxMoveCapability RemoteOutbound

Disconnect-ExchangeOnline -Confirm:$false
```

**[Client] destination tenant** (sign in as [Client] admin):

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

New-OrganizationRelationship `
    -Name "StarNewCo-to-[Source Tenant]" `
    -DomainNames "[client-domain]" `
    -MailboxMoveEnabled $true `
    -MailboxMoveCapability RemoteInbound

Disconnect-ExchangeOnline -Confirm:$false
```

### Step 3 -- Create migration endpoint ([Source Tenant] source tenant)

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

# Replace placeholders with actual [Client] app registration values
New-MigrationEndpoint `
    -Name "StarNewCo-CrossTenant" `
    -Type CrossTenant `
    -RemoteTenant "[destination-tenant].onmicrosoft.com" `
    -ApplicationId "<StarNewCo-App-Client-ID>" `
    -RemoteServer "outlook.office.com"

# Verify endpoint was created
Get-MigrationEndpoint -Identity "StarNewCo-CrossTenant"

Disconnect-ExchangeOnline -Confirm:$false
```

### Step 4 -- Prepare destination MailUser objects ([Client] tenant)

Run this for each mailbox being migrated. Example for Operations1:

```powershell
# --- Part A: Collect source attributes (sign in as [Source Tenant] admin) ---
Connect-ExchangeOnline -Device -ShowBanner:$false
$src = Get-Mailbox -Identity "Operations1@[client-domain]"
$srcGuid  = $src.ExchangeGuid.ToString()
$srcLegDN = $src.LegacyExchangeDN
Write-Host "ExchangeGuid : $srcGuid"
Write-Host "LegacyDN     : $srcLegDN"
Disconnect-ExchangeOnline -Confirm:$false

# --- Part B: Recreate destination as MailUser (sign in as [Client] admin) ---
Connect-ExchangeOnline -Device -ShowBanner:$false

# Remove existing SharedMailbox (safe -- no MigrationWiz content present for these 2 mailboxes)
Remove-Mailbox -Identity "Operations1@[destination-tenant].onmicrosoft.com" `
               -Confirm:$false

# Create MailUser
New-MailUser `
    -Name "Operations1" `
    -ExternalEmailAddress "Operations1@[client-domain]" `
    -MicrosoftOnlineServicesID "Operations1@[destination-tenant].onmicrosoft.com" `
    -Password (ConvertTo-SecureString -String "TempPass!$(Get-Random)" -AsPlainText -Force)

# Stamp source ExchangeGuid
Set-MailUser -Identity "Operations1@[destination-tenant].onmicrosoft.com" `
             -ExchangeGuid $srcGuid

# Stamp LegacyExchangeDN as X500 proxy address
Set-MailUser -Identity "Operations1@[destination-tenant].onmicrosoft.com" `
             -EmailAddresses @{Add="X500:$srcLegDN"}

# Verify
Get-MailUser -Identity "Operations1@[destination-tenant].onmicrosoft.com" |
    Select-Object DisplayName, ExchangeGuid, EmailAddresses

Disconnect-ExchangeOnline -Confirm:$false
```

Repeat for `Operations1vic@[destination-tenant].onmicrosoft.com`.

### Step 5 -- Create and start migration batch ([Source Tenant] source tenant)

**Prepare input CSV** (`native-ct-mailboxes.csv`) -- one row per mailbox:

```
SourceEmailAddress,TargetEmailAddress
Operations1@[client-domain],Operations1@[destination-tenant].onmicrosoft.com
Operations1vic@[client-domain],Operations1vic@[destination-tenant].onmicrosoft.com
```

**Create and start the batch:**

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

New-MigrationBatch `
    -Name "StarNewCo-SharedMailboxes-NativeCT" `
    -SourceEndpoint "StarNewCo-CrossTenant" `
    -CSVData ([System.IO.File]::ReadAllBytes(".\native-ct-mailboxes.csv")) `
    -TargetDeliveryDomain "[destination-tenant].onmicrosoft.com" `
    -AutoStart

# Monitor batch status
Get-MigrationBatch -Identity "StarNewCo-SharedMailboxes-NativeCT" |
    Select-Object Status, TotalCount, SyncedCount, FailedCount

# Monitor per-mailbox status
Get-MigrationUser | Where-Object { $_.BatchId -eq "StarNewCo-SharedMailboxes-NativeCT" } |
    Select-Object EmailAddress, Status, PercentComplete, BytesTransferred

Disconnect-ExchangeOnline -Confirm:$false
```

### Step 6 -- Complete the batch

When batch status reaches `Synced` or `SyncedWithErrors`:

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

Complete-MigrationBatch -Identity "StarNewCo-SharedMailboxes-NativeCT"

# Wait for completion -- check status
Get-MigrationBatch -Identity "StarNewCo-SharedMailboxes-NativeCT" | Select-Object Status

Disconnect-ExchangeOnline -Confirm:$false
```

Microsoft automatically converts each destination MailUser to a SharedMailbox on batch completion.

### Step 7 -- Post-migration validation and permission re-apply

**Validate in [Client]:**

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

# Confirm mailboxes are SharedMailbox type
"Operations1@[destination-tenant].onmicrosoft.com",
"Operations1vic@[destination-tenant].onmicrosoft.com" | ForEach-Object {
    Get-Mailbox -Identity $_ | Select-Object DisplayName, RecipientTypeDetails, PrimarySmtpAddress
}

Disconnect-ExchangeOnline -Confirm:$false
```

**Re-apply delegated permissions:**

Use the same pipeline as [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) Part 7:
1. Run `New-DstSharedMailboxPermissionsCsv.ps1` to generate the filtered permissions CSV
2. Run `Set-DstSharedMailboxPermissions.ps1` to apply them in [Client]

---

## 5. Known Limitations

| Limitation | Impact |
|---|---|
| Delegate permissions not migrated | Must re-apply Full Access, Send As, Send on Behalf manually (same as MigrationWiz) |
| Calendar items owned by others may not migrate | Low risk for shared mailboxes (typically not calendar-heavy) |
| No GUI retry for failed items | Errors require PowerShell investigation via Get-MigrationUser |
| Source mailbox must be accessible | Cannot be in litigation hold or soft-deleted state |
| Per-mailbox migration licence | Additional cost beyond MigrationWiz seats already purchased |
| Destination object must be MailUser pre-migration | Requires extra prep step when destination was previously created as SharedMailbox |

---

## 6. Decision Criteria -- When to Use This Path

Use native cross-tenant migration **only** if all of the following apply:

1. MigrationWiz fails repeatedly for the same mailbox after both `ExtendedEwsTimeout=1` and
   `InitializationTimeout=4` have been applied
2. The BitTitan support case has not resolved the issue within an acceptable timeframe
3. The mailbox content is required before cutover (i.e. it cannot simply be deferred further)

**When NOT to use it:**
- For 1-2 stragglers very close to cutover, a manual PST export from Outlook and network upload
  to the destination tenant is faster than setting up the full cross-tenant infrastructure
- If the mailboxes are genuinely low priority and can remain deferred, wait for the BitTitan
  ticket resolution rather than adding infrastructure complexity

---

