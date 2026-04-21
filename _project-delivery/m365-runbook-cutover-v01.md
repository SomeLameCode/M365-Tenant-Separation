# Runbook — M365 Cutover and Post-Migration

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | Operational runbook for the pilot phase, MX cutover day, cutover week delta passes, post-migration validation, and post-go-live monitoring |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Primary domain** | `[client-domain]` |
| **Target cutover date** | 31 March 2026 (MX switch) |
| **Go-live status** | Completed 31 March 2026 |
| **Related runbooks** | [`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md) · [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) · [`m365-runbook-bittitan-onedrive-prestage-v02.md`](m365-runbook-bittitan-onedrive-prestage-v02.md) · [`m365-runbook-bittitan-sharepoint-prestage-v02.md`](m365-runbook-bittitan-sharepoint-prestage-v02.md) |
| **Last updated** | 2026-04-09 |

---

## Risk Register

| # | Risk | Status | Mitigation |
|---|------|--------|-----------|
| R1 | `[client-domain]` domain release delayed — blocks DNS/MX cutover and UPN updates | ✅ Completed — domain released from [Source Tenant] and verified in [Client] on 2026-03-31 | Begin domain release coordination immediately; use `.onmicrosoft.com` interim UPNs during pre-stage |
| R2 | Mailbox permissions (1,214 entries) not recreated post-migration — shared mailbox access broken for affected users | ✅ Completed — permissions applied 2026-03-19 via `Set-DstSharedMailboxPermissions.ps1`; issues encountered: faulty churn data caused shared mailbox mismatches and wrong display names; names corrected via email aliases; mismatched mailboxes required resend | Schedule dedicated permission recreation pass post-cutover; source CSV is `src/output/mailbox-permissions.csv` |
| R3 | MX TTL not reduced ≥48h before cutover — mail delivery gap extends beyond 5 minutes if rollback is needed | ✅ Completed — TTL reduced to 300s at Netregistry before cutover day | Reduce TTL to 300s at Netregistry by 2026-03-29/30; verify before cutover day |
| R4 | Per-user OneDrive not 100% complete before device reset — data loss | ❌ Gate not enforced — written acknowledgements not obtained before device resets; rollout proceeded without formal per-user confirmation (same deviation as EPM D08) | Do not authorise any device reset without MigrationWiz 100% confirmation + written user acknowledgement |
| R5 | ERP SMTP relay not updated post-cutover — ERP email integration breaks silently | ✅ Completed — ERP SMTP relay repointed to `smtp.office365.com:587` post-cutover | Identify all SMTP relay and email integration points in ERP; repoint to `smtp.office365.com:587` post-MX switch |
| R6 | Mobile numbers missing for SMS MFA enrolment — some users cannot complete MFA at cutover | ✅ Resolved at cutover — go-live completed 31 March 2026; MFA enrolment issues addressed at time of user sign-in | Collect missing mobile numbers before rollout week; issue Temporary Access Pass for affected users at cutover |

---

## Pre-Cutover Gates

All items below must be confirmed before proceeding to pilot execution. Do not proceed if any gate is open.

### Identity and Tenant

- [x] `[client-domain]` released from [Source Tenant] tenant and verified in [Client] admin centre
- [x] All ~63 user UPNs updated from `.onmicrosoft.com` to `@[client-domain]`
- [x] All user accounts enabled and M365 Business Premium licences assigned (0 errors in `Grp-M365-BusinessPremium`)
- [x] MFA Registration Campaign active (zero-snooze); confirmed via Entra → Security → Authentication methods → Registration campaign

### BitTitan Pre-Stage Confirmation

- [x] User mailbox pre-stage pass complete — 0 failed items, error rate < 5% ✅ *done 2026-03-24*
- [x] OneDrive pre-stage pass complete — 0 failed items, error rate < 5% ✅ *done 2026-03-24*
- [x] Shared mailbox pre-stage complete — all 23 done; Operations1 + Operations1 [State-1] deferred but eventually migrated (M1)
- [x] Operations1 and Operations1 [State-1] pre-stage completed (post-cutover; migrated successfully via MigrationWiz)

### SharePoint Pre-Stage

- [x] Migration admin added as Site Collection Admin on all 11 destination Team sites
- [x] BitTitan Shared Document licences confirmed active (15 licences for 15 library line items)
- [x] Credentials verified (no licence consumed); pre-stage pass executed for all 15 line items; all 10 sites migrated — 2 required manual content migration (D-026)

### DNS

- [x] MX TTL reduced to ≤300s at Netregistry — confirmed at least 48h before cutover day
- [x] SPF record updated: `v=spf1 include:spf.protection.outlook.com -all` (removes Mimecast/Exclaimer)
- [x] DKIM selectors published: `selector1._domainkey.[client-domain]` and `selector2._domainkey.[client-domain]`
- [x] DMARC record updated: `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100`
- [x] All records verified via `src/m365/dns_check.bat` or `nslookup`

### User Readiness

- [x] User communication sent to all users: new login URL (`https://office.com`), UPN (`@[client-domain]`), password reset via SSPR, MFA SMS enrolment instructions
- [x] Mobile numbers confirmed for all users (R6 — resolved at cutover)
- [x] Helpdesk briefed on post-cutover issues: login failures, MFA prompts, password resets

---

## Phase 4 — Pilot Migration

> **Post go-live note:** No dedicated pilot wave was executed. The project proceeded directly to production rollout on 31 March 2026 without a separate pilot phase. This was a process deviation from the planned approach.

### 4.1 Pilot user selection

Select 5–10 users from IT staff and willing early adopters. Avoid selecting users with complex shared mailbox dependencies for the pilot.

Record pilot users: *(complete before executing)*

| User | UPN | Mailbox item ID | OneDrive item ID |
|------|-----|-----------------|-----------------|
| | | | |

### 4.2 Execute pilot mailbox delta pass

1. Open MigrationWiz → Mailbox project → Items
2. Filter to pilot users; select all pilot user items
3. Click **Start Migration** → Delta migration
4. Monitor progress; confirm all pilot items complete with 0 failed, error rate < 5%
5. Note completion time: _______________

### 4.3 Execute pilot OneDrive delta pass

1. MigrationWiz → OneDrive project → Items
2. Filter to pilot users; select all pilot user items
3. Click **Start Migration** → Delta migration
4. Monitor progress; confirm all pilot items complete with 0 failed, error rate < 5%
5. Note completion time: _______________

### 4.4 Per-user pilot validation

For each pilot user, complete all checks:

| Check | Method | Expected result |
|-------|--------|----------------|
| Login to [Client] M365 | Navigate to `https://office.com`; sign in with `@[client-domain]` UPN | Login succeeds; MFA SMS prompt appears and completes |
| MFA SMS enrolment | Verify SMS code received on registered mobile and accepted | MFA completes; no error |
| Send email — internal | Send test email to another migrated user via Outlook Web | Delivered within 2 minutes |
| Receive email — internal | Request test email from another migrated user | Received in Inbox |
| Calendar and contacts | Open Calendar and Contacts in Outlook Web | Calendar appointments and contacts from [Source Tenant] visible |
| OneDrive accessible | Open OneDrive via `https://office.com` portal | Files present; no errors |
| Shared mailbox access (if applicable) | Open shared mailbox in OWA → Add shared mailbox | Shared mailbox opens; content visible |
| Password reset via SSPR | Navigate to `https://passwordreset.microsoftonline.com` | User can trigger reset without admin |

Record pilot validation results: *(complete before sign-off)*

| User | Login | MFA | Email send | Email receive | Calendar | OneDrive | Shared MB | Pass/Fail |
|------|-------|-----|-----------|--------------|----------|----------|-----------|-----------|
| | | | | | | | | |

### 4.5 Pilot sign-off

Obtain written sign-off from [Client] authorised representative confirming pilot validation is satisfactory and production rollout is approved to proceed.

Sign-off obtained: _______________  Date: _______________

---

## Phase 5 — DNS Pre-Cutover

> These steps must be completed at Netregistry **at least 48 hours before Day 1 of the cutover week** (i.e., by 2026-03-29 if cutover is 2026-03-31).

### 5.1 Reduce MX TTL

1. Log in to Netregistry DNS management for `[client-domain]`
2. Locate the MX record(s): currently pointing to `au-smtp-inbound-1.mimecast.com` and `au-smtp-inbound-2.mimecast.com`
3. Change the TTL on all MX records to **300 seconds** (5 minutes)
4. Save — do not change the MX value yet; only the TTL
5. Verify TTL reduction has propagated: `nslookup -type=MX [client-domain]`
   - Expected: TTL ≤ 300s; MX value still pointing to Mimecast (unchanged)

Confirmed TTL reduced: _______________  Date/time: _______________

### 5.2 Pre-publish SPF, DKIM, and DMARC (can be done before MX switch)

These records can be published before the MX switch — they do not cause mail delivery issues if published early.

**SPF** — replace the existing Mimecast/Exclaimer TXT record:
- Delete: `v=spf1 ip4:[IP-RANGE] include:_netblocks.mimecast.com include:spf.exclaimer.net ~all`
- Add: `v=spf1 include:spf.protection.outlook.com -all`

**DKIM** — retrieve selector values from Exchange admin centre:
1. Exchange admin centre → Settings → Email authentication → DKIM → `[client-domain]` → Enable DKIM
2. Copy the CNAME values for `selector1` and `selector2`
3. In Netregistry DNS: create two CNAME records:
   - `selector1._domainkey.[client-domain]` → *(value from Exchange admin centre)*
   - `selector2._domainkey.[client-domain]` → *(value from Exchange admin centre)*

**DMARC** — update the existing record to add `rua` tag:
- Replace existing `v=DMARC1; p=none;` with: `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100`

Verify all three via `src/m365/dns_check.bat` or:
```
nslookup -type=TXT [client-domain]
nslookup -type=CNAME selector1._domainkey.[client-domain]
nslookup -type=TXT _dmarc.[client-domain]
```

Confirmed records published: _______________  Date/time: _______________

---

## Phase 6 — Cutover Week

### 6.1 Day 1 — MX cutover (2026-03-31)

> **Prerequisite:** All pre-cutover gates confirmed. Pilot sign-off obtained. MX TTL ≤300s confirmed ≥48h prior.

**Step 1 — Run Day 1 delta passes (before MX switch)**

Run mailbox and OneDrive delta passes for Day 1 batch users before switching MX, to minimise data gap:

1. MigrationWiz → Mailbox project → select Day 1 batch users → Start Migration → Delta
2. MigrationWiz → OneDrive project → select Day 1 batch users → Start Migration → Delta
3. Wait for both to complete; confirm 0 failed items

**Step 1B — Release `[client-domain]` from [Source Tenant] and add to [Client]**

> **Timing:** Run AFTER Step 1 delta passes complete. BitTitan identifies source mailboxes by
> their current `@[client-domain]` address -- changing UPNs before the delta breaks the
> migration mapping.

This step changes all [Source Tenant] AD user UPNs and primary SMTP addresses from `@[client-domain]`
to `@[source-tenant-domain]` so the domain can be released to [Client].

**1. Dry run first -- review planned changes (no modifications made):**

Run from a [Source Tenant] domain-joined machine or directly on the DC (ActiveDirectory RSAT module required):

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\src\m365\Set-SrcUPNsForDomainRelease.ps1
```

Review `output\<timestamp>\[source-tenant]-upn-change-results.csv`:
- All `@[client-domain]` users should show `DryRun` status with correct new UPNs
- `NotFound` rows are shared mailboxes -- handled manually in sub-step 4 below
- `Skipped` rows are users already on `@[source-tenant-domain]` (user, user, location1n-wages) -- correct

**2. Apply changes:**

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\src\m365\Set-SrcUPNsForDomainRelease.ps1 -Commit
```

Confirm all rows show `Changed` or `AlreadyChanged`. Any `Failed` rows must be resolved before proceeding.

**3. Trigger AD Connect delta sync** (run on the AD Connect server):

```powershell
Start-ADSyncSyncCycle -PolicyType Delta
```

Wait ~15 minutes, then verify in [Source Tenant] Entra admin centre → Users → All users:
confirm 0 users have `@[client-domain]` as their UPN.

Sync verified: _______________  Time: _______________

**4. Change shared mailbox primary addresses** (Exchange Online admin centre -- manual):

The script does not touch shared mailboxes (cloud-only Exchange Online objects). For each
`NotFound` row in the results CSV:

Exchange admin centre → Recipients → Mailboxes → select mailbox → Email address tab:
- Remove the `@[client-domain]` primary address
- Add `localpart@[source-tenant-domain]` and set as primary

Shared mailboxes updated: _______________  Count: _______________

**5. Remove `[client-domain]` from [Source Tenant] tenant:**

[Source Tenant] Entra admin centre → Custom domain names → `[client-domain]` → Remove domain

> The removal will fail if any object (user, group, shared mailbox, contact) still has
> `@[client-domain]` in any address field. If it fails, use the error details to
> identify the remaining object and clear it.

Domain removed from [Source Tenant]: _______________  Time: _______________

**6. Add `[client-domain]` to [Client] tenant:**

[Client] Entra admin centre → Custom domain names → Add custom domain → `[client-domain]`

Verify ownership via DNS TXT record at Netregistry, then set as primary domain.

Domain verified in [Client]: _______________  Time: _______________

**7. Update [Client] user UPNs to `@[client-domain]`:**

Run from the repo root. Always dry run first, then single user, then full.

```powershell
# Dry run -- review all planned changes
pwsh -ExecutionPolicy Bypass -File .\src\m365\Set-DstUserUPNs.ps1

# Single user -- validate one account end-to-end before full run
pwsh -ExecutionPolicy Bypass -File .\src\m365\Set-DstUserUPNs.ps1 `
    -SingleUser "jsmith@[destination-tenant].onmicrosoft.com" -Commit

# Full run -- apply to all users
pwsh -ExecutionPolicy Bypass -File .\src\m365\Set-DstUserUPNs.ps1 -Commit
```

Verify in Entra admin centre: Users → All users → confirm 0 users with
`@[destination-tenant].onmicrosoft.com` UPN remaining.

All [Client] UPNs updated: _______________  Time: _______________

---

**Step 2 — Switch MX record at Netregistry**

1. Log in to Netregistry DNS management for `[client-domain]`
2. Delete both Mimecast MX records (`au-smtp-inbound-1` and `au-smtp-inbound-2`)
3. Add new MX record: `[client]-com-au.mail.protection.outlook.com` — Priority: **0** — TTL: **300**
4. Save

MX switch time: _______________

**Step 3 — Verify MX propagation**

```
nslookup -type=MX [client-domain]
```

Expected: `[client]-com-au.mail.protection.outlook.com` (priority 0). Repeat every 5 minutes until confirmed.

MX confirmed propagated: _______________  Time: _______________

**Step 4 — Activate [Source Tenant] forwarding rule** (for users not yet migrated on Day 1)

In [Source Tenant] Exchange admin centre, create a mail flow rule to forward incoming mail for unmigrated users to their [Client] address. This ensures mail received at [Source Tenant] EOP during the rollout week is forwarded to [Client].

Forwarding rule active: _______________

**Step 5 — Confirm inbound mail flow**

Send a test email from an external address (e.g., personal Gmail) to a migrated [Client] user:
- Expected: delivered to [Client] mailbox within 5 minutes of MX propagation

Inbound confirmed: _______________  Time: _______________

**Step 6 — Confirm outbound mail flow**

Have a migrated [Client] user send a test email to an external address via OWA:
- Expected: delivered to external inbox; check email headers — `spf=pass`, `dkim=pass`

Outbound confirmed: _______________  Time: _______________

**Step 7 — Validate Day 1 batch users**

For each Day 1 user, complete the per-user validation checklist (same checks as pilot validation — Section 4.4).

### 6.2 Days 2–5 — Daily migration batches

Repeat the following for each daily batch of users:

1. **Run delta passes:** MigrationWiz → Mailbox project → select batch users → Start Migration → Delta. Repeat for OneDrive project.
2. **Wait for completion:** 0 failed items, error rate < 5%
3. **Confirm OneDrive hard gate per user (R4):**
   - [x] MigrationWiz OneDrive item shows 100% complete, 0 items remaining
   - [x] User logs in to [Client] OneDrive and confirms files are present
   - [ ] Written user acknowledgement obtained (on file before any device reset is authorised)
   > **Post go-live note:** Gate not enforced in production — written acknowledgements were not collected before device resets proceeded (same deviation as EPM D08).
4. **Per-user validation:** complete all checks in Section 4.4 for each user in the batch
5. **Update daily batch log:**

| Date | Batch | Users | Mailbox delta | OneDrive delta | Validated | Notes |
|------|-------|-------|---------------|----------------|-----------|-------|
| | | | | | | |

### 6.3 End-of-week confirmation

By end of rollout week (Friday, 2026-04-04):

- [x] All ~63 users migrated and validated — completed 31 March 2026
- [ ] All per-user OneDrive hard gate acknowledgements on file — not enforced (see R4 note)
- [x] 0 failed MigrationWiz items across all users — BitTitan unreliable throughout; mopup passes required (M7)
- [x] No P1 issues open

---

## Phase 7 — Post-Migration

### 7.1 Mailbox permissions recreation (R2 — high-effort item)

> **Post go-live note:** Permissions applied 2026-03-19 via `Set-DstSharedMailboxPermissions.ps1`. Issues encountered during cutover week (M6): faulty churn data caused shared mailbox mismatches and incorrect display names. Display names were corrected by adding email aliases; mismatched mailboxes required content to be resent.

**Source file:** `src/output/mailbox-permissions.csv` (1,214 entries)

This file contains all Full Access and Send As permissions from the [Source Tenant] source tenant. These must be recreated manually in [Client] Exchange Online.

```powershell
Connect-ExchangeOnline -Device -ShowBanner:$false

$permissions = Import-Csv "src/output/mailbox-permissions.csv"
foreach ($entry in $permissions) {
    if ($entry.AccessRights -eq "FullAccess") {
        Add-MailboxPermission -Identity $entry.Identity `
            -User $entry.User `
            -AccessRights FullAccess `
            -InheritanceType All -AutoMapping $true `
            -Confirm:$false
    }
    elseif ($entry.AccessRights -eq "SendAs") {
        Add-RecipientPermission -Identity $entry.Identity `
            -Trustee $entry.User `
            -AccessRights SendAs `
            -Confirm:$false
    }
}
```

> Adapt the column names to match the actual CSV headers exported by `Get-SrcMailboxInventory.ps1`. Spot-check 10–15 entries in Exchange admin centre after running to confirm permissions applied correctly.

Permissions recreation confirmed complete: Set-DstSharedMailboxPermissions.ps1  Date: 2026-03-19

### 7.2 Shared mailbox validation

For each of the 23 shared mailboxes, confirm that all delegated users can:
1. Open the shared mailbox in OWA (Full Access)
2. Send email as the shared mailbox address (Send As)

If a user cannot access a shared mailbox, check permissions via:
```
Get-MailboxPermission -Identity "sharedmailbox@[client-domain]" | Where-Object { $_.User -notlike "NT AUTHORITY*" }
```

### 7.3 ERP SMTP relay update (R5)

Update the ERP system's (Pronto) SMTP relay configuration to point to [Client]:
- SMTP host: `smtp.office365.com`
- Port: 587
- Encryption: STARTTLS
- Authentication: ERP service account UPN and password (`erp@[client-domain]` or equivalent)

After updating, send a test transaction email from ERP and confirm receipt.

ERP SMTP relay updated: Completed  Date: 2026-03-31 (post-MX switch)

### 7.4 Remove [Source Tenant] forwarding rule

Once all users are migrated and validated, remove the forwarding rule from [Source Tenant] Exchange:

[Source Tenant] Exchange admin centre → Mail flow → Rules → find the forwarding rule → Delete

> Do not remove the forwarding rule until all users are confirmed migrated. Removing it prematurely will cause mail delivery failures for any users still on [Source Tenant].

Forwarding rule removed: _______________  Date: _______________

### 7.5 Mimecast decommission

Coordinate with [Source Tenant] IT to decommission Mimecast (this is a [Source Tenant]-side action — [Client] does not use Mimecast):

- [ ] Mimecast inbound routes disabled (after MX switch confirmed stable)
- [ ] Outbound smart host connector removed from [Source Tenant] Exchange (Mimecast no longer in outbound path)
- [ ] Mimecast journaling and archiving rules reviewed and disabled
- [ ] Mimecast subscription cancellation coordinated between [Client] and [Source Tenant] IT

Mimecast decommissioned: _______________  Date: _______________

### 7.6 DMARC policy progression

Update the DMARC record progressively after confirming mail flow is stable:

| Timing | Action | DNS value |
|--------|--------|-----------|
| Go-live | No change — `p=none` monitoring | `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100` |
| +2 weeks | Update to quarantine (partial) | `v=DMARC1; p=quarantine; pct=25; rua=mailto:dmarc-reports@[client-domain]` |
| +3 weeks | Increase coverage | `v=DMARC1; p=quarantine; pct=100; rua=mailto:dmarc-reports@[client-domain]` |
| +4 weeks | Enforce reject | `v=DMARC1; p=reject; pct=100; rua=mailto:dmarc-reports@[client-domain]` |

Review DMARC aggregate reports (rua emails to `dmarc-reports@[client-domain]`) before each escalation step to confirm no legitimate mail is being affected.

### 7.7 DKIM and SPF validation (external check)

Run MXToolbox checks after cutover:
- SPF: `mxtoolbox.com/SuperTool.aspx` → SPF lookup → `[client-domain]`
- DKIM: DKIM lookup → selector: `selector1`, domain: `[client-domain]`
- DMARC: DMARC lookup → `[client-domain]`
- Blacklist: Email blacklist check → `[client-domain]`

All checks pass: _______________  Date: _______________

---

## Post-Go-Live Monitoring (First 7 Days)

Monitor the following daily for the first 7 days post-cutover:

- [x] **Mail flow** — Exchange admin centre → Mail flow → Message trace; check inbound and outbound volume each morning; investigate any NDR spikes
- [x] **Bounce/NDR review** — note any NDR error codes reported by users; investigate via message trace
- [ ] **Quarantine** — Defender portal → Quarantine; release legitimate mail; adjust EOP allow list if needed
- [ ] **DMARC reports** — check `dmarc-reports@[client-domain]` inbox daily for aggregate reports
- [ ] **Defender for Office 365 alerts** — security.microsoft.com → Incidents and alerts; check for High/Critical alerts
- [x] **Shared mailbox access complaints** — confirm all delegated users can access shared mailboxes after permissions recreation

7-day monitoring completed: _______________  Date: _______________

**Sign-off — production migration complete:**

User sign-off obtained from [Client]: _______________  Date: _______________

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — cutover runbook derived from m365-tracker-v01.md Phases 4–7 and Key Risks |
| v02 | 2026-03-31 | [Admin 2] | Added Step 1B — [Source Tenant] domain release procedure (Set-SrcUPNsForDomainRelease.ps1 + AD Connect sync + EXO shared mailbox cleanup + [Client] UPN update) |
| v03 | 2026-04-09 | [Admin 2] | Post go-live update — actual status recorded for all risks and gates; pilot deviation noted; M6 mailbox issues documented; BitTitan reliability issues noted (M7) |
