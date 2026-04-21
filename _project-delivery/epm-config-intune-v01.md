# [Client] — Intune Configuration Guide

| Field        | Value                                                                       |
| ------------ | --------------------------------------------------------------------------- |
| Date         | 2026-04-09                                                                  |
| Go-live status | Completed 31 March 2026                                                   |
| Status       | Completed                                                                   |
| Tenant       | [Client] ([Client] Scaffolding Pty Ltd)                                       |
| Profile docs | [`epm-config-profile-onedrive-v01.md`](epm-config-profile-onedrive-v01.md) · [`epm-config-profile-vpn-v01.md`](epm-config-profile-vpn-v01.md) |

Reference guide for all Intune and Entra objects configured in the [Client] tenant. Each section covers one named policy or profile: settings, values, and rationale. Done items are marked ✅; pending items are marked ⏳.

---

## Master Checklist

### Entra Groups
- [x] `GRP-[Client]-AutopilotDevices` — all enrolled devices
- [x] `GRP-[Client]-PilotDevices` — pilot/test devices

### Autopilot & Enrollment
- [x] `AP-[Client]-UserDriven` — Autopilot deployment profile
- [x] `APP-[Client]-M365Apps` — Microsoft 365 Apps suite
- [x] `ESP-[Client]-Default` — Enrollment Status Page

### Windows Update Rings
- [x] `UPD-[Client]-Standard` — standard ring (all devices)
- [x] `UPD-[Client]-Pilot` — accelerated pilot ring

### Security Policies
- [x] `SEC-[Client]-Baseline` — Windows Security Baseline (24H2)
- [ ] `SEC-[Client]-Firewall` — Defender Firewall (not deployed — deferred post go-live)
- [x] `SEC-[Client]-BitLocker` — BitLocker disk encryption
- [x] `SEC-[Client]-LAPS` — Local admin password solution
- [x] `SEC-[Client]-AccountProtect` — Credential Guard
- [x] `SEC-[Client]-WHfB` — Windows Hello for Business

### Microsoft Defender
- [x] `DEF-[Client]-AV` — Antivirus
- [x] `DEF-[Client]-ASR` — Attack Surface Reduction
- [x] `DEF-[Client]-EDR` — Endpoint detection & response

### Configuration Profiles
- [x] `CFG-[Client]-KerberosTGT` — Entra Kerberos TGT (Azure Files SMB)
- [x] `CFG-[Client]-OneDrive` — OneDrive Settings Catalog profile (silent account config, KFM, Files on Demand)
- [x] `CFG-[Client]-DeviceRestrict` — Device restrictions
- [ ] `CFG-[Client]-WiFiCert` — Certificate-based Wi-Fi (not deployed — alternative Wi-Fi profile used at go-live)
- [x] `CFG-[Client]-WinUpdate` — Delivery optimisation
- [x] `CFG-[Client]-VPN-AzureGateway` — Always On Azure VPN Gateway (Entra ID auth)

---

## Naming Conventions

All Intune and Entra objects for this project follow `PREFIX-[Client]-<Name>`.

| Object type                  | Pattern                  | Example                     |
| ---------------------------- | ------------------------ | --------------------------- |
| Entra device group           | `GRP-[Client]-<Purpose>`     | `GRP-[Client]-AutopilotDevices` |
| Autopilot profile            | `AP-[Client]-<Type>`         | `AP-[Client]-UserDriven`        |
| Enrollment Status Page       | `ESP-[Client]-<Name>`        | `ESP-[Client]-Default`          |
| Intune app                   | `APP-[Client]-<Name>`        | `APP-[Client]-M365Apps`         |
| Update ring                  | `UPD-[Client]-<Name>`        | `UPD-[Client]-Standard`         |
| Security policy              | `SEC-[Client]-<Name>`        | `SEC-[Client]-Baseline`         |
| Configuration profile        | `CFG-[Client]-<Name>`        | `CFG-[Client]-KerberosTGT`      |
| Defender policy              | `DEF-[Client]-<Name>`        | `DEF-[Client]-AV`               |

---

## Entra Groups

### GRP-[Client]-AutopilotDevices ✅

**Where:** Entra admin center → Groups → New group

| Setting     | Value                                                                |
| ----------- | -------------------------------------------------------------------- |
| Group name  | `GRP-[Client]-AutopilotDevices`                                          |
| Group type  | Security                                                             |
| Membership  | Assigned                                                             |
| Description | Autopilot target devices for [Client] tenant setup and testing |

### GRP-[Client]-PilotDevices ✅

**Where:** Entra admin center → Groups → New group

| Setting     | Value                                                        |
| ----------- | ------------------------------------------------------------ |
| Group name  | `GRP-[Client]-PilotDevices`                                      |
| Group type  | Security                                                     |
| Membership  | Assigned                                                     |
| Description | Pilot/test devices for accelerated update ring UPD-[Client]-Pilot |

---

## Autopilot & Enrollment

### AP-[Client]-UserDriven ✅

**Where:** Intune admin center → Devices → Windows enrollment → Deployment profiles → Create profile → Windows PC

| Setting               | Value                         |
| --------------------- | ----------------------------- |
| Profile name          | `AP-[Client]-UserDriven`          |
| Deployment mode       | User-driven                   |
| Join type             | Microsoft Entra ID            |
| Device name template  | `DST-%SERIAL%`               |
| Skip privacy settings | Yes                           |
| Skip Cortana          | Yes                           |
| Skip OEM registration | Yes                           |
| Skip OneDrive setup   | Yes                           |
| Assignment            | `All Devices`                 |

### APP-[Client]-M365Apps ✅

**Where:** Intune → Apps → Windows → Add → App type: Microsoft 365 Apps for Windows 10 and later

| Setting               | Value                                     |
| --------------------- | ----------------------------------------- |
| App suite name        | `APP-[Client]-M365Apps`                       |
| Apps to include       | Word, Excel, Outlook, PowerPoint, OneNote |
| Update channel        | Monthly Enterprise Channel                |
| Architecture          | 64-bit                                    |
| Remove other versions | Yes                                       |

**Assignment:** Intune → Apps → Windows → `APP-[Client]-M365Apps` → Properties → Assignments

| Setting         | Value                       |
| --------------- | --------------------------- |
| Assignment type | Required                    |
| Target group    | `All Devices`               |

### ESP-[Client]-Default ✅

**Where:** Intune → Devices → Windows enrollment → Enrollment Status Page → Create

| Setting                              | Value                       |
| ------------------------------------ | --------------------------- |
| Profile name                         | `ESP-[Client]-Default`          |
| Show app and profile config progress | Yes                         |
| Block device use until installed     | Yes                         |
| Apps to track                        | `APP-[Client]-M365Apps`         |
| Assignment                           | `All Devices`               |

---

## Windows Update Rings

### UPD-[Client]-Standard ✅

**Where:** Intune → Devices → Windows → Update rings for Windows 10 and later → Create

Target: `GRP-[Client]-AutopilotDevices` (exclude `GRP-[Client]-PilotDevices`)

#### Update settings

| Setting                         | Value                        |
| ------------------------------- | ---------------------------- |
| Servicing channel               | General Availability Channel |
| Microsoft product updates       | Allow                        |
| Windows drivers                 | Allow                        |
| Quality update deferral period  | 7 days                       |
| Feature update deferral period  | 30 days                      |
| Feature update uninstall window | 10 days                      |

#### User experience settings

| Setting                           | Value                                                     |
| --------------------------------- | --------------------------------------------------------- |
| Automatic update behavior         | Auto install and restart at maintenance time              |
| Active hours start                | 8 AM                                                      |
| Active hours end                  | 6 PM                                                      |
| Restart checks                    | Allow                                                     |
| Option to pause Windows updates   | Disable                                                   |
| Option to check for Windows updates | Enable                                                  |
| Change notification update level  | Turn off all notifications excluding restart warnings     |

#### Deadline settings

| Setting                      | Value  |
| ---------------------------- | ------ |
| Deadline for quality updates | 5 days |
| Deadline for feature updates | 7 days |
| Grace period                 | 2 days |
| Auto-restart before deadline | No     |

---

### UPD-[Client]-Pilot ✅

**Where:** Intune → Devices → Windows → Update rings for Windows 10 and later → Create

Target: `GRP-[Client]-PilotDevices` — receives updates before Standard ring to catch issues early. Exclude pilot devices from `UPD-[Client]-Standard` to avoid duplicate ring assignment.

#### Update settings

| Setting                         | Value                        |
| ------------------------------- | ---------------------------- |
| Servicing channel               | General Availability Channel |
| Microsoft product updates       | Allow                        |
| Windows drivers                 | Allow                        |
| Quality update deferral period  | 0 days                       |
| Feature update deferral period  | 7 days                       |
| Feature update uninstall window | 10 days                      |

#### User experience settings

Same as `UPD-[Client]-Standard`.

#### Deadline settings

| Setting                      | Value  |
| ---------------------------- | ------ |
| Deadline for quality updates | 2 days |
| Deadline for feature updates | 3 days |
| Grace period                 | 1 day  |
| Auto-restart before deadline | No     |

---

## Security Policies

### SEC-[Client]-Baseline ✅

**Where:** Intune → Endpoint security → Security baselines → Security Baseline for Windows 10 and later → Create profile

| Setting          | Value                                       |
| ---------------- | ------------------------------------------- |
| Profile name     | `SEC-[Client]-Baseline`                         |
| Baseline version | Latest available (based on Windows 11 24H2) |
| All settings     | Accept defaults (Microsoft recommended) except overrides noted below |
| Assignment       | `All Devices`                               |

**Baseline overrides (non-default values):**

| Setting | Default | Configured value | Reason | Date |
|---|---|---|---|---|
| Min Device Password Length | >8 (baseline default) | 8 | Client feedback -- default too long for users | 2026-03-25 |

> This baseline covers broad hardening (Defender, Firewall, credential protection, audit policies). The individual policies below override or extend specific areas. Apply baseline first, then layer the others on top.

---

### SEC-[Client]-BitLocker ✅

**Where:** Intune → Endpoint security → Disk encryption → Create policy → **Windows** → BitLocker

> Uses **Settings Catalog format** (the old "Windows 10 and later" BitLocker template is deprecated for new creation).

#### OS drive

| Setting                                  | Value           |
| ---------------------------------------- | --------------- |
| Require device encryption                | Yes             |
| OS drive encryption method               | XTS-AES 128-bit |
| Startup authentication required          | Yes             |
| Compatible TPM startup                   | Required        |
| Compatible TPM startup PIN               | Not allowed     |
| Recovery key backup                      | Entra ID        |
| Block access without BitLocker           | Yes             |
| Allow Warning For Other Disk Encryption  | Block           |
| Allow Standard User Encryption           | Allow           |

#### Fixed drives

| Setting                       | Value           |
| ----------------------------- | --------------- |
| Fixed drive encryption method | XTS-AES 128-bit |
| Recovery key backup           | Entra ID        |

#### Removable drives

| Setting                   | Value          |
| ------------------------- | -------------- |
| Removable drive BitLocker | Not configured |

**Assignment:** `GRP-[Client]-AutopilotDevices`

> TPM must be present and enabled in device firmware. Recovery keys are automatically escrowed to Entra ID — accessible via Entra admin center → Devices → device → Recovery keys.

---

## Configuration Profiles

### CFG-[Client]-KerberosTGT ✅

**Where:** Intune → Devices → Configuration → Create → Windows 10 and later → Templates → Custom

**Purpose:** Enables cloud-only Entra-joined devices to retrieve a Kerberos TGT at logon. Required for SMB authentication to Azure Files shares and NTFS permission enforcement.

| Setting      | Value                       |
| ------------ | --------------------------- |
| Profile name | `CFG-[Client]-KerberosTGT`      |
| Platform     | Windows 10 and later        |
| Profile type | Templates → Custom          |
| Assignment   | `All Devices`               |

#### OMA-URI settings

| Field     | Value                                                                                              |
| --------- | -------------------------------------------------------------------------------------------------- |
| Name      | Enable Entra Kerberos TGT Retrieval                                                                |
| OMA-URI   | `./Device/Vendor/MSFT/Policy/Config/Kerberos/CloudKerberosTicketRetrievalEnabled`                 |
| Data type | Integer                                                                                            |
| Value     | `1`                                                                                                |

---

### CFG-[Client]-OneDrive ✅

**Where:** Imported via Graph API (`POST /beta/deviceManagement/configurationPolicies`) using `src/endpoint-mgmt/Import-DstIntuneOneDriveProfile.ps1`

**Purpose:** Configures the OneDrive sync client on [Client] managed devices. Delivers zero-touch OneDrive activation after Autopilot enrolment — silent sign-in, folder redirection (KFM), Files on Demand, and personal account block.

| Field | Value |
|-------|-------|
| Profile name | `CFG-[Client]-OneDrive` |
| Type | Settings Catalog (MDM) |
| Platform | Windows 10 / 11 |
| Assignment | `All Users`                                                            |
| Imported | 2026-03-20 |
| Source | [Source Tenant] `OneDrive` profile, exported via `Get-SrcIntuneProfile.ps1` |
| Full configuration detail | [`epm-config-profile-onedrive-v01.md`](epm-config-profile-onedrive-v01.md) |

#### Settings (6 total)

| # | Policy | Effect |
|---|--------|--------|
| 1 | `SilentAccountConfig` | Auto-signs user into OneDrive via Entra SSO — no prompt |
| 2 | `KFMOptInNoWizard` | Silently redirects Desktop, Documents, Pictures to OneDrive; Tenant ID = [Client] `224bdd74-...` |
| 3 | `KFMOptInWithWizard` | Opt-in wizard as fallback; tenant ID blank (targets signed-in tenant) |
| 4 | `FilesOnDemandEnabled` | Cloud placeholders in File Explorer; files downloaded on first open |
| 5 | `DisablePersonalSync` | Blocks consumer Microsoft account from OneDrive on this device |
| 6 | `SharedContentDeleteConfirmation` | Confirmation dialog before deleting shared files |

> **KFM note:** Known Folder Move is deferred / out of scope for this engagement. The settings are in the profile and correctly configured for [Client] — they will activate once the profile is assigned to devices. No profile change is needed to activate KFM later.

---

## Security Policies

### SEC-[Client]-Firewall — Not deployed ❌

> **Not deployed post go-live.** Deferred due to risk of disruption without structured testing. Settings below are the intended configuration for future deployment if approved.

**Where:** Intune → Endpoint security → Firewall → Create policy → **Windows** → Microsoft Defender Firewall

> Uses **Settings Catalog format** — settings are browsed and added from the catalog rather than a pre-built form.

| Profile | Setting                    | Value   |
| ------- | -------------------------- | ------- |
| Domain  | Firewall                   | Enabled |
| Domain  | Inbound connections        | Block   |
| Domain  | Outbound connections       | Allow   |
| Private | Firewall                   | Enabled |
| Private | Inbound connections        | Block   |
| Private | Outbound connections       | Allow   |
| Public  | Firewall                   | Enabled |
| Public  | Inbound connections        | Block   |
| Public  | Outbound connections       | Allow   |
| Public  | Stealth mode               | Enabled |
| All     | Log dropped packets        | Yes     |
| All     | Log successful connections | No      |

**Assignment:** `GRP-[Client]-AutopilotDevices`

---

### SEC-[Client]-LAPS ✅

**Where:** Intune → Endpoint security → Account protection → Create policy → **Windows** → **Local admin password solution (Windows LAPS)**

> LAPS is a separate profile type from Account protection (split July 2024). Create this policy independently.

| Setting                     | Value                                                        |
| --------------------------- | ------------------------------------------------------------ |
| Profile name                | `SEC-[Client]-LAPS`                                              |
| Backup directory            | Azure Active Directory (Entra ID)                            |
| Password age (days)         | 30                                                           |
| Password length             | 20                                                           |
| Password complexity         | Large letters + small letters + numbers + special characters |
| Post-authentication actions | Reset password + sign out                                    |

**Assignment:** `All Devices`

> After policy applies, retrieve the current local admin password via Entra admin center → Devices → select device → Local admin password. Password rotates automatically on the configured schedule.

---

### SEC-[Client]-AccountProtect ✅

**Where:** Intune → Endpoint security → Account protection → Create policy → **Windows** → **Account protection (Preview)**

> As of July 2024 this profile covers Credential Guard and Windows Hello for Business. LAPS is a separate profile — see `SEC-[Client]-LAPS` above.

| Setting          | Value                     |
| ---------------- | ------------------------- |
| Profile name     | `SEC-[Client]-AccountProtect` |
| Credential Guard | Enabled with UEFI lock    |

**Assignment:** `All Devices`

> Windows Hello for Business is configured separately — see `SEC-[Client]-WHfB` below.

---

### SEC-[Client]-WHfB ✅

**Where:** Intune → Endpoint security → Account protection → Create policy → **Windows 10, Windows 11, and Windows Server** → **Account protection**

> The standalone "Windows Hello for Business" profile type was removed (July 2024). WHfB settings now live inside the **Account protection** profile — configure the Windows Hello for Business section within the profile settings. This is a second Account protection profile alongside `SEC-[Client]-AccountProtect`; Intune merges both on the device.

#### Device-scoped settings

| Setting                                    | Value          | Notes                                              |
| ------------------------------------------ | -------------- | -------------------------------------------------- |
| Profile type                               | Account protection | Select within the Account protection profile   |
| Use Windows Hello For Business (Device)    | Enable         | Core enablement                                    |
| Require Security Device                    | Enable         | TPM confirmed present (required by BitLocker)      |
| Facial Features Use Enhanced Anti Spoofing | Enable         | Security best practice for face auth               |
| Enable PIN Recovery                        | Enable         | Self-service PIN reset — no IT involvement needed  |
| Minimum PIN Length                         | 8              | Matches baseline password length override          |
| Maximum PIN Length                         | 127            | Default — no restriction                           |
| Lowercase Letters                          | 2 – Disallow   | Keep PIN simple — digits preferred                 |
| Uppercase Letters                          | 2 – Disallow   | Keep PIN simple                                    |
| Special Characters                         | 2 – Disallow   | Keep PIN simple                                    |
| Expiration                                 | 0              | Never expires — reduces helpdesk burden            |
| PIN History                                | 0              | No history requirement                             |
| Use Certificate For On Prem Auth           | Not configured | Cloud-only tenant — no on-prem AD                  |

#### User-scoped settings

All user-scoped settings left **Not configured** — device-scoped settings above take precedence for all users on the device.

**Assignment:** `All Devices`

> WHfB replaces the Windows password at sign-in with a PIN or biometric (face/fingerprint). The credential is TPM-backed and never leaves the device — materially more phishing-resistant than a password. PIN is digits-only, minimum 8 characters, never expires.

---

## Microsoft Defender

### DEF-[Client]-AV ✅

**Where:** Intune → Endpoint security → Antivirus → Create policy → Windows → Microsoft Defender Antivirus

> Minimal profile — essential protection enabled, nothing aggressive. PUA and Network Protection in audit mode to avoid false-positive disruption.

#### Core protection

| Setting                                              | Value            |
| ---------------------------------------------------- | ---------------- |
| Allow Realtime Monitoring                            | Allowed          |
| Allow Behavior Monitoring                            | Allowed          |
| Allow Cloud Protection                               | Allowed          |
| Allow scanning of all downloaded files and attachments | Allowed        |
| Allow Script Scanning                                | Allowed          |
| Allow Archive Scanning                               | Allowed          |
| Allow On Access Protection                           | Allowed          |
| Submit Samples Consent                               | Send safe samples |

#### Audit mode (not block)

| Setting                  | Value      | Reason                                                          |
| ------------------------ | ---------- | --------------------------------------------------------------- |
| PUA Protection           | Audit      | Logs potentially unwanted apps without blocking business tools  |
| Enable Network Protection | Audit mode | Monitors without blocking — avoids disruption to LOB traffic   |

#### Scheduled scanning

| Setting                            | Value          | Notes                                          |
| ---------------------------------- | -------------- | ---------------------------------------------- |
| Scan Parameter                     | Quick scan (1) | Full scan avoided — too resource-heavy         |
| Schedule Scan Day                  | Every day (0)  | Daily quick scan                               |
| Schedule Quick Scan Time           | 120            | 2:00 AM — outside business hours               |
| Randomize Schedule Task Times      | Enabled        | Staggers scans across devices                  |
| Disable Catchup Full Scan          | Enabled        | Prevents heavy catch-up scan after device was off |
| Check For Signatures Before Running Scan | Enabled  | Ensures current definitions are used          |

#### Signature updates

| Setting                   | Value | Notes                                         |
| ------------------------- | ----- | --------------------------------------------- |
| Signature Update Interval | 4     | Every 4 hours — tighter than 8-hour default  |

#### Not configured (left at Windows default)

- **Allow Email Scanning** — redundant; Exchange Online Protection covers this at the gateway
- **Allow Full Scan On Mapped Network Drives** — performance risk
- **Allow Full Scan Removable Drive Scanning** — not needed in minimal profile
- **Allow Scanning Network Files** — can cause slowness on file share access
- **Cloud Block Level** — left at default (not High or Zero Tolerance)
- **Avg CPU Load Factor** — default (50%)
- **Threat Severity Default Actions** — Windows defaults (Quarantine for High/Severe, Clean for Low/Moderate)

**Assignment:** `All Devices`

---

### DEF-[Client]-ASR ✅

**Where:** Intune → Endpoint security → Attack surface reduction → Create policy → Windows → Attack surface reduction rules

> All rules set to **Audit** mode. Review the Defender portal ASR report across all enrolled devices before switching any rule to Block. See operator notes below.

#### ASR rules

| Rule | Action |
| ---- | ------ |
| Block execution of potentially obfuscated scripts | Audit |
| Block Office communication application from creating child processes | Audit |
| Block all Office applications from creating child processes | Audit |
| Block Win32 API calls from Office macros | Audit |
| Block executable files from running unless they meet a prevalence, age, or trusted list criterion | Audit |
| Block JavaScript or VBScript from launching downloaded executable content | Audit |
| Block untrusted and unsigned processes that run from USB | Audit |
| Block Adobe Reader from creating child processes | Audit |
| Block credential stealing from the Windows local security authority subsystem | Audit |
| Block Webshell creation for Servers | Audit |
| Block abuse of exploited vulnerable signed drivers (Device) | Audit |
| Block persistence through WMI event subscription | Audit |
| Block use of copied or impersonated system tools | Audit |
| Block Office applications from injecting code into other processes | Audit |
| Use advanced protection against ransomware | Audit |
| Block process creations originating from PSExec and WMI commands | Audit |
| Block Office applications from creating executable content | Audit |
| Block rebooting machine in Safe Mode | Audit |
| Block executable content from email client and webmail | Audit |

#### Controlled Folder Access

Not configured — separate feature, out of scope for initial ASR pass.

#### Exclusions

None configured at this stage.

**Assignment:** `All Devices`

> **Before switching any rule to Block**, review the ASR audit report in Defender portal → Reports → Attack surface reduction. Two rules commonly generate false positives and need careful review:
> - **Block executable files from running unless they meet prevalence/age/trusted list** — can flag infrequently-used or bespoke LOB tools not yet recognised by the cloud reputation service.
> - **Block process creations from PSExec and WMI** — will flag legitimate IT remote management tools; confirm no operational impact before enabling Block.

---

### DEF-[Client]-EDR ✅

**Where:** Intune → Endpoint security → Endpoint detection and response → Create policy → Windows → Endpoint detection and response

#### Prerequisite — Connect MDE to Intune (once-off, tenant level)

> This step must be completed before the policy will function. It is a tenant-level connector, not a per-policy setting. Do it once.

1. **Microsoft Defender portal** → Settings → Endpoints → Advanced features → **Microsoft Intune connection** → toggle **On**
2. **Intune admin center** → Tenant administration → Connectors and tokens → Microsoft Defender for Endpoint → confirm status shows **Connected**

#### Policy settings

| Setting                           | Value                                      |
| --------------------------------- | ------------------------------------------ |
| Profile name                      | `DEF-[Client]-EDR`                             |
| Platform                          | Windows 10, Windows 11, and Windows Server |
| Profile type                      | Endpoint detection and response            |
| Client configuration package type | Auto from connector                        |
| Sample sharing                    | Send all samples                           |
| Telemetry reporting frequency     | Regular                                    |

**Assignment:** `All Devices`

> **Auto from connector** uses the live tenant connector above — no manual onboarding package download needed. If the connector is not yet set up, this option will be greyed out in the portal.

**Onboarding status (2026-03-25):** 2 / 4 devices onboarded. Policy active — remaining devices will onboard on next check-in.

---

## Configuration Profiles

### CFG-[Client]-DeviceRestrict ✅

**Where:** Intune → Devices → Configuration → Create → Windows 10 and later → Templates → Device restrictions

> Deployed and assigned to `GRP-[Client]-AutopilotDevices`. Covers device lockdown settings (camera, Microsoft Store, game DVR, consumer features, Cortana).

---

### CFG-[Client]-WiFiCert — Not deployed ❌

**Where:** Intune → Devices → Configuration → Create → Windows 10 and later → Templates → Wi-Fi

> **Not deployed post go-live.** An alternative Wi-Fi profile was implemented at go-live instead. Certificate-based Wi-Fi (PKI/SCEP) remains deferred — confirm certificate delivery method before creating this profile. Assign to `GRP-[Client]-AutopilotDevices` when ready.

---

### CFG-[Client]-WinUpdate ✅

**Where:** Intune → Devices → Configuration → Create → Windows 10 and later → Templates → Delivery Optimization

> Controls peer-to-peer download mode and bandwidth limits for Windows Update and app downloads. Companion to the update rings — reduces internet bandwidth consumption by having devices share downloads locally.

#### Peering

| Setting                       | Value      | Notes                                                          |
| ----------------------------- | ---------- | -------------------------------------------------------------- |
| DO Download Mode              | HTTP blended with peering behind the same NAT (1) | P2P within local network only; no internet peering             |
| DO Restrict Peer Selection By | Subnet mask (1)                                   | Tightens peer scope to local subnet; avoids cross-VLAN peering |

#### Bandwidth

| Setting                               | Value | Notes                                                              |
| ------------------------------------- | ----- | ------------------------------------------------------------------ |
| DO Percentage Max Background Bandwidth | 25   | Background updates capped at 25% of available link — protects business traffic |

#### VPN & Battery

| Setting                              | Value        | Notes                                                                        |
| ------------------------------------ | ------------ | ---------------------------------------------------------------------------- |
| DO Allow VPN Peer Caching            | Disabled (0) | Suppresses P2P traffic through the Always-On Azure VPN tunnel                |
| DO Min Battery Percentage Allowed To Upload | 40    | Devices below 40% battery will not upload to peers — protects laptop batteries |

#### Not configured

| Setting | Reason not configured |
| ------- | --------------------- |
| DO Group Id / Group Id Source | Group mode not used — no on-prem AD; LAN mode is sufficient |
| DO Cache Host / Cache Host Source | No Microsoft Connected Cache server deployed |
| DO Percentage Max Foreground Bandwidth | Foreground (user-initiated) downloads left uncapped — capping would impact UX noticeably |
| Business hours bandwidth limits | Background percentage cap is sufficient at this org size |
| DO Delay Foreground/Background Download From Http | No cache server — delay is only useful to force P2P first |
| DO Min RAM / Disk / File Size To Cache | Windows defaults are appropriate; no unusual device constraints |
| DO Max Cache Size / Age / Absolute Max | Windows defaults acceptable (3-day retention, 20 GB max) |
| DO Monthly Upload Data Cap | In LAN mode, upload is only to local peers — no internet upload concern |

**Assignment:** `All Devices`

---

### CFG-[Client]-VPN-AzureGateway ✅

**Where:** Intune → Devices → Configuration → Create → Windows 10 and later → Templates → Custom (OMA-URI — VPNv2 CSP)

**Purpose:** Deploys the Always On Azure VPN Gateway connection to [Client] managed Windows devices. The VPN connects automatically when a device is outside the `[client-domain]` trusted network, providing remote access to Azure-hosted resources (Azure Files, internal DNS, application servers) using Entra ID authentication. The Azure VPN Client app (`Microsoft.AzureVpn`) must be deployed separately via Intune Apps before this profile is assigned.

| Setting          | Value                                                                                             |
| ---------------- | ------------------------------------------------------------------------------------------------- |
| Profile name     | `CFG-[Client]-VPN-AzureGateway`                                                                       |
| Type             | Custom OMA-URI (VPNv2 CSP)                                                                        |
| VPN mode         | Always On                                                                                         |
| Auth             | Entra ID (Azure AD)                                                                               |
| Gateway FQDN     | `azuregateway-[GUID]-51bbc318a352.vpn.azure.com`                   |
| Trusted network  | `[client-domain]`                                                                            |
| Assignment       | `All Users`                                                                                       |

> **Important:** Intune requires the VPNv2 CSP `VPNProfile` XML wrapper — the raw Azure VPN Client export (`AzVpnProfile` format) cannot be uploaded to Intune directly. The profile name in the OMA-URI path must exactly match the `<name>` tag inside the embedded XML; a mismatch causes error `0x87d101f4`.

**Full configuration detail:** [`epm-config-profile-vpn-v01.md`](epm-config-profile-vpn-v01.md) — includes full XML payload, deployment steps, verification checklist, and troubleshooting.

---

## Notes

- Apply policies in order: Baseline first, then layer individual policies on top.
- ASR rules must go through audit mode before switching to enforce.
- `CFG-[Client]-WiFiCert` was not deployed — an alternative Wi-Fi profile was used at go-live. Certificate-based Wi-Fi remains deferred pending PKI/SCEP confirmation.
- Most policies target `All Devices` (Intune built-in virtual group). Exceptions: `SEC-[Client]-BitLocker`, `SEC-[Client]-Firewall`, `CFG-[Client]-DeviceRestrict`, `CFG-[Client]-WiFiCert` → `GRP-[Client]-AutopilotDevices`; `CFG-[Client]-OneDrive`, `CFG-[Client]-VPN-AzureGateway` → `All Users`; `UPD-[Client]-Standard` → `GRP-[Client]-AutopilotDevices` exclude `GRP-[Client]-PilotDevices`; `UPD-[Client]-Pilot` → `GRP-[Client]-PilotDevices` only.
- Device naming `DST-%SERIAL%` is applied automatically by the Autopilot profile at enrolment.
