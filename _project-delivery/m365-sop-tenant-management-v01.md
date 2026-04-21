# SOP — [Client] M365 Tenant Management (Post Go-Live)

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Primary domain** | `[client-domain]` |
| **Audience** | IT administrator responsible for ongoing M365 management |
| **Design reference** | [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) |
| **Runbook references** | [`m365-runbook-bittitan-mailbox-user-v01.md`](m365-runbook-bittitan-mailbox-user-v01.md) · [`m365-runbook-bittitan-mailbox-shared-v02.md`](m365-runbook-bittitan-mailbox-shared-v02.md) · [`m365-runbook-bittitan-onedrive-prestage-v02.md`](m365-runbook-bittitan-onedrive-prestage-v02.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

This SOP covers day-to-day and periodic M365 administration for [Client] following go-live. It assumes the domain `[client-domain]` has been verified in the tenant, all users are migrated, and mail is flowing via Exchange Online Protection.

---

## Quick Reference — Key Objects

| Object | Type | Purpose |
|--------|------|---------|
| `Grp-M365-BusinessPremium` | Entra Security Group | M365 Business Premium licence assignment — group-based licensing; add new users here |
| `MigrationWiz – [Client] Destination` | Entra App Registration | BitTitan destination endpoint auth; **client secret expires 2026-12-09** — renew by 2026-11-09 |
| `MigrationWiz – [Source Tenant] Source` | Entra App Registration | BitTitan source endpoint auth ([Source Tenant] tenant) — leave in place until migration sign-off |
| `[client]-com-au.mail.protection.outlook.com` | MX endpoint | [Client] Exchange Online inbound mail endpoint |
| `smtp.office365.com` (port 587, STARTTLS) | SMTP relay | Outbound relay for ERP and any application that sends mail |
| `v=spf1 include:spf.protection.outlook.com -all` | SPF record | Authorised sender record for `[client-domain]` |
| `selector1._domainkey` / `selector2._domainkey` | DKIM CNAMEs | DKIM signing selectors — managed in Exchange admin centre → Email authentication |
| `_dmarc.[client-domain]` | DMARC record | `p=none` at go-live; progress to `p=quarantine` then `p=reject` (see Section 8) |

---

## 1. User Lifecycle

### 1.1 New user

1. Create the user account in Entra admin centre → Users → New user
   - UPN format: `[firstname].[lastname]@[client-domain]`
   - Set a temporary password; require change on first login
2. Add the user to `Grp-M365-BusinessPremium` — this triggers M365 Business Premium licence assignment automatically via group-based licensing
3. Allow 5–10 minutes for licence provisioning; check Entra → Groups → `Grp-M365-BusinessPremium` → Licenses for errors
4. Pre-provision the user's OneDrive (see Section 5.1)
5. Confirm MFA enrolment is enforced — the Registration Campaign (zero-snooze) will prompt the user on first login
6. For devices: follow the EPM onboarding SOP (`epm-sop-device-management-v01.md`)

### 1.2 Offboarding a user

1. **Block sign-in immediately:** Entra admin centre → Users → select user → Edit properties → Block sign-in → Yes → Save
2. **Revoke active sessions:** Entra admin centre → Users → select user → Revoke sessions
3. **Preserve mailbox data:** The mailbox becomes an Inactive Mailbox automatically after the account is deleted (if a retention policy applies). Before deleting the account, decide with the manager whether mail should be forwarded or the mailbox converted to Shared.
   - To forward mail: Exchange admin centre → Mailboxes → select user → Manage email apps → add forwarding address
   - To convert to Shared: Exchange admin centre → Mailboxes → select user → Convert to Shared Mailbox
4. **Preserve OneDrive data:** A Global Admin can access the user's OneDrive for up to 30 days after account deletion. Download or transfer files if needed before deleting the account.
5. **Remove licence:** Remove user from `Grp-M365-BusinessPremium` to free the M365 Business Premium licence for reassignment
6. **Delete account:** Entra admin centre → Users → select user → Delete user (soft-deleted; recoverable for 30 days)
7. **Device:** Follow device offboarding steps in `epm-sop-device-management-v01.md` (Section 2)

### 1.3 Licence management

All M365 Business Premium licences are assigned via the `Grp-M365-BusinessPremium` group. Do not assign licences directly to individual users — this bypasses the group-based model and creates inconsistency.

- **Check current licence count:** Microsoft 365 admin centre → Billing → Your products → Microsoft 365 Business Premium → view assigned vs available
- **Add licences:** Microsoft 365 admin centre → Billing → Your products → select licence → Buy licences
- **Check for assignment errors:** Entra admin centre → Groups → `Grp-M365-BusinessPremium` → Licenses → review the assignment error table (common cause: no licences available)

---

## 2. Mailbox Management

### 2.1 Shared mailbox access

Shared mailboxes in [Client] were migrated from [Source Tenant] using BitTitan. There are 23 shared mailboxes. To grant or revoke access:

**Grant Full Access (allows open-as in Outlook/OWA):**
```
Connect-ExchangeOnline -Device -ShowBanner:$false
Add-MailboxPermission -Identity "sharedmailbox@[client-domain]" `
    -User "user@[client-domain]" `
    -AccessRights FullAccess -InheritanceType All -AutoMapping $true
```

**Grant Send As (allows sending as the shared mailbox address):**
```
Add-RecipientPermission -Identity "sharedmailbox@[client-domain]" `
    -Trustee "user@[client-domain]" `
    -AccessRights SendAs -Confirm:$false
```

**Revoke access:**
```
Remove-MailboxPermission -Identity "sharedmailbox@[client-domain]" `
    -User "user@[client-domain]" `
    -AccessRights FullAccess -Confirm:$false
Remove-RecipientPermission -Identity "sharedmailbox@[client-domain]" `
    -Trustee "user@[client-domain]" `
    -AccessRights SendAs -Confirm:$false
```

> The 1,214 mailbox permission entries from `src/output/mailbox-permissions.csv` were recreated post-migration. If a user reports unexpected loss of access to a shared mailbox, compare the current permissions against this CSV as a baseline.

### 2.2 Creating a new shared mailbox

Exchange admin centre → Recipients → Shared → Add a shared mailbox → fill in display name and email address.

After creation, add members via the mailbox properties → Delegates tab, or use the PowerShell commands in Section 2.1.

### 2.3 Distribution groups

Distribution groups are managed in Exchange admin centre → Recipients → Groups. To create a new distribution group:

Exchange admin centre → Groups → Add a group → Distribution → configure name, alias, and members.

Alternatively via PowerShell:
```
Connect-ExchangeOnline -Device -ShowBanner:$false
New-DistributionGroup -Name "GroupName" -Alias "groupalias" `
    -PrimarySmtpAddress "groupalias@[client-domain]" `
    -Members @("user1@[client-domain]","user2@[client-domain]")
```

### 2.4 Mailbox size limits

The current EWS mailbox size limit is **150 MB** (raised from default during pre-stage). After go-live, if users exceed their mailbox quota, expand via:

```
Connect-ExchangeOnline -Device -ShowBanner:$false
Set-Mailbox -Identity "user@[client-domain]" `
    -IssueWarningQuota 40GB -ProhibitSendQuota 45GB -ProhibitSendReceiveQuota 50GB
```

> M365 Business Premium includes 50 GB mailbox storage per user by default. The 150 MB EWS limit applied during migration (for BitTitan compatibility) does not affect Outlook/OWA client access — it only affects EWS-based access (BitTitan). It can be reverted post-migration if needed.

---

## 3. MFA and Conditional Access

### 3.1 Checking MFA registration status

Entra admin centre → Users → select user → Authentication methods

To export MFA registration status for all users:
```
Connect-MgGraph -Scopes 'UserAuthenticationMethod.Read.All' -NoWelcome
Get-MgReportAuthenticationMethodUserRegistrationDetail | Select-Object UserDisplayName, IsRegistered, MethodsRegistered
```

### 3.2 Resetting MFA for a user (lost phone or new number)

Entra admin centre → Users → select user → Authentication methods → delete the existing SMS/Phone method → the user will be prompted to re-enrol on next login (Registration Campaign enforces zero-snooze).

Alternatively, issue a **Temporary Access Pass** for one-time login without MFA:

Entra admin centre → Users → select user → Authentication methods → Add authentication method → Temporary Access Pass → set a short expiry (e.g., 1 hour).

### 3.3 Conditional Access policy

The CA policy **"Require MFA — All Users"** was deployed in **Report-only** mode at go-live. This means it logs what would have been enforced but does not block access.

**To switch to Enforcement mode** (after confirming all users are MFA-registered):

Entra admin centre → Security → Conditional Access → find "Require MFA — All Users" → Policy state → change Report-only → On → Save

> Do not switch to Enforcement mode until all users have successfully completed MFA registration. A user locked out by CA without a registered method cannot self-recover — they will need a Temporary Access Pass (Section 3.2).

### 3.4 Self-Service Password Reset (SSPR)

SSPR is enabled for all users. Users can reset their own password at `https://passwordreset.microsoftonline.com`. If SSPR fails (user has no authentication method registered), reset the password manually:

Entra admin centre → Users → select user → Reset password → let system generate a temporary password → share with user securely.

---

## 4. Exchange Online Health

### 4.1 Mail flow check (daily)

Exchange admin centre (`admin.exchange.microsoft.com`) → Mail flow → Message trace

Run a message trace to confirm inbound and outbound mail is flowing:
- Inbound: search for messages to any `@[client-domain]` address in the last hour
- Outbound: search for messages from any `@[client-domain]` address in the last hour

### 4.2 NDR investigation

If users report bounced mail (NDR — Non-Delivery Report):

1. Obtain the full NDR from the user (forward the bounce email to you)
2. Note the error code (e.g., `550 5.4.1` = recipient not found; `421 4.4.2` = connection issue)
3. Exchange admin centre → Mail flow → Message trace → search by sender/recipient and time → view the trace detail
4. Common causes and fixes:

| NDR code | Cause | Fix |
|----------|-------|-----|
| `550 5.1.1` | Recipient address does not exist | Verify the recipient mailbox exists; check for typo |
| `550 5.7.1` | Sending domain rejected (SPF/DMARC failure) | Check SPF and DKIM records via MXToolbox; check Section 8 |
| `421 4.4.2` | Network/connection issue to remote MX | Transient — retry usually resolves; if persistent, check EOP connector status |
| `550 5.4.1` | Recipient not found in this tenant | Check the address exists in Exchange admin centre; verify UPN was updated to `@[client-domain]` |

### 4.3 EOP connector status

Exchange admin centre → Mail flow → Connectors

The new tenant does not use custom inbound connectors (mail flows directly via EOP). If a connector was created for ERP SMTP relay, verify:
- Connector type: On-premises → Microsoft 365
- TLS required: Yes
- Certificate domain matches the ERP server's sending domain

### 4.4 Quarantine review

Microsoft 365 Defender portal (`security.microsoft.com`) → Email and collaboration → Review → Quarantine

Review quarantined messages weekly. Release any legitimate messages that were incorrectly quarantined. If a legitimate sender is being blocked, add them to the **Allow list** in EOP:

Security portal → Policies and rules → Threat policies → Anti-spam → select the inbound policy → Allowed senders → add sender or domain.

> Prefer allowed sender entries over allowed domain entries where possible. Allowed domains bypass all EOP checks for that domain — a significant security risk if overused.

---

## 5. OneDrive Administration

### 5.1 Provisioning OneDrive for a new user

OneDrive personal sites are provisioned on demand (when the user first navigates to OneDrive) or can be pre-provisioned via script. To pre-provision for a new user:

```
Connect-SPOService -Url "https://[destination-tenant]-admin.sharepoint.com" -UseWebLogin
Request-SPOPersonalSite -UserEmails @("newuser@[client-domain]")
```

Allow up to 24 hours for provisioning to complete. Verify in SharePoint admin centre → Active sites → filter by Personal.

### 5.2 Storage quotas

Default OneDrive storage per M365 Business Premium user is **1 TB**. To check a user's current OneDrive usage and quota:

SharePoint admin centre → Active sites → Personal → find the user → Storage column shows used/quota.

To increase a specific user's quota:
```
Connect-SPOService -Url "https://[destination-tenant]-admin.sharepoint.com" -UseWebLogin
Set-SPOSite -Identity "https://[destination-tenant]-my.sharepoint.com/personal/user_[client]_com_au" `
    -StorageQuota 2097152
```
*(value is in MB; 2097152 MB = 2 TB)*

### 5.3 External sharing controls

External sharing for OneDrive is **disabled by default** in [Client]. To allow a user to share files externally on a per-exception basis:

SharePoint admin centre → Active sites → find the user's OneDrive site → Sharing column → set to "Existing guests" or "New and existing guests" as approved.

To re-disable: set back to "Only people in your organisation".

> Never change the tenant-level external sharing setting to allow external sharing globally. Manage exceptions at the individual site level only.

### 5.4 Accessing a departed user's OneDrive

After a user account is deleted, a Global Admin has up to 30 days to access the user's OneDrive before it is permanently deleted.

SharePoint admin centre → Active sites → select the user's OneDrive → find "Secondary admin" → add a Global Admin as secondary admin → access the site as that admin → download or transfer required files.

---

## 6. SharePoint Administration

### 6.1 Creating a new Team site

SharePoint admin centre → Active sites → Create → Team site → fill in site name, owner, and members.

Or via PowerShell (for bulk creation, follow the pattern in `New-DstSharePointSites.ps1`):
```
Connect-SPOService -Url "https://[destination-tenant]-admin.sharepoint.com" -UseWebLogin
New-SPOSite -Url "https://[destination-tenant].sharepoint.com/sites/SiteName" `
    -Owner "admin@[client-domain]" `
    -StorageQuota 25600 `
    -Template "STS#3"
```

### 6.2 Managing site permissions

SharePoint permissions are managed at the site level via site permission groups (Owners, Members, Visitors):

- Navigate to the site → Settings (gear icon) → Site permissions → select the group → Add/remove members
- Owners: full control (site management); Members: edit; Visitors: read-only

Do not grant permissions directly to individual users — always use the site permission groups to maintain consistency.

### 6.3 Storage monitoring

SharePoint admin centre → Active sites → Storage column shows used/quota per site.

Default tenant storage pool is shared across all sites. M365 Business Premium includes 1 TB + 10 GB per licensed user in the tenant pool. If a site is approaching its quota, increase via:

SharePoint admin centre → Active sites → select site → Storage → Edit storage limit.

---

## 7. BitTitan App Registrations

Two Entra app registrations were created for the MigrationWiz migration:

| App | Tenant | Client secret expiry | Action due |
|-----|--------|---------------------|------------|
| `MigrationWiz – [Client] Destination` | [Client] | **2026-12-09** | Renew by **2026-11-09** |
| `MigrationWiz – [Source Tenant] Source` | [Source Tenant] | ([Source Tenant]-managed) | Leave in place until migration sign-off |

### 7.1 Renewing the [Client] destination app secret (action by 2026-11-09)

1. Azure portal → Entra ID → App registrations → `MigrationWiz – [Client] Destination`
2. Certificates and secrets → Client secrets → + New client secret
3. Set description (e.g., "Renewed 2026-11") and expiry (12 months)
4. Copy the **Value** immediately — it is only shown once
5. Update the secret in MigrationWiz: MSPComplete → your customer → Endpoints → [Client] Destination → edit → update the client secret field
6. Delete the expired secret from the Entra app registration
7. Verify the endpoint still authenticates: MigrationWiz → Endpoints → [Client] → Test

> A calendar reminder was set for **2026-11-09** (30 days before expiry). If the secret expires without renewal, all MigrationWiz operations against the [Client] tenant will fail with authentication errors.

### 7.2 Post-migration sign-off — decommission actions

Once the migration is fully signed off and no further MigrationWiz passes are required:

1. Archive the MigrationWiz project in MSPComplete
2. Delete the client secret from `MigrationWiz – [Client] Destination` in Entra
3. Remove the app registration if no longer needed
4. Remove admin consent for `MigrationWiz – [Source Tenant] Source` in [Source Tenant] Entra ([Source Tenant] IT action)

---

## 8. DNS and Mail Hygiene Monitoring

### 8.1 DNS records — current target state

| Type | Name | Target value |
|------|------|-------------|
| MX | `[client-domain]` | `[client]-com-au.mail.protection.outlook.com` (priority 0) |
| TXT (SPF) | `[client-domain]` | `v=spf1 include:spf.protection.outlook.com -all` |
| CNAME (DKIM) | `selector1._domainkey.[client-domain]` | Microsoft-generated value from Exchange admin centre |
| CNAME (DKIM) | `selector2._domainkey.[client-domain]` | Microsoft-generated value from Exchange admin centre |
| TXT (DMARC) | `_dmarc.[client-domain]` | `v=DMARC1; p=none; rua=mailto:dmarc-reports@[client-domain]; pct=100` |
| CNAME (Autodiscover) | `autodiscover.[client-domain]` | `autodiscover.outlook.com` |

Verify DNS records at any time using the included `src/m365/dns_check.bat` script, or manually via:
```
nslookup -type=MX [client-domain]
nslookup -type=TXT [client-domain]
nslookup -type=TXT _dmarc.[client-domain]
nslookup -type=CNAME selector1._domainkey.[client-domain]
```

### 8.2 DMARC policy progression

DMARC was published at `p=none` (monitoring only) at go-live. Progress as follows:

| Milestone | DMARC policy | Timing |
|-----------|-------------|--------|
| Go-live | `p=none` | Day 0 |
| Confirm mail flow stable; review rua reports | `p=quarantine; pct=25` | +2 weeks post-cutover |
| No legitimate mail being quarantined | `p=quarantine; pct=100` | +3 weeks post-cutover |
| Fully confident in SPF/DKIM coverage | `p=reject` | +4 weeks post-cutover |

To update: access Netregistry DNS management → find the `_dmarc` TXT record → edit the `p=` value.

DMARC aggregate reports (rua) are sent to `dmarc-reports@[client-domain]`. Review these weekly in the first month. Free tools such as MXToolbox DMARC Analyzer can parse the XML reports.

### 8.3 Mail hygiene monitoring (EOP and Defender for Office 365)

**Weekly checks (first month post-cutover; monthly thereafter):**

Microsoft 365 Defender portal (`security.microsoft.com`) → Email and collaboration → Reports → Email and collaboration reports:

- **Threat protection status** — volume of malware and phishing blocked
- **Mail flow status** — inbound/outbound volume and failure rate
- **Spam detection** — review false positive rate; adjust EOP policies if legitimate mail is being blocked
- **Safe Links / Safe Attachments** — confirm policies are active (Defender for Office 365 Plan 1, included in M365 BP)

> For at least 7 days post-cutover, actively monitor for NDR spikes (users reporting bounced mail), unexpected quarantine volume, and any alerts in the Defender portal. These are the early indicators of DNS misconfiguration or SPF/DKIM failures.

### 8.4 DKIM key rotation

DKIM keys are rotated automatically by Microsoft for Exchange Online. No manual action is required under normal operation. To verify DKIM is active:

Exchange admin centre → Settings → Email authentication → DKIM → `[client-domain]` → Status should show **Enabled**.

If DKIM shows as Disabled or the selectors stop resolving, re-enable from the Exchange admin centre and re-publish the CNAME records from the portal.

---

## 9. Troubleshooting Common Issues

### 9.1 User cannot sign in

**Symptom:** User receives "Your account or password is incorrect" or is blocked at the sign-in screen.

**Check in order:**
1. Entra admin centre → Users → select user → is **Block sign-in** set? If yes, unblock.
2. Is the account deleted? Check Entra → Deleted users (soft-deleted; recoverable within 30 days).
3. Has the password expired? Reset via Entra admin centre → Users → Reset password.
4. Is the UPN correct? Confirm the user is signing in with `[firstname].[lastname]@[client-domain]` (not the old `.onmicrosoft.com` address).
5. Is MFA blocking access? Issue a Temporary Access Pass (Section 3.2).

### 9.2 User is not receiving email

**Check in order:**
1. Exchange admin centre → Mail flow → Message trace — search for inbound messages to the user's address in the last 1 hour
2. Is the mail being delivered but going to Junk? Check the user's Junk folder in OWA.
3. Is the mail being quarantined? Check Defender portal → Quarantine (Section 4.4).
4. Is the MX record still pointing to `[client]-com-au.mail.protection.outlook.com`? Run `nslookup -type=MX [client-domain]` to verify.
5. Is the sender's domain being rejected by EOP? Check the message trace detail for rejection reason.

### 9.3 User can sign in but mailbox is empty

**Likely cause:** The migration delta pass for this user has not yet been completed, or the user was in the last batch and their full pass did not finish.

**Check:** MigrationWiz → project → find the user's migration item → check status and item count.

If the pass is incomplete, run a new delta pass for that user's migration item.

### 9.4 Shared mailbox not accessible to a user

1. Confirm the user has Full Access permission: Exchange admin centre → Recipients → Shared → select mailbox → Delegates → Full Access list
2. If the permission is missing, add it via Exchange admin centre or via PowerShell (Section 2.1)
3. Ask the user to remove and re-add the shared mailbox in OWA (sometimes Outlook/OWA needs a cache refresh after permission changes)
4. Allow up to 60 minutes for permissions to propagate after being granted

### 9.5 Email sent from [Client] is being marked as spam by recipients

**Check SPF, DKIM, and DMARC using MXToolbox:**
1. Go to `mxtoolbox.com/SuperTool.aspx`
2. Run: SPF lookup → `[client-domain]`
3. Run: DKIM lookup → selector: `selector1`, domain: `[client-domain]`
4. Run: DMARC lookup → `[client-domain]`

All three should pass. If any fail:
- SPF fail: verify the TXT record in Netregistry matches `v=spf1 include:spf.protection.outlook.com -all` exactly
- DKIM fail: verify CNAME records in Netregistry match the values in Exchange admin centre → Email authentication → DKIM
- DMARC fail: usually downstream of SPF or DKIM failure

### 9.6 ERP system cannot send email (SMTP relay failure)

**Confirm the ERP SMTP relay settings:**
- SMTP host: `smtp.office365.com`
- Port: 587
- Encryption: STARTTLS
- Authentication: the ERP service account UPN (`erp@[client-domain]` or equivalent) and its M365 password
- MFA: if MFA is enforced on the ERP account, use an **App Password** or exclude the account from MFA via a CA policy exclusion

If the relay was working and then stopped: confirm the ERP service account password has not expired; reset if needed.

---

## 10. Periodic Maintenance Checklist

### Weekly (first month post-cutover)

- [ ] Mail flow check — message trace, no unexpected NDR spikes (Section 4.1)
- [ ] Quarantine review — release legitimate mail; tune EOP allow list if needed (Section 4.4)
- [ ] Defender portal — check for high/critical alerts (Section 8.3)
- [ ] DMARC report review — check rua reports for unauthorised senders

### Monthly

- [ ] Review Entra sign-in logs for failed logins or unusual patterns (Entra admin centre → Monitoring → Sign-in logs)
- [ ] Check unused licences — confirm all members of `Grp-M365-BusinessPremium` are active employees
- [ ] Check stale user accounts — any accounts not signed in for 30+ days; confirm still required
- [ ] SharePoint storage review — check active sites approaching quota (Section 6.3)
- [ ] OneDrive storage review — check users approaching their 1 TB quota (Section 5.2)
- [ ] Review Defender for Office 365 reports (Section 8.3)

### Post-cutover (one-off actions)

- [ ] Progress DMARC from `p=none` → `p=quarantine` at +2 weeks (~2026-04-14) (Section 8.2)
- [ ] Progress DMARC from `p=quarantine` → `p=reject` at +4 weeks (~2026-04-28) (Section 8.2)
- [x] Remove [Source Tenant] forwarding rule — completed post-migration once all users migrated
- [ ] Confirm Mimecast is decommissioned (coordinated with [Source Tenant] IT) — pending
- [x] Verify all 1,214 mailbox permissions recreated and confirmed correct — applied 2026-03-19 via `Set-DstSharedMailboxPermissions.ps1` (M3); M6 issues (mismatches, wrong names) resolved post-cutover
- [x] Update ERP SMTP relay to `smtp.office365.com` — completed post-MX switch (M5)
- [ ] Renew `MigrationWiz – [Client] Destination` app secret by **2026-11-09** (Section 7.1)
- [x] Final as-built pass on all M365 delivery documents — completed 2026-04-09

---

## 11. Escalation

| Issue | First contact | Escalate to |
|-------|--------------|-------------|
| MX routing failure or mail flow outage | IT admin — check MX record (Section 8.1); check EOP connector | [Provider] |
| Active phishing or malware incident | IT admin — quarantine affected mailbox; check Defender portal | Microsoft Defender Incident Response / [Provider] |
| Entra or Exchange admin portal inaccessible | Check Microsoft 365 Service Health: admin.microsoft.com → Health → Service health | Microsoft support |
| BitTitan migration errors (if performing additional passes) | [Provider] | BitTitan / MSPComplete support |
| DNS records not propagating | IT admin — check Netregistry DNS panel; allow up to 5 min for TTL-300 records | Netregistry support |
| Domain release issues (if `[client-domain]` is reverting) | [Client] IT admin | [Provider] + [Source Tenant] IT |
| Billing or licence issue | Microsoft 365 admin centre → Billing | Microsoft support / [Provider] |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — post go-live M365 operational SOP for [Client] |
| v02 | 2026-04-09 | [Admin 2] | Post go-live update — Go-live status added; post-cutover checklist updated with actual completion dates; DMARC progression dates added; Mimecast decommission pending noted |
