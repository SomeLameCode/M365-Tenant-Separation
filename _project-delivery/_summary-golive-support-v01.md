# Go-Live Support Log -- [Client] M365

> **Scope:** Post go-live support activity for the [Client] M365 tenant separation.
> **Period:** 2026-04-01 onwards (go-live: 2026-03-31)
> **Operator:** [Admin 2] (admin2@[client-domain])

---

## 2026-04-01 -- Additional User Provisioning (user)

### Activity

Late-arriving user `user@[source-tenant].onmicrosoft.com` identified as a leftover not
provisioned during the main go-live wave. Provisioned using the same process as user.

### Steps executed

| Step | Script | Notes |
|------|--------|-------|
| 1 | `Get-SrcUserEntraAtributes.ps1` | Exported Entra attributes from [Source Tenant] source tenant |
| 2 | `New-DstUserImportCsv.ps1` | Transformed export to [Client] import CSV format |
| 3 | `Update-DstUserTempPasswords.ps1` | Generated temp password |
| 4 | `Import-DstUsers.ps1` | Created account in [Client] (disabled, ForceChangePassword) |
| 5 | `Add-DstUsersToGroup.ps1` | Added to `Grp-M365-BusinessPremium` (licence assignment) |

### Follow-up required

- OneDrive provisioning: re-run `Request-DstOneDriveProvisioning_v02.ps1` (~1 hour after licence assignment)
- BitTitan: create mailbox + OneDrive migration tasks for user
- Share temp password with user; user changes on first logon (CA policy -- see password reset section)

---

## 2026-04-01 -- Additional User Provisioning (user)

### Activity

Late-arriving user `user@[source-tenant].onmicrosoft.com` identified as a leftover not
provisioned during the main go-live wave. Input file prepared at
`src/endpoint-mgmt/input/users0401.txt`.

### Steps executed

| Step | Script | Notes |
|------|--------|-------|
| 1 | `Get-SrcUserEntraAtributes.ps1` | Exported 19 Entra attributes from [Source Tenant] source tenant; input: `users0401.txt` |
| 2 | `New-DstUserImportCsv.ps1` | Transformed export to [Client] import CSV format |
| 3 | `Update-DstUserTempPasswords.ps1` | Generated temp password; output: `dst-users-import_v02.csv` |
| 4 | `Import-DstUsers.ps1` | Created account in [Client] (disabled, ForceChangePassword) |
| 5 | `Add-DstUsersToGroup.ps1` | Added to `Grp-M365-BusinessPremium` (licence assignment) |

### Follow-up required

- OneDrive provisioning: re-run `Request-DstOneDriveProvisioning_v02.ps1` (~1 hour after licence assignment)
- BitTitan: create mailbox + OneDrive migration tasks for user
- Share temp password with user; user changes on first logon (CA policy -- see section below)

---

## 2026-04-01 -- Password Reset (erp@[client-domain])

### Issue

Shared mailbox account `erp@[client-domain]` required a password reset on
Day 1 post go-live to allow direct sign-in for ERP system access.

### Investigation

Attempted password reset via multiple paths:

| Attempt | Method | Result |
|---------|--------|--------|
| 1 | Graph PowerShell SDK -- `Update-MgUser` with `passwordProfile` | 403 -- `Authorization_RequestDenied` |
| 2 | MSOnline module -- `Set-MsolUserPassword` | Module not available; proxy blocked legacy auth endpoint |
| 3 | Graph REST -- `PATCH /users/{id}` with `passwordProfile` | 403 -- `Authorization_RequestDenied` |
| 4 | Graph REST -- `POST /authentication/passwordMethods/{id}/resetPassword` | 202 Accepted -- temp password generated |

Diagnostic checks confirmed the failure was not caused by:
- Missing admin consent (token contained `User.ReadWrite.All`, `Directory.ReadWrite.All`, `UserAuthenticationMethod.ReadWrite.All`)
- Inactive GA role (admin2 confirmed active Global Administrator)
- Target account state (account enabled, licensed, no privileged roles, no passwordPolicies flag)

### Root Cause

A Conditional Access policy configured in the [Client] tenant prevents custom
password assignment on all user accounts. The Entra admin portal reflects this --
the "Set custom password" option is absent; only auto-generated temp passwords
with mandatory first-logon change are available.

The `PATCH /users/{id}/passwordProfile` endpoint is blocked by this policy for
all callers regardless of role or scope. The Authentication Methods API
(`UserAuthenticationMethod.ReadWrite.All`) is not blocked and provides the
working path for admin-initiated resets.

### Resolution

Password reset triggered via:

```
POST /users/{id}/authentication/passwordMethods/{passwordMethodId}/resetPassword
Body: {}   (no newPassword -- let tenant policy generate)
```

The API returns the system-generated temp password in the response body. The
operator shares this with the user, who is prompted to set their own password
on first logon.

### Operator Workflow (for all future password resets in this tenant)

1. Run `src/m365/Set-DstUserPassword-Rest.ps1`
2. Authenticate via device code when prompted
3. Note the temp password printed in yellow
4. Share temp password with the user out-of-band
5. User logs into https://portal.office.com and is prompted to set a new password

### Scripts produced

| Script | Purpose |
|--------|---------|
| `src/m365/Set-DstUserPassword-Rest.ps1` | Admin password reset -- triggers Auth Methods API, displays generated temp password |
| `src/m365/Test-DstGraphConnectivity.ps1` | Read-only Graph diagnostic -- confirms auth, tenant identity, and user read access |
| `src/m365/Set-DstUserPassword-Msol.ps1` | MSOnline fallback attempt -- not functional in this environment (module unavailable, proxy blocks legacy auth) |

### Known Limitation

Custom password values cannot be set via script in this tenant. The CA policy
overrides any `newPassword` value supplied to the Authentication Methods API.
All password resets produce a system-generated temp password requiring a
mandatory first-logon change.

---

## Project Management Observations -- Go-Live Period

The following issues with project management were observed during the go-live
and post go-live period. Recorded for lessons-learned and engagement retrospective.

Items are ordered by impact on client perception -- the degree to which each issue
directly shaped the client's view of the engagement outcome. It is worth noting
that despite these issues, the client is fully operational on the new platform: all
users migrated, all workloads running, and all core services functional. The client
perception problem is substantially a consequence of expectation management failures,
not delivery failures.

| #   | Observation                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | **Client expectations actively mismanaged by assigned PM** -- throughout the engagement, the assigned project manager did not establish, document, or enforce scope boundaries with the client; escalating client demands were accommodated without change control; the result was an engagement that consistently delivered beyond its contracted scope while the client's perception of value and satisfaction remained misaligned with the actual effort invested                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 2   | **Client expectations not calibrated against delivery realities** -- the client proceeded to go-live with an expectation of a seamless day-one transition with no disruption; no pilot, no transition window, and no cutover rehearsal were factored into the engagement plan; the absence of these activities was not formally communicated to or accepted by the client prior to go-live                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 3   | **Project risk not formally assessed -- client expectations not calibrated to a high-risk delivery** -- the engagement carried a materially high risk profile from the outset: a hard cutover deadline (31 March 2026), a single-pass "everything in one hit" execution approach with no pilot, and a compressed timeline that left no contingency for discovery issues or rollback; these factors were not formally documented in a risk register, not communicated to the client as a high-risk scenario, and not used to shape client expectations accordingly; a formal risk assessment at project initiation would have identified the all-or-nothing nature of the cutover as the dominant risk and prompted explicit client sign-off on the risk posture, a defined rollback threshold, and pre-agreed contingency time; in its absence, the client entered go-live with no awareness that the approach was inherently high-risk, which amplified the impact of every issue that materialised on the day |
| 4   | **No client expectations set** -- client expectations were not established or documented prior to go-live; scope, risk, and impact were not communicated to the business                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 5   | **No communication plan** -- no formal communication was in place for the go-live; users were not informed in advance of what to expect, timelines, or actions required                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| 6   | **Issues not tracked or actively managed** -- known issues (including end-user password communication and distribution group inventory) were not logged in a formal issue register, not assigned owners, and not monitored to resolution by the assigned project manager; the distribution group gap in particular was not surfaced as a risk despite being a first-day operational dependency, and the client raised it as a complaint post-go-live                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 7   | **End-user hardware not inventoried -- compatibility risks not assessed** -- no inventory of end-user peripheral hardware (printers, scanners, other locally connected devices) was conducted prior to go-live; because the specific hardware in use at each site was unknown, compatibility risks with the new Intune-managed environment could not be assessed or mitigated in advance; hardware-related issues surfaced post-go-live as user-impacting incidents that could have been identified and resolved during the preparation phase had a hardware discovery step been included                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 8   | **Fragmented stakeholder communications** -- no single communication chain existed between the delivery team and the client; parallel and disconnected threads across multiple stakeholders (delivery lead, client IT, client business sponsor) resulted in no party having a complete or consistent view of project status, decisions, or risks at any given time                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 9   | **No walkthrough organised** -- no structured walkthrough or rehearsal was conducted with the client before execution; all activities were ad-hoc                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| 10  | **Inadequate communication channels** -- no appropriate collaboration channels were established for the engagement; all communication was reliant on email, adding friction and delay to every exchange during a time-critical period                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| 11  | **Statement of work insufficiently defined -- scope creep not governed** -- the SOW contained broad and loosely worded deliverable descriptions that allowed scope to expand beyond what was intended and costed; device migration via Windows Autopilot and the full Intune baseline configuration are examples of work that was absorbed into the engagement without formal change control or effort assessment; this was compounded by client-side and delivery-side stakeholders endorsing scope additions on the basis of perceived business value rather than contracted obligation                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 12  | **Churn estimates incorrect** -- migration churn figures provided for both user mailboxes and shared mailboxes were all incorrect; impacted planning and sequencing during go-live execution                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 13  | **Solution architecture not calibrated to organisational scale** -- the Azure infrastructure design (hub-spoke topology, Azure Firewall, Bastion, full AMA/DCR monitoring stack, Defender Servers Plan 2) reflects an enterprise-scale reference architecture applied without adjustment to an organisation of ~60 users with three Azure VMs; the operational cost and ongoing maintenance burden significantly exceeds the actual risk profile and support capacity of the client; a simplified architecture (flat VNet with NSGs, VPN Gateway, basic VM alerting) would have met all functional requirements at materially lower cost; the deviation table in the Azure as-built record is itself indicative of a design that was never proportionate to the engagement                                                                                                                                                                                                                                      |

These items are noted as lessons learned for future engagements and for retrospective
discussion with the assigned project manager and delivery lead.

---

## 2026-04-02 -- [Source Tenant] Source Tenant Cleanup: User Disable, GAL Hide, SMTP Forward

### Activity

Post go-live source-tenant hygiene applied to all 59 migrated users in the [Source Tenant]
Kwikform environment. Three actions completed in a single pass.

### Actions

| Action | Detail |
|--------|--------|
| Accounts disabled | All 59 migrated users disabled in [Source Tenant] (Entra/AD) |
| Hidden from [Source Tenant] GAL | `msExchHideFromAddressLists = $true` -- users no longer appear when [Source Tenant] staff search the address book |
| SMTP forwarding set | `msExchGenericForwardingAddress = SMTP:alias@[client-domain]`; `deliverAndRedirect = $false` -- mail sent to old [Source Tenant] address is forwarded to [Client]; no copy kept in [Source Tenant] |

### Technical Finding -- AD Hybrid Write Scope

Initial attempt via Exchange Online (`Set-Mailbox -HiddenFromAddressListsEnabled`)
failed with:

> The action 'Set-Mailbox', 'HiddenFromAddressListsEnabled', can't be performed on
> the object because the object is being synchronized from your on-premises organization.

**Root cause:** [Source Tenant] uses AD Connect (hybrid). Exchange Online rejects direct attribute
writes on synced objects. Changes must be made in on-premises Active Directory and
replicate to Exchange Online via AD Connect sync.

**Resolution:** Script rewritten to use `Set-ADUser` with Exchange AD schema attributes,
run from a domain-joined machine using current Windows session credentials. Changes
replicated to Exchange Online after the next AD Connect delta sync cycle (~30 min).

### Script

| Script | Input |
|--------|-------|
| `src/m365/Set-SrcGalHideAndForward.ps1` | `src/m365/input/users-hide-gal.txt` (59 UPNs) |

### Outcome

All 59 in-scope [Source Tenant] accounts: disabled, hidden from GAL, and forwarding to
`@[client-domain]`. [Source Tenant] users searching the address book will no longer
find migrated users at old addresses. Any mail sent to old [Source Tenant] addresses (Outlook
autocomplete, external contacts) is automatically forwarded to [Client].

---

## 2026-04-02 -- Migration Completion: User Mailboxes, OneDrive, Shared Mailboxes

### Status

All three BitTitan MigrationWiz workloads confirmed complete as of 2026-04-02.

| Workload | Status | Notes |
|----------|--------|-------|
| User mailboxes | Complete | Delta passes complete for all in-scope users |
| OneDrive | Complete | Delta passes complete for all in-scope users |
| Shared mailboxes | Complete | All 23 shared mailboxes migrated and validated; permissions confirmed |
| Distribution groups (I09) | Complete | 16 groups recreated in [Client]; members mapped from [Source Tenant] to [Client] domain |

---

## 2026-04-08 -- Delegated User Admin RBAC

### Activity

A subset of users required delegated administration rights to perform day-to-day
user management tasks without Global Administrator access. Implemented using the
Entra ID built-in **User Administrator** role, assigned via a role-assignable group.

### Scope of delegated capabilities

| Capability | Included |
|------------|----------|
| Create users | Yes |
| Reset passwords (non-admin users) | Yes |
| Add / remove users from groups | Yes |
| Add / remove devices from groups | Yes |
| License assignment / removal | Yes (incidental) |
| Enable / disable accounts | Yes (incidental) |
| Delete and restore users (30-day window) | Yes (incidental) |
| Manage guest / external users | Yes (incidental) |
| Reset individual user auth methods (MFA) | Yes (incidental) |
| Conditional Access, billing, admin role assignment | No |
| Privileged user management (GA, Exchange Admin, etc.) | No |

### Implementation -- role-assignable group

| Step | Action |
|------|--------|
| 1 | Created security group `Grp-Entra-UserAdministrators` with "Azure AD roles can be assigned to this group" enabled |
| 2 | Assigned built-in role **User Administrator** to the group via Entra > Roles & admins |
| 3 | Added delegate user(s) as members of the group |

Role-assignable group used (rather than direct user assignment) so future membership
changes require only group member add/remove -- no role re-assignment needed.

### Reference

Full capability breakdown, limitations, and narrower role alternatives documented
in `temp/user-admin.txt`.
