# EPM Device Migration — As-Built Record
## [Client] (`[destination-tenant].onmicrosoft.com`)

**Document ID:** epm-asbuilt-devices-v01
**Workstream:** Endpoint / Device Migration (EPM)
**Doctype:** As-Built
**Version:** 1.0
**Status:** DONE
**Go-live date:** 2026-03-31
**Prepared by:** [Provider] ([Admin 2])
**Last updated:** 2026-04-20

---

> **Scope note:** This document records the as-deployed configuration of the [Client] endpoint management environment following the separation of [Client] Scaffolding from the [Source Tenant] shared M365 environment. It covers device enrolment via Windows Autopilot, Intune policy and profile deployment, user account provisioning, OneDrive / KFM configuration, and post-go-live status. Intended for customer handover and audit purposes. Source of truth for the deployed device management state as at 2026-04-20.
>
> **M365 tenant configuration** (Exchange Online, email security, SharePoint, OneDrive data migration) is documented separately in `m365-asbuilt-tenant-v01.md`.
>
> **Azure infrastructure** (VPN Gateway, Azure Files, ERP, Universal Print) is documented separately in `azr-asbuilt-infrastructure-v01.md`.

---

## Open Items — Post-Go-Live

| ID      | Priority | Item                                                                                                                                                                                                                                                | Owner                 | Status  |
| ------- | -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------- | ------- |
| E-OI-01 | High     | **18 devices require Autopilot re-enrolment (Phase 2)** — enrolled but Autopilot process not completed correctly; devices are not under proper Intune management and have no policies applied. [Provider] strongly recommends owning this remediation rather than leaving it to the client | [Provider] (recommended) | Pending |
| E-OI-02 | Medium   | `SEC-[Client]-Firewall` deferred post-go-live — settings documented in `epm-config-intune-v01.md`; deploy and test when ready                                                                                                                           | [Client]            | Pending |
| E-OI-03 | Medium   | `CFG-[Client]-WiFiCert` deferred — certificate-based Wi-Fi pending PKI/SCEP confirmation; alternative Wi-Fi profile deployed at go-live                                                                                                                 | [Client]            | Pending |
| E-OI-04 | Low      | ASR rules (`DEF-[Client]-ASR`) in Audit mode — review Defender portal ASR report and progress rules to Block once baseline established                                                                                                                  | [Client]            | Pending |

---

## 1. Executive Summary

[Client] Scaffolding ([Client] Pty Ltd) devices have been separated from the [Source Tenant] Microsoft 365 environment and enrolled into the new [Client] tenant using Windows Autopilot. The device rollout was client-managed; 65 devices were enrolled in total. Of these, 47 were correctly enrolled via Autopilot and are fully Intune-managed with all policies applied. The remaining 18 devices were enrolled but the Autopilot process was not completed correctly — these devices are not under proper Intune management and require re-enrolment as a Phase 2 remediation activity (E-OI-01). OneDrive for Business (migrated by BitTitan from [Source Tenant] source tenant) was the sole mechanism for user data continuity through the device reset.

User accounts were provisioned into [Client] via custom automation using Microsoft Graph API — 66 users at go-live and 6 additional users post-go-live following the same process, bringing the total to 72 licensed users as at 2026-04-20. MFA (SMS) was configured for all users before accounts were enabled. Devices enrolled into Intune under the `AP-[Client]-UserDriven` Autopilot deployment profile, with the Enrollment Status Page blocking access until Microsoft 365 Apps were fully installed.

### 1.1 Deployment Overview

| Item                     | Value                                                                             |
| ------------------------ | --------------------------------------------------------------------------------- |
| Organisation             | [Client] Pty Ltd (trading as [Client] Scaffolding)                                  |
| Tenant                   | `[destination-tenant].onmicrosoft.com`                                      |
| Users provisioned        | 72 total (66 go-live cohort + 6 post-go-live; same automation process for all)    |
| Devices enrolled         | 65 total (47 correctly enrolled via Autopilot; 18 require re-enrolment — E-OI-01) |
| Device naming pattern    | `STAR-<serial number>` (applied automatically by Autopilot profile)               |
| Identity model           | Cloud-only Microsoft Entra ID — no on-premises AD, no AD Connect                  |
| Device management        | Microsoft Intune (MDM); Autopilot user-driven enrolment                           |
| Data preservation method | BitTitan MigrationWiz ([Source Tenant] OneDrive → [Client] OneDrive) — sole mechanism      |
| Go-live date             | 2026-03-31                                                                        |
| Delivery partner         | [Provider]                                                                          |

### 1.2 Go-Live Timeline

| Date              | Activity                                                                                                                                                                                                                                     |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-03-11        | MDM User Scope set to `All` in [Client] Entra admin centre — critical pre-condition for Intune auto-enrolment confirmed                                                                                                                    |
| ~2026-03-11 to 15 | Phase 1 setup: Entra device groups created; Autopilot deployment profile created; M365 Apps app created; Enrollment Status Page created                                                                                                      |
| 2026-03-13        | User accounts created (66) with `.onmicrosoft.com` UPNs; M365 Business Premium assigned                                                                                                                                                      |
| 2026-03-18        | MFA Registration Campaign enabled (zero-snooze); all user accounts enabled                                                                                                                                                                   |
| 2026-03-20        | `CFG-[Client]-OneDrive` profile imported via Graph API from [Source Tenant] source (tenant ID updated to [Client])                                                                                                                                        |
| ~2026-03-20 to 25 | Phase 2: All security policies, Defender policies, and configuration profiles deployed in Intune                                                                                                                                             |
| ~2026-03-24       | Hardware hashes (~66 devices) exported from [Source Tenant] and imported into [Client] Autopilot registry                                                                                                                                             |
| **2026-03-31**    | **Phase 3: Production rollout** — client-managed; 65 devices wiped from [Source Tenant] Intune and enrolled in [Client]; 47 correctly enrolled via Autopilot; 18 enrolled but Autopilot process not completed correctly (require Phase 2 remediation) |
| 2026-04-02        | Stale device objects removed from [Source Tenant] Intune and [Source Tenant] Entra                                                                                                                                                                                 |
| 2026-04-09        | `CFG-[Client]-OneDrive` assigned to `GRP-[Client]-AutopilotDevices` (post go-live); ASR audit report reviewed; Phase 5 completions confirmed; all EPM delivery documents updated with post-go-live actuals                                           |

### 1.3 Migration Summary

| Workload                        | Count                                                   | Method                                                                                         | Status                                                          |
| ------------------------------- | ------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | --------------------------------------------------------------- |
| User accounts created           | 72 (66 go-live cohort; 6 post-go-live via same process) | Custom automation (Microsoft Graph API)                                                        | Complete                                                        |
| Device hardware hashes imported | 65                                                      | Custom automation — hash export from [Source Tenant] + import to [Client] Autopilot registry            | Complete                                                        |
| Devices enrolled via Autopilot  | 65 total (47 clean; 18 require re-enrolment)            | Windows Autopilot user-driven reset; client-managed rollout                                    | Partial — 47 complete; 18 pending Phase 2 remediation (E-OI-01) |
| Intune policies applied         | 13 objects                                              | Deployed in Intune; all showing Succeeded on enrolled devices                                  | Complete                                                        |
| OneDrive data (user data path)  | 72 users (66 go-live + 6 post-go-live)                  | BitTitan MigrationWiz ([Source Tenant] OneDrive → [Client] OneDrive) — see `m365-asbuilt-tenant-v01.md` | Complete (mopup required post-rollout)                          |
| Stale [Source Tenant] device cleanup       | 65                                                      | Removed from [Source Tenant] Intune and [Source Tenant] Entra                                                        | Complete (2026-04-02)                                           |

---

## 2. Identity and Enrolment Infrastructure

### 2.1 Entra Device Groups

| Group                       | Type                | Membership           | Purpose                                                            |
| --------------------------- | ------------------- | -------------------- | ------------------------------------------------------------------ |
| `GRP-[Client]-AutopilotDevices` | Security — Assigned | All enrolled devices | Primary assignment target for all policies, profiles, and apps     |
| `GRP-[Client]-PilotDevices`     | Security — Assigned | Pilot/test devices   | Accelerated update ring (`UPD-[Client]-Pilot`); excludes Standard ring |

Devices are added to `GRP-[Client]-AutopilotDevices` after hardware hash registration. Membership is managed manually.

### 2.2 Autopilot Deployment Profile — `AP-[Client]-UserDriven`

| Setting               | Value                           |
| --------------------- | ------------------------------- |
| Deployment mode       | User-driven                     |
| Join type             | Microsoft Entra ID (cloud-only) |
| Device name template  | `DST-%SERIAL%`                 |
| Skip privacy settings | Yes                             |
| Skip Cortana          | Yes                             |
| Skip OEM registration | Yes                             |
| Skip OneDrive setup   | Yes                             |
| Assignment            | All Devices                     |

> **Device naming:** `DST-%SERIAL%` is applied automatically by the Autopilot profile at enrolment. The serial number is sourced from the device firmware — no manual naming step required.

### 2.3 Enrollment Status Page — `ESP-[Client]-Default`

| Setting                                     | Value               |
| ------------------------------------------- | ------------------- |
| Show app and profile configuration progress | Yes                 |
| Block device use until installed            | Yes                 |
| Apps tracked                                | `APP-[Client]-M365Apps` |
| Assignment                                  | All Devices         |

The ESP prevents users reaching the desktop until Microsoft 365 Apps are fully installed. This ensures Outlook, Word, Excel, PowerPoint, and OneNote are available on first sign-in.

### 2.4 App Deployment — `APP-[Client]-M365Apps`

| Setting               | Value                                       |
| --------------------- | ------------------------------------------- |
| App suite             | Microsoft 365 Apps for Windows 10 and later |
| Apps included         | Word, Excel, Outlook, PowerPoint, OneNote   |
| Update channel        | Monthly Enterprise Channel                  |
| Architecture          | 64-bit                                      |
| Remove other versions | Yes                                         |
| Assignment type       | Required                                    |
| Target group          | All Devices                                 |

---

## 3. User Account Provisioning

### 3.1 Bulk Account Import

| Item                | Value                                                                                                      |
| ------------------- | ---------------------------------------------------------------------------------------------------------- |
| Total accounts      | 72 as at 2026-04-20 (66 migrated from [Source Tenant] at go-live; 6 migrated from [Source Tenant] post-go-live via same process) |
| Go-live cohort      | 66 — bulk import via custom automation (Microsoft Graph API), 2026-03-13                                   |
| Post-go-live cohort | 6 — same automation method, processed individually post-cutover                                            |
| Source data         | `src/endpoint-mgmt/input/` CSV files ([Source Tenant] Entra user attribute export)                                    |
| Licence assignment  | Microsoft 365 Business Premium — via `Grp-M365-BusinessPremium` Entra group                                |
| Results file        | `src/endpoint-mgmt/output/import-results.csv`                                                              |

Profile attributes populated at import: DisplayName, GivenName, Surname, JobTitle, Department, CompanyName, OfficeLocation, BusinessPhone, MobilePhone, StreetAddress, City, State, PostalCode, Country, UsageLocation.

Source data exported from [Source Tenant] Entra via custom automation (Microsoft Graph API).

### 3.2 Password Provisioning

| Item        | Value                                                                                                                                                                                 |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Method      | Temporary passwords generated and applied via custom automation (Microsoft Graph API — Authentication Methods API)                                                                    |
| API used    | Microsoft Graph REST API — Authentication Methods endpoint                                                                                                                            |
| Note        | PATCH `/users/{id}/passwordProfile` is blocked by a Conditional Access policy in this tenant; the Authentication Methods REST endpoint was used as the workaround (D-030, 2026-03-31) |
| Output      | `src/endpoint-mgmt/output/dst-user-passwords.csv`                                                                                                                                    |
| User action | All users forced to reset password on first login via SSPR                                                                                                                            |

### 3.3 MFA Configuration

| Item               | Value                                                                                                    |
| ------------------ | -------------------------------------------------------------------------------------------------------- |
| MFA method         | SMS to registered mobile number; voice call as fallback                                                  |
| Configured via     | Custom automation (Microsoft Graph API)                                                                  |
| Date applied       | 2026-03-18                                                                                               |
| Enforcement        | Registration Campaign — `snoozeDurationInDays = 0` (zero-snooze); users required to enrol on first login |
| Conditional Access | Policy "Require MFA — All Users" — state: Report-only (not enforced) — see §10                           |

### 3.4 Account Enable

All user accounts were bulk-enabled at cutover via custom automation (Microsoft Graph API). Accounts were created in disabled state to prevent premature sign-in activity during pre-go-live preparation.

---

## 4. Windows Update Management

### 4.1 UPD-[Client]-Standard

Target: `GRP-[Client]-AutopilotDevices` (exclude `GRP-[Client]-PilotDevices`)

| Setting                         | Value                                        |
| ------------------------------- | -------------------------------------------- |
| Servicing channel               | General Availability Channel                 |
| Quality update deferral         | 7 days                                       |
| Feature update deferral         | 30 days                                      |
| Feature update uninstall window | 10 days                                      |
| Automatic update behavior       | Auto install and restart at maintenance time |
| Active hours                    | 8 AM – 6 PM                                  |
| Deadline — quality updates      | 5 days                                       |
| Deadline — feature updates      | 7 days                                       |
| Grace period                    | 2 days                                       |

### 4.2 UPD-[Client]-Pilot

Target: `GRP-[Client]-PilotDevices` only (receives updates before Standard ring to catch issues early)

| Setting                    | Value                        |
| -------------------------- | ---------------------------- |
| Servicing channel          | General Availability Channel |
| Quality update deferral    | 0 days                       |
| Feature update deferral    | 7 days                       |
| Deadline — quality updates | 2 days                       |
| Deadline — feature updates | 3 days                       |
| Grace period               | 1 day                        |

> Pilot devices must be excluded from `UPD-[Client]-Standard` to avoid duplicate ring assignment.

---

## 5. Security Policies

### 5.1 SEC-[Client]-Baseline

| Setting          | Value                                                 |
| ---------------- | ----------------------------------------------------- |
| Type             | Windows Security Baseline                             |
| Baseline version | Windows 11 24H2 (latest available at deployment)      |
| Settings         | Microsoft recommended defaults except overrides below |
| Assignment       | All Devices                                           |

**Overrides from baseline default:**

| Setting                    | Default | Deployed value | Reason                                              |
| -------------------------- | ------- | -------------- | --------------------------------------------------- |
| Min Device Password Length | >8      | 8              | Client feedback — default too restrictive for users |

> Apply the security baseline first; layer individual security policies on top. Where the same setting appears in both baseline and an individual policy, the individual policy wins.

### 5.2 SEC-[Client]-BitLocker

XTS-AES 128-bit encryption on OS and fixed drives. Recovery keys automatically escrowed to Entra ID — accessible via Entra admin centre → Devices → select device → Recovery keys.

| Setting                | Value                                                                                 |
| ---------------------- | ------------------------------------------------------------------------------------- |
| OS drive encryption    | XTS-AES 128-bit; TPM Required; recovery key → Entra ID; block access if not encrypted |
| Fixed drive encryption | XTS-AES 128-bit; recovery key → Entra ID                                              |
| Removable drives       | Not configured                                                                        |
| Assignment             | `GRP-[Client]-AutopilotDevices`                                                           |

> TPM must be present and enabled in device firmware. All enrolled devices confirmed TPM-present during pilot.

### 5.3 SEC-[Client]-LAPS

| Setting                     | Value                                                        |
| --------------------------- | ------------------------------------------------------------ |
| Backup directory            | Azure Active Directory (Entra ID)                            |
| Password age                | 30 days                                                      |
| Password length             | 20 characters                                                |
| Password complexity         | Large letters + small letters + numbers + special characters |
| Post-authentication actions | Reset password + sign out                                    |
| Assignment                  | All Devices                                                  |

Retrieve the current local admin password via Entra admin centre → Devices → select device → Local admin password.

### 5.4 SEC-[Client]-AccountProtect + SEC-[Client]-WHfB

Two Account protection profiles deployed — Intune merges both on the device.

**SEC-[Client]-AccountProtect** (Credential Guard):

| Setting          | Value                  |
| ---------------- | ---------------------- |
| Credential Guard | Enabled with UEFI lock |
| Assignment       | All Devices            |

**SEC-[Client]-WHfB** (Windows Hello for Business):

| Setting                                    | Value                      |
| ------------------------------------------ | -------------------------- |
| Use Windows Hello for Business             | Enable                     |
| Require Security Device (TPM)              | Enable                     |
| Facial Features Enhanced Anti-Spoofing     | Enable                     |
| Enable PIN Recovery                        | Enable                     |
| Minimum PIN Length                         | 8                          |
| Lowercase / Uppercase / Special characters | Disallow (digits-only PIN) |
| Expiration                                 | Never (0)                  |
| PIN History                                | None (0)                   |
| Assignment                                 | All Devices                |

> WHfB replaces the Windows password at sign-in with a TPM-backed PIN or biometric. The credential never leaves the device.

### 5.5 SEC-[Client]-Firewall — Not Deployed

| Status          | Deferred post-go-live                                                  |
| --------------- | ---------------------------------------------------------------------- |
| Reason          | Risk of disrupting business traffic without structured testing         |
| Action required | Deploy and test; settings are documented in `epm-config-intune-v01.md` |
| Open item       | E-OI-02                                                                |

---

## 6. Microsoft Defender

### 6.1 DEF-[Client]-AV

Real-time protection, cloud protection, and daily quick scan at 2 AM. PUA protection and Network Protection configured in **Audit mode** to avoid false-positive disruption.

| Setting                   | Value                       |
| ------------------------- | --------------------------- |
| Real-time monitoring      | Allowed                     |
| Cloud protection          | Allowed                     |
| Scheduled scan            | Quick scan daily at 2:00 AM |
| PUA Protection            | Audit                       |
| Enable Network Protection | Audit mode                  |
| Signature update interval | Every 4 hours               |
| Assignment                | All Devices                 |

### 6.2 DEF-[Client]-ASR

19 Attack Surface Reduction rules deployed — all in **Audit mode**. Review the Defender portal ASR report (Defender portal → Reports → Attack surface reduction) before switching any rule to Block.

Two rules require particular attention before enforcement (see `epm-config-intune-v01.md`):
- Block executable files from running unless they meet prevalence/age/trusted list criteria
- Block process creations originating from PSExec and WMI commands

Post-rollout ASR audit review completed (2026-04-09): no business-impacting false positives identified; rules remain in Audit mode (E-OI-04).

| Setting                  | Value             |
| ------------------------ | ----------------- |
| Rules count              | 19                |
| Rule mode                | Audit (all rules) |
| Controlled folder access | Not configured    |
| Assignment               | All Devices       |

### 6.3 DEF-[Client]-EDR

| Setting                    | Value                                                                                          |
| -------------------------- | ---------------------------------------------------------------------------------------------- |
| MDE–Intune connector       | Connected (Defender portal → Settings → Endpoints → Advanced features → Intune connection: On) |
| Client config package type | Auto from connector                                                                            |
| Sample sharing             | Send all samples                                                                               |
| Telemetry reporting        | Regular                                                                                        |
| Assignment                 | All Devices                                                                                    |

Onboarding status at initial deployment (2026-03-25): 2 of 4 test devices onboarded. All enrolled devices onboard automatically on first policy check-in.

---

## 7. Configuration Profiles

### 7.1 CFG-[Client]-KerberosTGT

Enables cloud-only Entra-joined devices to retrieve a Kerberos TGT at logon. Required for SMB authentication to Azure Files shares and NTFS permission enforcement.

| Setting    | Value                                                                             |
| ---------- | --------------------------------------------------------------------------------- |
| Type       | Custom OMA-URI                                                                    |
| OMA-URI    | `./Device/Vendor/MSFT/Policy/Config/Kerberos/CloudKerberosTicketRetrievalEnabled` |
| Value      | `1` (Integer)                                                                     |
| Assignment | All Devices                                                                       |

> Azure Files SMB access from enrolled devices is confirmed working. The exact identity authentication configuration on `[storage-account-1]` was managed by a colleague and is not fully documented here — see `azr-asbuilt-infrastructure-v01.md` §8.4 for the storage account authentication model.

### 7.2 CFG-[Client]-OneDrive (+ KFM)

Settings Catalog profile imported from [Source Tenant] source tenant via Graph API on 2026-03-20. The only change from the [Source Tenant] source profile was the KFM tenant ID (updated to [Client] GUID).

| Setting                | Value                                                                     |
| ---------------------- | ------------------------------------------------------------------------- |
| Type                   | Settings Catalog (MDM)                                                    |
| Platform               | Windows 10 / 11                                                           |
| Tenant ID ([Client]) | `[destination-tenant-id]`                                    |
| Assignment             | `GRP-[Client]-AutopilotDevices` (assigned post go-live, confirmed 2026-04-09) |
| Import method          | Custom automation (Microsoft Graph API)                                   |

**Settings (6 total):**

| #   | Policy                            | Effect                                                                                                         |
| --- | --------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| 1   | `SilentAccountConfig`             | Auto-signs user into OneDrive via Entra SSO — no credential prompt                                             |
| 2   | `KFMOptInNoWizard`                | Silently redirects Desktop, Documents, Pictures to OneDrive; Tenant ID: `[destination-tenant-id]` |
| 3   | `KFMOptInWithWizard`              | Opt-in wizard as visible fallback; blank tenant ID (targets signed-in tenant)                                  |
| 4   | `FilesOnDemandEnabled`            | Cloud placeholders in File Explorer; files downloaded on first open                                            |
| 5   | `DisablePersonalSync`             | Blocks consumer Microsoft account from OneDrive on this device                                                 |
| 6   | `SharedContentDeleteConfirmation` | Confirmation dialog before deleting shared files                                                               |

> **KFM scope note:** Known Folder Move was originally out of scope. A decision was made post-design to include KFM as part of the device management workstream to ensure ongoing data protection on new endpoints. This was an expansion of the original engagement scope. The KFM settings are correctly configured and active on enrolled devices — no profile change is required to manage or adjust KFM post-handover.

### 7.3 CFG-[Client]-DeviceRestrict

Device lockdown settings: camera, Microsoft Store, game DVR, consumer features, Cortana.

| Assignment | `GRP-[Client]-AutopilotDevices` |
|------------|------------------------------|

### 7.4 CFG-[Client]-WinUpdate (Delivery Optimisation)

Controls Windows Update and app download peer-to-peer sharing to reduce internet bandwidth consumption.

| Setting                                | Value                                                                     |
| -------------------------------------- | ------------------------------------------------------------------------- |
| DO Download Mode                       | HTTP blended with peering behind same NAT — P2P within local network only |
| DO Restrict Peer Selection By          | Subnet mask                                                               |
| DO Percentage Max Background Bandwidth | 25%                                                                       |
| DO Allow VPN Peer Caching              | Disabled — suppresses P2P through Always-On VPN tunnel                    |
| DO Min Battery Percentage To Upload    | 40%                                                                       |
| Assignment                             | All Devices                                                               |

### 7.5 CFG-[Client]-VPN-AzureGateway

Always On Azure VPN Gateway profile. Deploys the `[client]VPN` connection to all enrolled Windows devices. Connects automatically when the device is outside the `[client-domain]` trusted network.

| Setting            | Value                                                                           |
| ------------------ | ------------------------------------------------------------------------------- |
| Type               | Custom OMA-URI (VPNv2 CSP)                                                      |
| VPN mode           | Always On                                                                       |
| Authentication     | Entra ID (Azure AD)                                                             |
| Gateway FQDN       | `azuregateway-[GUID]-51bbc318a352.vpn.azure.com`  |
| Trusted network    | `[client-domain]`                                                          |
| Assignment         | All Users                                                                       |
| Full configuration | `epm-config-profile-vpn-v01.md` (includes full XML payload and troubleshooting) |

> **Note:** Intune requires the VPNv2 CSP `VPNProfile` XML wrapper — the raw Azure VPN Client export cannot be uploaded directly. The Azure VPN Client app must be deployed to devices before this profile is assigned.
>
> ERP access via VPN is confirmed working. ERP servers were built fresh in Azure (not V2V migrated); application is fully installed and tested. See `azr-asbuilt-infrastructure-v01.md` for infrastructure detail.

### 7.6 CFG-[Client]-WiFiCert — Not Deployed

| Status          | Deferred — alternative Wi-Fi profile implemented at go-live                                             |
| --------------- | ------------------------------------------------------------------------------------------------------- |
| Reason          | Certificate-based Wi-Fi (PKI/SCEP) requires a certificate delivery infrastructure decision not yet made |
| Action required | Confirm certificate/SCEP approach; deploy when PKI is available                                         |
| Open item       | E-OI-03                                                                                                 |

---

## 8. Validation Summary

Full test case results are recorded in `epm-validation-device-migration-v01.md`.

| Area | Total | Pass | Warn | Fail | Pending |
|------|-------|------|------|------|---------|
| A1 — Pre-provisioning | 5 | 5 | 0 | 0 | 0 |
| A2 — Enrolment setup | 3 | 3 | 0 | 0 | 0 |
| A3 — Policy deployment | 7 | 7 | 0 | 0 | 0 |
| A4 — OneDrive readiness | 2 | 0 | 1 | 1 | 0 |
| A5 — Pilot execution | 7 | 7 | 0 | 0 | 0 |
| A6 — Production rollout | 2 | 1 | 1 | 0 | 0 |
| A7 — Post-provisioning | 2 | 2 | 0 | 0 | 0 |
| **Total** | **28** | **25** | **2** | **1** | **0** |

- **TC-EPM-16** (Warn): BitTitan migration completed but required mopup and follow-up passes post-rollout.
- **TC-EPM-17** (Fail): The recommended pre-reset data check was not performed. Confirming per-user OneDrive completeness before each device reset was intended as a best practice rather than a formally enforced control; it was not carried out prior to rollout. This carried significant data loss risk for any user whose local data had not been synced to OneDrive before their device was wiped — recorded as deviation D2 (see §9).
- **TC-EPM-25** (Warn): 65 of the expected ~66 devices enrolled; 18 of those not correctly enrolled via Autopilot and require Phase 2 remediation (E-OI-01). Rollout was client-managed with limited [Provider] oversight.
- **TC-EPM-26** (Pass for 47 devices): All correctly enrolled devices confirmed Compliant. The 18 devices requiring remediation are not under Intune management and cannot be assessed for compliance until re-enrolled.

---

## 9. Design Deviations

| ID    | Item                                                            | Design Intent                                                                                                    | Actual Deployed                                                                                                                                                                              | Impact                                                                                                                                                                                                                                                               |
| ----- | --------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| D1    | No dedicated pilot wave                                         | Pilot wave (1–2 devices) with formal sign-off before production rollout                                          | Project went directly to full production rollout on 2026-03-31; no formal pilot separation                                                                                                   | High — no opportunity to identify issues before all devices were reset; rollout validated during production wave                                                                                                                                                     |
| D2    | Per-user OneDrive data check not performed before device resets | Per-user OneDrive data completeness recommended and written user acknowledgement sought before each device reset | The per-user check and acknowledgement were not carried out — treated as a recommended step rather than an enforced control; confirmations and validation occurred after rollout, not before | High risk — any user whose local data had not synced to OneDrive before their device was reset would have suffered permanent, unrecoverable data loss. No known permanent data loss was reported, but completeness was not formally verified per user prior to reset |
| D3    | BitTitan mopup passes required                                  | BitTitan migration confirmed 100% complete (0 errors, 0 remaining) before device resets                          | BitTitan migration completed but required mopup and follow-up passes post-rollout                                                                                                            | Medium — residual data gaps addressed post-rollout; no known permanent data loss                                                                                                                                                                                     |
| D-030 | Graph passwordProfile PATCH blocked                             | Password reset via standard Graph API `PATCH /users/{id}/passwordProfile`                                        | CA policy blocks that endpoint; Authentication Methods REST API used instead (custom automation)                                                                                             | None — equivalent outcome; REST API produces same result                                                                                                                                                                                                             |
| D4    | Client-managed rollout; 18 devices not correctly enrolled       | [Provider]-supervised rollout with per-device validation before each wipe                                          | Rollout was executed by the client; [Provider] had limited oversight. 65 devices enrolled; 47 correctly; 18 Autopilot process incomplete — no policies applied on those devices                | High — 18 unmanaged devices in production. Phase 2 remediation required under [Provider] ownership (E-OI-01)                                                                                                                                                           |

---

## 10. Post-Handover Recommendations

| #   | Recommendation                                                                                                                                                                                                                                                                                | Priority |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- |
| 1   | **Complete Autopilot re-enrolment for 18 devices (Phase 2)** — 18 devices are enrolled but not correctly Autopilot-provisioned; no Intune policies are applied on those devices. [Provider] strongly recommends owning this remediation activity rather than leaving it to the client (E-OI-01) | High     |
| 2   | **Enforce Conditional Access MFA policy** — move "Require MFA — All Users" from Report-only to Enabled                                                                                                                                                                                        | High     |
| 3   | **Deploy and test `SEC-[Client]-Firewall`** — deferred post-go-live; settings documented in `epm-config-intune-v01.md`; deploy to `GRP-[Client]-AutopilotDevices` after structured testing (E-OI-02)                                                                                                  | Medium   |
| 4   | **Progress ASR rules from Audit to Block** — review Defender portal ASR report; no false positives identified post-rollout; progress rules to Block mode when comfortable (E-OI-04)                                                                                                           | Medium   |
| 5   | **Confirm and deploy `CFG-[Client]-WiFiCert`** — certificate-based Wi-Fi deferred; confirm PKI/SCEP delivery method and deploy when infrastructure is available (E-OI-03)                                                                                                                         | Low      |
| 6   | **Implement a formal RBAC model** — role assignments across Entra ID and Intune were configured to meet immediate operational needs; a structured RBAC review defining least-privilege roles by function was out of scope and should be completed post-handover                               | Medium   |

---

## 11. Document Control

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-04-20 | [Admin 2] ([Provider]) | Initial as-built record — compiled from delivery documents, runbook, test cases, validation record, and acceptance criteria |

### Related Documents

| Document | Purpose |
|----------|---------|
| `epm-design-autopilot-v01.md` | Original design document — scope, architecture, risks |
| `epm-runbook-autopilot-v01.md` | Phase-by-phase deployment runbook |
| `epm-config-intune-v01.md` | Full Intune/Entra object settings and rationale |
| `epm-config-profile-onedrive-v01.md` | OneDrive Settings Catalog profile — settings and import procedure |
| `epm-config-profile-vpn-v01.md` | VPN profile — full XML payload, deployment steps, troubleshooting |
| `epm-validation-device-migration-v01.md` | Full test case results (28 TCs) |
| `epm-acceptance-device-migration-v01.md` | SOW acceptance criteria mapping and open items |
| `epm-sop-device-management-v01.md` | Post-go-live device management SOPs (onboarding, offboarding, compliance) |
| `m365-asbuilt-tenant-v01.md` | M365 tenant as-built — OneDrive data migration, Exchange Online, email security |
| `azr-asbuilt-infrastructure-v01.md` | Azure infrastructure as-built — VPN Gateway, Azure Files, ERP, Universal Print |
