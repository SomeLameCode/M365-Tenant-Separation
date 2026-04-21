# Set-DstAllUsersSMSMFA — Script Family Reference

| Field | Value |
|-------|-------|
| **Workstream** | M365 Tenant Separation |
| **Purpose** | MFA script version comparison and deployment sequence — v01/v02/v03; SMS + voice method configuration, Registration Campaign, Conditional Access; Entra portal verification checklist |
| **Related docs** | [`m365-design-tenant-v01.md`](m365-design-tenant-v01.md) |
| **Go-live status** | Completed 31 March 2026 |
| **Last updated** | 2026-04-09 |

Scripts to configure MFA for the **[Client]** Microsoft 365 tenant ([Client] Scaffolding separation project).

---

## Overview

These scripts configure the [Client] tenant so that:

1. Users can authenticate using **SMS** and **voice call (phone)** as MFA methods.
2. Users are **forced to register** an MFA method at their first sign-in.
3. MFA is **enforced at every sign-in** via a Conditional Access policy.

The scripts are designed for [Client]'s migration workflow where user accounts are created as **disabled** and enabled at cutover. Users will not be prompted to register until their accounts are enabled.

---

## Version Comparison

| | v01 | v02 | v03 |
|---|-----|-----|-----|
| **File** | `Set-AllUsers-SMS-MFA.ps1` | `Set-DstAllUsersSMSMFA_v02.ps1` | `Set-DstAllUsersSMSMFA_v03.ps1` |
| **Status** | Superseded | Superseded | **Recommended** |
| **Modules** | Microsoft.Graph + MSOnline | Microsoft.Graph only | Microsoft.Graph only |
| **Per-user changes** | Yes — iterates all users | No — tenant policy only | No — tenant policy only |
| **SMS method enabled** | Yes | Yes | Yes |
| **Voice/phone call enabled** | No | Yes | Yes |
| **MFA registration at first logon** | Legacy per-user state (deprecated) | Registration Campaign | Registration Campaign |
| **Ongoing MFA enforcement** | No | No | Yes — Conditional Access policy |

---

## What each mechanism does

### Authentication Methods Policy (Steps 1 & 2 in all versions)

Controls **which MFA methods are available** in the tenant. Enabling SMS and Voice here makes those options appear when a user registers their MFA method for the first time.

- `smsAuthenticationMethodConfiguration` → allows one-time passcode via text message
- `voiceAuthenticationMethodConfiguration` → allows automated phone call (mobile only; office/PSTN excluded)

These are **tenant-level policy changes** — no user objects are touched.

### Registration Campaign (Step 3, v02+)

Controls **when users are prompted to register** an MFA method. With `snoozeDurationInDays: 0`, users cannot skip the registration prompt — they must register before they can access any resource.

- Fires at sign-in for any user who has no MFA methods registered
- Works automatically with disabled accounts: the campaign fires when the account is enabled and the user signs in for the first time

> **Note:** The Registration Campaign API's `targetedAuthenticationMethod` field only accepts `microsoftAuthenticator` or `softwareOath`. Setting it to `microsoftAuthenticator` still forces the registration prompt — users can still register SMS or voice call instead, as those appear alongside Authenticator in the combined registration experience.

This replaces the legacy per-user MFA state (`StrongAuthenticationRequirements` via the deprecated MSOnline module) used in v01.

### Conditional Access policy (Step 4, v03 only)

Controls **whether MFA is required at sign-in** on an ongoing basis. The Registration Campaign handles first-time setup; Conditional Access handles every subsequent sign-in.

- Policy: `Require MFA — All Users` targeting all users and all cloud apps
- Default state: **report-only** — simulates enforcement without blocking anyone
- Switch to **enabled** after users have registered to begin enforcing

These are complementary — both should be in place for a complete MFA deployment.

---

## Why MSOnline was removed (v01 → v02)

v01 used the `MSOnline` PowerShell module (`Set-MsolUser -StrongAuthenticationRequirements`) to set per-user MFA state. This approach has two problems:

1. **MSOnline is deprecated** — Microsoft has announced retirement of the module.
2. **Per-user MFA state is a legacy mechanism** — it requires iterating every user individually and writing to each user object, which is slow, error-prone, and not the recommended approach for cloud-only tenants.

v02 and v03 replace this with the **Registration Campaign** (a single tenant-level PATCH), which achieves the same outcome (users are forced to register MFA) without touching individual user objects or using deprecated APIs.

---

## Recommended deployment sequence ([Client] migration)

```
Before migration (tenant setup):
  1. Run Set-DstAllUsersSMSMFA_v03.ps1  (default: $CAPolicyState = 'enabledForReportingButNotEnforced')
     → SMS and voice methods enabled
     → Registration campaign active
     → CA policy created in report-only mode

  2. Create user accounts (disabled) — accounts are not affected until enabled.

At migration cutover (per user batch):
  3. Enable user accounts.
  4. User signs in for the first time → Registration Campaign prompts MFA registration.
  5. User registers their mobile number (SMS or phone call).

After all users have registered:
  6. Update CA policy state to 'enabled':
       - Re-run with $CAPolicyState = 'enabled', OR
       - Update directly in Entra portal → Security → Conditional Access
     → MFA is now enforced at every sign-in for all users.
```

> **Caution:** Do not enable the CA policy (step 6) until all users have registered an MFA method. Enabling enforcement before registration is complete will lock users out at sign-in.

---

## Verifying the configuration in Entra portal

| Check | Location |
|-------|----------|
| SMS and Voice methods enabled | Entra portal → Security → Authentication methods |
| Registration campaign active | Entra portal → Security → Authentication methods → Registration campaign |
| CA policy state | Entra portal → Security → Conditional Access |
| CA report-only insights | Entra portal → Security → Conditional Access → [policy] → Insights and reporting |
| Per-user MFA registration status | Entra portal → Users → [user] → Authentication methods |

---

## Files

| File | Purpose |
|------|---------|
| `Set-AllUsers-SMS-MFA.ps1` | v01 — superseded, kept for reference only |
| `Set-DstAllUsersSMSMFA_v02.ps1` | v02 — Graph-only, no CA policy |
| `Set-DstAllUsersSMSMFA_v03.ps1` | v03 — Graph-only, includes CA policy (recommended) |
| `m365-ref-smsmfa-script-v01.md` | This reference doc |
