# Work Breakdown Structure — [Client] M365 Tenant Separation

**Progress: 107 / 115 tasks complete**

---

## Foundation

- [x] Fill in `_project/project_charter.md`
- [x] Define all WBS tasks and update progress counter (this file)
- [x] Fill in initial RAID entries in `_project/project_log.md`
- [x] Fill in `_project/decision_log.md`
- [x] Fill in `_project/README.md`

---

## WBS 1 — Azure Infrastructure

### 1.1 Discovery & Documentation

- [x] Author and execute Azure networking discovery script (`Get-DstAzureNetworking.ps1`)
- [x] Author and execute Azure compute discovery script (`Get-DstAzureCompute.ps1`)
- [x] Author and execute Azure storage discovery script (`Get-DstAzureStorage.ps1`)
- [x] Author and execute Azure backup/DR discovery script (`Get-DstAzureBackup.ps1`)
- [x] Author and execute Azure monitoring discovery script (`Get-DstAzureMonitoring.ps1`)
- [x] Author and execute Azure security/RBAC discovery scripts (`Get-DstAzureSecurity.ps1`, `Get-DstAzureRBAC.ps1`)
- [x] Author Azure as-built documents (networking, compute, storage, backup/DR, monitoring, security)

### 1.2 Go-Live Blockers

- [x] Resolve ERP-SQL backup IRPending (seed backup never completed -- go-live blocker)
- [x] Resolve `[storage-account-1]/data` file share backup IRPending (6 TiB -- go-live blocker)
- [x] Configure AADKERB on `[storage-account-1]` storage account (required for Intune Kerberos TGT profile)
- [x] Restrict network access on both storage accounts (`NetworkDefaultAction` = Deny + service endpoints)

### 1.3 Security Hardening

- [x] Remove ForeignGroup Owner assignment from 6 subscriptions
- [x] Remove Guest Gmail account Owner from all management groups
- [x] Upgrade Defender for Cloud to Servers Plan 2 on ERP-PROD and ERP-SQL
- [x] Configure Key Vault for secrets management
- [x] Configure security contacts in Defender for Cloud

### 1.4 VM & Resource Remediation

- [ ] Rightsize ERP-PROD VM (D4s_v5 -> E4s_v5; 16 GB -> 32 GB RAM)
- [ ] Rightsize ERP-SQL VM (E4s_v5 -> E8s_v5; 4 vCPU/32 GB -> 8 vCPU/64 GB)
- [ ] Apply Azure Hybrid Benefit to ERP-SQL (Windows Server licence)
- [ ] Decommission stray test VMs (`test02` in Connectivity, `test03` in ERP)

---

## WBS 2 — M365 Migration

### 2.1 Tenant Setup

- [x] [Client] M365 tenant provisioned (Entra ID, Exchange Online, Intune, EOP)
- [x] All 66 user accounts created in [Client] Entra (`Import-DstUsers.ps1`)
- [x] User accounts enabled (`Set-DstUsersAccountEnabled.ps1`)
- [x] M365 Business Premium licences assigned via Entra group-based licensing
- [x] MFA configured: SMS + Voice enabled, Registration Campaign (zero-snooze), CA policy in report-only (`Set-DstAllUsersSMSMFA_v03.ps1`)
- [x] EWS enabled on [Source Tenant] and [Client] tenants; mailbox size limits raised to 150 MB on both
- [x] EWS throttling relief requested on [Client] tenant (90-day window, auto-approved)

### 2.2 User Mailbox Migration

- [x] BitTitan Entra app registrations created for [Source Tenant] (source) and [Client] (destination)
- [x] BitTitan mailbox project created and endpoints configured (OAuth API-only, no service account)
- [x] User mailbox mapping CSV generated (`@[client-domain]` -> `@[destination-tenant].onmicrosoft.com`)
- [x] User mailbox pre-stage pass initiated (pilot mailbox validated in [Client] OWA)
- [x] `ErrorMessageSizeExceeded` EWS issue identified and resolved (size limits + throttling relief applied)
- [x] User mailbox pre-stage pass validated (all ~66 mailboxes at >= 95%, no blocking errors)
- [x] User mailbox full migration (Delta pass) executed at cutover
- [x] Post-cutover mailbox validation completed per user

### 2.3 Shared Mailboxes

- [x] Shared mailbox inventory collected from [Source Tenant] (23 mailboxes, `Get-SrcSharedMailboxExport.ps1`)
- [x] Shared mailboxes created in [Client] (23 mailboxes, `Import-DstSharedMailboxes.ps1`)
- [x] BitTitan shared mailbox mapping CSV generated (`bittitan-shared-mapping.csv`)
- [x] Shared mailbox permission pipeline authored (`New-DstSharedMailboxPermissionsCsv.ps1`, `Set-DstSharedMailboxPermissions.ps1`)
- [x] Shared mailbox pre-stage migration pass executed (BitTitan)
- [x] Shared mailbox pre-stage validated (all 23 mailboxes migrated without blocking errors)
- [x] Shared mailbox permissions applied in [Client] (`Set-DstSharedMailboxPermissions.ps1`, all 21 mailboxes)
- [x] Two manual Send-on-Behalf permissions applied (location1s-wages1 and location1s-wages2 -> user)

### 2.4 Distribution Groups

- [x] Distribution group export collected from [Source Tenant] (~90 groups with full membership)
- [x] Distribution groups recreated in [Client] with membership
- [x] Distribution group recreation verified (spot-check membership against [Source Tenant] export)

### 2.5 OneDrive Migration

- [x] OneDrive provisioning requested for all 66 users (`Request-DstOneDriveProvisioning.ps1`)
- [x] Source [Source Tenant] OneDrive sites unlocked (all 66 sites, `Set-SrcOneDriveUnlock.ps1`)
- [x] BitTitan OneDrive endpoints configured (delegated auth, both tenants)
- [x] Spurious Entra OneDrive app registrations deleted from both tenants
- [x] OneDrive pre-stage pass initiated
- [x] OneDrive site provisioning verified (all 66 sites confirmed active, `Get-DstOneDriveProvisioningStatus.ps1`)
- [x] OneDrive pre-stage pass validated (all 66 users at >= 95%, no blocking errors)
- [x] Per-user OneDrive data validated and signed off before device reset (hard gate)
- [x] OneDrive full migration (Delta pass) executed at cutover
- [x] Post-cutover OneDrive validation completed per user

### 2.6 SharePoint Migration (add-on workstream)

- [x] SharePoint migration scope confirmed (11 Team sites from `SharepointSitesToMigrate.csv`)
- [x] Destination Team sites created in [Client] (11 sites, `New-DstSharePointSites.ps1`)
- [x] Source library paths confirmed ("Shared Documents" URL path for all 11 sites)
- [x] Shared Document licences purchased (required per site; User Bundle licences do not cover document library migration; licences confirmed active 2026-03-28 -- I08 resolved)
- [x] Site Collection Admin rights granted on all 11 source and destination sites
- [x] Site-level permissions applied to all 13 [Client] destination sites (`Set-DstSharePointPermissions.ps1`, 2026-03-27)
- [x] SharePoint pre-stage migration pass executed
- [x] SharePoint pre-stage validated (file count spot-check per site)
- [x] SharePoint full migration (Delta pass) executed at cutover
- [x] Post-migration SharePoint validation (file counts and spot-check content per site)

### 2.7 Domain & DNS Cutover

- [x] `[client-domain]` domain released from [Source Tenant] tenant (critical-path dependency)
- [x] `[client-domain]` domain added and verified in [Client] tenant
- [x] User UPNs updated from `@[destination-tenant].onmicrosoft.com` to `@[client-domain]` (`Set-DstUserUPNs.ps1`, 2026-03-31)
- [x] MX DNS record updated to [Client] EOP
- [x] SPF record updated to include [Client] EOP
- [x] DKIM enabled in [Client]; DNS CNAME records published
- [x] DMARC policy updated (`p=quarantine` progression)
- [x] [Source Tenant] forward rule confirmed active (covers unmigrated users during rollout week)
- [x] Post-cutover inbound mail flow monitored and confirmed (48 hours)

---

## WBS 3 — Endpoint Management

### 3.1 Intune Baseline Configuration

- [x] MDM User Scope set to `All` in [Client] Entra (highest-risk prerequisite -- must precede any device join)
- [x] Entra device groups created (`GRP-[Client]-AutopilotDevices`, `GRP-[Client]-PilotDevices`)
- [x] Autopilot profile configured (`AP-[Client]-UserDriven` -- user-driven, Entra join, device naming `DST-%SERIAL%`)
- [x] M365 Apps deployment configured (`APP-[Client]-M365Apps` -- Word, Excel, Outlook, PowerPoint, OneNote; Monthly Enterprise Channel)
- [x] Enrollment Status Page configured (`ESP-[Client]-Default` -- blocks desktop until M365 Apps installed)
- [x] Windows Update rings configured (`UPD-[Client]-Standard`, `UPD-[Client]-Pilot`)
- [x] Windows Security baseline configured (`SEC-[Client]-Baseline`)
- [x] BitLocker disk encryption configured (`SEC-[Client]-BitLocker`)
- [x] Windows LAPS configured (`SEC-[Client]-LAPS`)
- [x] Account Protection / Credential Guard configured (`SEC-[Client]-AccountProtect`)
- [x] Kerberos TGT config profile deployed (`CFG-[Client]-KerberosTGT` -- required for Azure Files SMB auth)
- [x] VPN Intune profile authored and corrected (`CFG-[Client]-VPN-AzureGateway` -- VPNv2 CSP outer wrapper applied)
- [ ] Firewall policy configured and deployed (`SEC-[Client]-Firewall`)
- [x] Defender Antivirus policy configured (`DEF-[Client]-AV`)
- [x] Defender ASR rules configured (`DEF-[Client]-ASR`)
- [x] Defender EDR policy configured (`DEF-[Client]-EDR`)
- [x] Device Restrictions profile configured and deployed (`CFG-[Client]-DeviceRestrict`)
- [ ] Wi-Fi Certificate profile configured and deployed (`CFG-[Client]-WiFiCert`)
- [x] Windows Update configuration profile configured (`CFG-[Client]-WinUpdate`)
- [x] OneDrive SSO / Files-on-Demand profile deployed to [Client] Intune (`CFG-[Client]-OneDrive` via `Import-DstIntuneOneDriveProfile.ps1`)

### 3.2 Autopilot Hash Collection & Import

- [x] Hash collection script authored (`Get-SrcDeviceHash.ps1`) and deployed via Intune policy
- [x] Azure Blob Storage staging container deployed and SAS tokens issued
- [x] All in-scope device hashes collected and uploaded to Azure Blob
- [x] Pilot hash import executed and validated ([Source Tenant]-1128 / AUD83307JL -- status: complete)
- [x] Full production hash import executed for all devices (`Import-DstAutopilotHashesLocal.ps1`)

### 3.3 Device Migration Execution

- [x] Pilot devices reset and enrolled via Autopilot (5-10 users; end-to-end OOBE validated)
- [x] Per-user OneDrive validation gate passed for each pilot user (hard gate before reset)
- [x] Per-user written data-loss acknowledgement collected before each device reset
- [x] All remaining devices reset and enrolled via Autopilot (full rollout wave)
- [x] All devices confirmed enrolled in [Client] Intune and Entra ID
- [ ] [Source Tenant] Intune device objects retired and deleted

---

## Final Review

- [x] All deliverables in `project_charter.md` Section 4 are complete
- [x] All P1 / blocking RAID issues resolved or formally deferred
- [ ] No placeholder text remains in any output document
- [x] Project marked complete in session log
