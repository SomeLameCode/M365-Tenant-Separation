# Azure Infrastructure — As-Built Record
## [Client] (`[destination-tenant].onmicrosoft.com`)

**Document ID:** azr-asbuilt-infrastructure-v01
**Workstream:** Azure Infrastructure
**Doctype:** As-Built
**Version:** 1.0
**Status:** DRAFT
**Date:** 2026-03-26
**Prepared by:** [Provider]
**Discovery date:** 2026-03-20

---

> **Scope note:** Azure infrastructure was designed and deployed by the [Provider] Azure team ([Admin 1]). This as-built record consolidates the six component as-built documents produced from automated discovery scripts run on 2026-03-20. It documents what is deployed, identifies design deviations, and records open issues requiring resolution before or after go-live on 31 March 2026.

> **ERP server approach:** ERP-PROD and ERP-SQL were built fresh in Azure (not migrated via V2V). The VMs are provisioned and running. ERP application installation is the remaining workstream.

> **File share migration:** Azure file shares were pre-populated via Robocopy (resume-capable, NTFS permission-preserving). File share migration is complete.

---

## Open Blockers — Pre-Go-Live

> **Two P1 blockers must be resolved before go-live on 31 March 2026:**

| ID | Blocker | Impact |
|----|---------|--------|
| I01 | ERP-SQL (`ERP-SQL`) backup is **IRPending** — initial seed backup has never run | SQL database has no backup; unrecoverable on VM loss |
| I02 | `[storage-account-1]/data` (6 TiB) backup is **IRPending** — initial seed backup has never run | Primary ERP file share has no backup; 6 TiB initial replication will take time — start immediately |

---

## 1. Executive Summary

[Client]'s Azure environment follows a Microsoft Cloud Adoption Framework (CAF) enterprise-scale landing zone with a hub-spoke topology. Six subscriptions are deployed under the `[Client]` management group hierarchy.

| Subscription | Purpose | Key Resources |
|-------------|---------|--------------|
| Connectivity | Network hub, egress, VPN, Bastion | `vnet-hub-aue`, Azure Firewall, VPN Gateway, Bastion |
| Identity | AADDS management | `vnet-identity-aue`, `aadds-mgt` VM |
| Management | Central monitoring and operations | Log Analytics, DCRs, alert rules |
| ERP | Production ERP workload | ERP-PROD, ERP-SQL, storage accounts, Recovery Services vault |
| Security | Security tooling (reserved) | No resources currently deployed |
| DevOps | Development and automation | No active resources |

The ERP production environment consists of two VMs (application server + SQL server), two Azure Files storage accounts, Azure Firewall for egress control, Azure Bastion for secure remote access, and a Recovery Services vault for backup. Monitoring is centralised in the Management subscription via Log Analytics.

---

## 2. Networking

### 2.1 Virtual Network Topology

| VNet | Address Space | Subscription | Peered to Hub |
|------|--------------|-------------|--------------|
| `vnet-hub-aue` | [IP-RANGE] | Connectivity | — (hub) |
| `vnet-prod-aue` | [IP-RANGE] | ERP | Yes |
| `vnet-identity-aue` | [IP-RANGE] | Identity | Yes |
| `vnet-management-aue` | [IP-RANGE] | Management | Yes |

All peerings are bidirectional with UseRemoteGateways enabled on spokes, AllowGatewayTransit on hub.

### 2.2 Subnets

**Hub (`vnet-hub-aue`):**

| Subnet | CIDR | Purpose |
|--------|------|---------|
| `AzureFirewallSubnet` | [IP-RANGE] | Azure Firewall |
| `AzureFirewallManagementSubnet` | [IP-RANGE] | Firewall management |
| `GatewaySubnet` | [IP-RANGE] | VPN Gateway |
| `AzureBastionSubnet` | [IP-RANGE] | Azure Bastion |
| `Hub-Infra` | [IP-RANGE] | Hub infrastructure |

**Prod (`vnet-prod-aue`):**

| Subnet | CIDR | Purpose |
|--------|------|---------|
| `ERP-Prod-Subnet` | [IP-RANGE] | ERP application server |
| `ERP-Sql-Subnet` | [IP-RANGE] | SQL Server |
| `PrivateEndpoints` | [IP-RANGE] | Storage private endpoints |

**Management (`vnet-management-aue`):**

| Subnet | CIDR | Purpose |
|--------|------|---------|
| `Management-Subnet` | [IP-RANGE] | Management VM |
| `PrivateEndpoints` | [IP-RANGE] | Private endpoints |

### 2.3 Azure Firewall

| Item | Value |
|------|-------|
| Name | `azfw-hub-aue` |
| SKU | Standard |
| Private IP | `[IP-REDACTED]` |
| Subscription | Connectivity |
| Resource Group | `rg-connectivity-network` |

All spoke VNets route [IP-RANGE] → `[IP-REDACTED]` via User Defined Routes. All internet egress passes through the firewall. Firewall deny events are captured by the `alert-firewall-denies` alert rule (Log Analytics scheduled query).

### 2.4 VPN Gateway

| Item | Value |
|------|-------|
| Name | `vpngw-hub-aue` |
| SKU | VpnGw1 |
| Public IP | `[IP-REDACTED]` (`pip-vpngw-hub-aue`) |
| Protocol | OpenVPN (SSL/TLS) |
| Authentication | Entra ID (AAD) |
| P2S Address Pool | `[IP-RANGE]` |
| Type | Point-to-Site only — no Site-to-Site connections deployed |
| Active-Active | No |
| BGP | No |
| Subscription | Connectivity |
| Observed peak usage | ~100 concurrent connections during business hours |

#### Why VPN is needed

[Client] is a cloud-only organisation — no on-premises office servers or physical LAN.
The ERP application runs on Azure VMs (ERP-PROD at `[IP-REDACTED]`, ERP-SQL at `[IP-REDACTED]`)
with private IP addresses only. There is no public endpoint on the ERP application; it is
intentionally not exposed to the internet.

For employees to reach the ERP system from their laptops (whether at the office or remote),
they connect via the Azure VPN Gateway. The VPN replaces what would traditionally have been
"being on the office LAN." All ERP user traffic — application sessions, SQL client
connections, file access via `[storage-account-1]` — routes through the VPN tunnel.

#### Traffic flow — user to ERP

```
User laptop (Azure VPN Client)
    |
    | OpenVPN tunnel (TLS, port 443)
    | Entra ID authentication — same @[client-domain] credentials as M365
    |
    v
vpngw-hub-aue (pip: [IP-REDACTED])
    |
    | Assigned IP from [IP-RANGE] pool
    |
    v
vnet-hub-aue ([IP-RANGE])  [Connectivity subscription]
    |
    | VNet peering — AllowGatewayTransit=True on hub
    | spoke VNets have UseRemoteGateways=True
    | (VPN routes propagate automatically to all spokes)
    |
    +---> vnet-prod-aue ([IP-RANGE])  [ERP subscription]
    |         ERP-PROD       [IP-REDACTED]
    |         ERP-SQL        [IP-REDACTED]
    |         Azure Files    [storage-account-1] (via private endpoint)
    |
    +---> vnet-identity-aue ([IP-RANGE])  [Identity subscription]
              AADDS DCs      [IP-REDACTED] / [IP-REDACTED]
              (DNS resolution and Kerberos tickets for domain-joined resources)
```

Azure Firewall (`azfw-hub-aue`, `[IP-REDACTED]`) is deployed in the hub and may inspect
east-west traffic between spokes depending on the firewall policy rules. Confirm firewall
policy allows ERP application ports from the P2S pool (`[IP-RANGE]`).

#### Client setup

Users install the **Azure VPN Client** (free, from Microsoft Store or direct download).
The VPN profile is downloaded from the Azure Portal VPN gateway configuration page and
imported into the client. Authentication is handled via the standard Entra ID browser
sign-in — no separate VPN password is required.

No site-to-site connections are deployed. All connectivity into the Azure environment
is either via VPN (user devices) or Azure Bastion (admin VM access).

### 2.5 Azure Bastion

| Item | Value |
|------|-------|
| Name | `bas-hub-aue` |
| SKU | Standard |
| Public IP | `[IP-REDACTED]` |
| Subscription | Connectivity |

Standard SKU enables native client support (RDP/SSH from local client via Bastion tunnel, not browser only). All VM access should be via Bastion. No VM RDP/SSH ports should be exposed directly to the internet.

### 2.6 Network Security Groups

NSGs are applied at the subnet level on production subnets. Specific rules were not captured in discovery — confirm NSG rules via portal to verify that RDP (3389) and SSH (22) inbound are denied from internet on all subnets.

### 2.7 Private Endpoints and DNS

Private endpoints are deployed for both storage accounts in `PrivateEndpoints` subnets. The hub hosts private DNS zones for storage resolution:

- `privatelink.file.core.windows.net`
- `privatelink.blob.core.windows.net`
- `privatelink.vaultcore.azure.net` (pre-provisioned for future Key Vault)

> **Gap — `vnet-management-aue` DNS linkage:** `vnet-management-aue` was not linked to the hub private DNS zones at discovery time. The management VM may not resolve storage private endpoints correctly via private DNS. Confirm and add VNet link if missing.

> **Gap — `[storage-account-1]` network access:** Despite private endpoints being deployed, `[storage-account-1]` has `NetworkDefaultAction=Allow` — all public networks can reach the storage account. Private endpoint traffic routes correctly, but the public endpoint is not blocked. This should be changed to `Deny` to enforce private-only access.

---

## 3. Compute

### 3.1 VM Inventory

| VM | Role | Subnet | Private IP | Size | vCPU | RAM | OS | State | Backup |
|----|------|--------|-----------|------|------|-----|-----|-------|--------|
| `ERP-PROD` | ERP application server | ERP-Prod-Subnet | [IP-REDACTED] | D4s_v5 | 4 | 16 GB | Windows Server | Running | Protected |
| `ERP-SQL` | SQL Server (ERP database) | ERP-Sql-Subnet | [IP-REDACTED] | E4s_v5 | 4 | 32 GB | Windows Server | Running | **IRPending** |
| `mgt` | Management / jump host | Management-Subnet | [IP-REDACTED] | E4s_v5 | 4 | 32 GB | Windows Server | Running | — |
| `aadds-mgt` | AADDS management | Identity VNet | — | D2s_v5 | 2 | 8 GB | Windows Server | — | — |
| `test02` | Stray test VM | — | — | D2s_v3 | 2 | 8 GB | Windows | Running | — |
| `test03` | Stray test VM | — | — | D2s_v5 | 2 | 8 GB | Windows | Stopped | — |

### 3.2 Disk Configuration

| VM | Disk | Type | Size | Notes |
|----|------|------|------|-------|
| `ERP-PROD` | OS disk | Managed | 128 GB | — |
| `ERP-PROD` | `ERP-data` (LUN 1) | Managed | 6 TiB | ERP application data volume |
| `ERP-SQL` | OS disk | Managed | 128 GB | — |
| `ERP-SQL` | Data disk | Managed | — | SQL data/log volumes (details not captured) |
| `mgt` | OS disk | Managed | 128 GB | — |

### 3.3 VM Extensions

| Extension | VM(s) | Version | State |
|-----------|-------|---------|-------|
| `AzureMonitorWindowsAgent` | ERP-PROD, ERP-SQL, mgt | 1.0 | Succeeded |
| `SqlIaaSAgent` | ERP-SQL | 2.0 | Succeeded |

`SqlIaaSAgent` enables SQL-in-VM features via Azure portal (automated patching, SQL-level backup, Key Vault integration). The MSSQL backup policy `HourlyLogBackup` exists in the Recovery Services vault but no MSSQL workload items are registered against it — SQL transaction log backup is not configured.

### 3.4 Open Items — Compute

| Item | Detail | Priority |
|------|--------|---------|
| **ERP-SQL backup IRPending** | No backup ever completed — see I01 | P1 blocker |
| Orphaned NIC + public IP | NIC `erp-prod918` with public IP `ERP-PROD-ip` ([IP-REDACTED]) is orphaned — not attached to any VM; public IP is unnecessary exposure | Remove |
| Stray test VMs | `test02` (Running) and `test03` (Stopped) — confirm whether in use and delete | Clean up |
| ERP-SQL Azure Hybrid Benefit | Not applied — cost saving available if [Client] holds eligible Windows Server / SQL Server licences | Review |
| SQL log backup | `HourlyLogBackup` MSSQL policy exists but no items registered — confirm whether hourly SQL log backup is required | Discuss |
| VM sizing | See I06/I07 in Design Deviations | P2 |

---

## 4. Storage

### 4.1 Storage Accounts

| Account | Subscription | Resource Group | Kind | Replication | AADKERB |
|---------|-------------|---------------|------|------------|---------|
| `[storage-account-1]` | ERP | `rg-prod-erp` | StorageV2 | LRS | **Not configured** (I03) |
| `[storage-account-2]` | ERP | `rg-prod-erp` | StorageV2 | LRS | Configured (domain blank) |

### 4.2 File Shares

| Account | Share | Quota | Protection State | Last Backup |
|---------|-------|-------|-----------------|------------|
| `[storage-account-1]` | `data` | 6 TiB | **IRPending** (I02) | Never |
| `[storage-account-2]` | `data` | 1.5 TiB | Protected | 2026-03-19 |
| `[storage-account-2]` | `share` | 1.5 TiB | Protected | 2026-03-19 |

File share migration to Azure was completed prior to go-live via Robocopy. Robocopy was used for its resume capability and NTFS permission preservation.

### 4.3 Network Access

| Account | NetworkDefaultAction | Private Endpoint | Assessment |
|---------|---------------------|-----------------|-----------|
| `[storage-account-1]` | **Allow** (all networks) | Deployed | ⚠️ Public endpoint open — restrict to Deny |
| `[storage-account-2]` | Allow | Deployed | ⚠️ Public endpoint open — restrict to Deny |

Both accounts have private endpoints deployed in `PrivateEndpoints` subnets. Despite this, `NetworkDefaultAction=Allow` means the public endpoint remains accessible. Change to `Deny` and add `AzureServices` exception to enforce private-only access for production traffic.

### 4.4 RBAC — Storage

**`[storage-account-1]`:**

| Principal | Type | Role | Scope |
|-----------|------|------|-------|
| [User] | User | Storage File Data SMB Share Elevated Contributor | `/data` share |
| [User] | User | Storage File Data SMB Share Contributor | `/data` share |
| [User] | User | Storage File Data SMB Share Privileged Contributor | `/data` share |

No Entra group assignments on `[storage-account-1]`. Access is via direct user assignment only. AADKERB is not configured — the Intune profile `CFG-[Client]-KerberosTGT` cannot be applied until AADKERB is enabled on this account.

**`[storage-account-2]`:**

| Group | Role | Shares |
|-------|------|--------|
| `PROD-Files-Read` | Storage File Data SMB Share Reader | `data`, `share` |
| `PROD-Files-Modify` | Storage File Data SMB Share Contributor | `data`, `share` |
| `PROD-Files-Admins` | Storage File Data SMB Share Elevated Contributor | `data`, `share` |

`[storage-account-2]` uses the correct Entra group model. `[storage-account-1]` should be aligned to the same pattern once AADKERB is configured (I03).

### 4.5 Blob Storage

`[storage-account-1]` contains blob container `[container-name]`. Purpose not documented — confirm with [Provider] whether this is used for ERP application backup or is redundant.

---

## 5. Backup and Disaster Recovery

### 5.1 Recovery Services Vault

| Item | Value |
|------|-------|
| Name | `backupvault` |
| Subscription | ERP (`[subscription-id-erp]`) |
| Resource Group | `rg-prod-erp` |
| Location | Australia East |
| Soft Delete | **AlwaysON** |
| Immutability | **AlwaysON (locked — irreversible)** |

> **Immutability warning:** AlwaysON immutability cannot be reversed. Backup data cannot be deleted for the retention period, retention policies cannot be shortened retroactively, and accidental backup items cannot be force-deleted. This is intentional ransomware protection — [Provider] should confirm awareness that this setting is permanent.

> **Design deviation:** CAF pattern places the Recovery Services vault in the Management subscription. The vault is deployed in the ERP subscription (`rg-prod-erp`). Backup admin access is scoped to the ERP subscription rather than centralised Management.

### 5.2 Backup Policies

| Policy | Workload | Frequency | Time | Daily | Weekly | Monthly | Yearly |
|--------|---------|-----------|------|-------|--------|---------|--------|
| `DefaultPolicy` | AzureVM | Daily | 17:30 AEST | 30 days | — | — | — |
| `bk-Policy-Onceaday` | AzureVM | Daily | — | 30 days | 12 weeks | 60 months | 10 years |
| `EnhancedPolicy` | AzureVM | Hourly | — | 30 days | — | — | — |
| `DailyPolicy-mmwto1nr` | AzureFiles | Daily | 19:30 AEST | 30 days | — | — | — |
| `HourlyLogBackup` | MSSQL | — | — | — | — | — | — |

`bk-Policy-Onceaday` is applied to ERP-PROD and ERP-SQL. `DailyPolicy-mmwto1nr` is applied to the file shares. `HourlyLogBackup` (MSSQL) exists but no items are registered against it.

### 5.3 Protected Items — Summary

| Item | Policy | State | Last Backup | Notes |
|------|--------|-------|------------|-------|
| VM: `ERP-PROD` | `bk-Policy-Onceaday` | **Protected** | 2026-03-19 14:16 UTC | Healthy |
| VM: `ERP-SQL` | `bk-Policy-Onceaday` | **IRPending** | Never | **I01 — P1 blocker** |
| Files: `[storage-account-1]/data` | `DailyPolicy-mmwto1nr` | **IRPending** | Never | **I02 — P1 blocker** |
| Files: `[storage-account-2]/data` | `DailyPolicy-mmwto1nr` | **Protected** | 2026-03-19 19:42 UTC | Healthy |
| Files: `[storage-account-2]/share` | `DailyPolicy-mmwto1nr` | **Protected** | 2026-03-19 19:42 UTC | Healthy |

### 5.4 Disaster Recovery

| Component | Status | Notes |
|-----------|--------|-------|
| Azure Site Recovery (VM replication) | Not configured | No ASR replication found in any subscription |
| Geo-redundant backup | No | Vault uses LRS — local region only |
| Secondary region (Australia Southeast) | No resources | Not deployed |
| RTO / RPO targets | Not defined | No DR objectives in design proposal |

The environment has no DR capability beyond local backup recovery. A full Australia East outage would result in complete loss of service until VMs are restored from backup. This is a risk for a production ERP system — discuss DR requirements with [Client] post go-live.

---

## 6. Monitoring

### 6.1 Log Analytics Workspace

| Item | Value |
|------|-------|
| Name | `law-platform-aue` |
| Subscription | Management |
| Resource Group | `rg-management-monitoring` |
| Workspace ID | `[workspace-id]` |
| Retention | 30 days |

Single centralised workspace consistent with CAF pattern. All VM events, performance counters, and firewall logs flow into this workspace.

> **Gap:** 30-day retention is below the 90-day minimum recommended for security investigations and common compliance frameworks.

### 6.2 Azure Monitor Agent (AMA)

| VM | AMA Installed | State |
|----|-------------|-------|
| `ERP-PROD` | Yes | Succeeded |
| `ERP-SQL` | Yes | Succeeded |
| `mgt` | Yes | Succeeded |
| `test02` | No | — |
| `test03` | No | — |
| `aadds-mgt` | No | — |

### 6.3 Data Collection Rules

| DCR | Subscription | Data Streams |
|-----|-------------|-------------|
| `dcr-erp-windows-vms-aue` | ERP | Windows Event logs, Performance counters |
| `dcr-mgt-windows11-aue` | Management | Windows Event logs, Performance counters |

Both DCRs target `law-platform-aue`.

### 6.4 Alert Rules

| Alert | Type | Severity | Eval | Action Group |
|-------|------|---------|------|-------------|
| `alert-vm-cpu-high-mgt` | Metric | Sev 2 | 5 min / 10 min | Verify in portal |
| `alert-vm-cpu-high-erp` | Metric | Sev 2 | 5 min / 10 min | Verify in portal |
| `alert-vm-disk-low` | Scheduled Query | Sev 2 | 5 min / 10 min | `ag-platform-alerts-aue` |
| `alert-failed-logons` | Scheduled Query | Sev 2 | 5 min / 5 min | `ag-platform-alerts-aue` |
| `alert-firewall-denies` | Scheduled Query | Sev 2 | 5 min / 5 min | `ag-platform-alerts-aue` |

> **Gap:** No backup failure alert rule. If nightly backup fails, no notification is sent. Add an Azure Backup alert rule or enable Backup notification emails.

### 6.5 Action Group

| Name | Short Name | Email Receiver |
|------|-----------|---------------|
| `ag-platform-alerts-aue` | `opsalerts` | `GA_admin1@[destination-tenant].onmicrosoft.com` |

Single recipient. No SMS or webhook. Consider adding a shared mailbox or second admin contact for coverage when [Admin 1] is unavailable.

### 6.6 Automation

No Azure Automation Account is deployed. VM patching is not automated. Confirm patching strategy for ERP-PROD and ERP-SQL (WSUS, manual schedule, or Intune).

---

## 7. Security and RBAC

### 7.1 Defender for Cloud

All Defender plans are **Free tier**. No paid plans are enabled.

| Plan | Tier | Design Target | Gap |
|------|------|--------------|-----|
| Defender for Servers | Free | Plan 2 | ⚠️ No EDR, FIM, vulnerability assessment, or JIT |
| Defender for Storage | Free | — | No malware scanning or data sensitivity discovery |
| Defender for SQL on VMs | Free | — | ERP-SQL has no threat detection |
| Foundational CSPM | Standard (free) | — | Included at no cost |

> **Defender for Servers Plan 2 not enabled.** Plan 2 provides: endpoint detection and response (Defender for Endpoint), file integrity monitoring, just-in-time VM access, vulnerability assessment, and 500 MB/day free Log Analytics ingestion per server. A 30-day free trial is available — [Provider] should confirm whether paid Defender plans are in scope.

### 7.2 Key Vault

**No Key Vault is deployed** in any subscription. A `privatelink.vaultcore.azure.net` private DNS zone is pre-provisioned in the hub — a Key Vault in the Management or Security subscription would immediately benefit from existing DNS infrastructure. Currently, application secrets must be stored outside Azure Key Vault.

### 7.3 Just-in-Time VM Access

No JIT VM access policies are configured. Azure Bastion (Standard SKU) provides compensating control for secure remote access. JIT + Bastion together would provide the strongest posture.

### 7.4 Security Contacts

No security contact is configured on any subscription. Microsoft cannot send security alerts or breach notifications without a designated contact. Configure in Defender for Cloud settings for each subscription or at management group level.

### 7.5 RBAC Assignments

Total role assignments: 83 across 8 subscriptions. 48 Owner assignments. No custom roles.

**User principals:**

| User | Account | Roles |
|------|---------|-------|
| [Admin 1] | `GA_admin1@...` | Owner + User Access Administrator — all 8 subscriptions and all management groups |
| [Admin 2] | `GA_admin2@...` | Owner (Connectivity); User Access Administrator (all 8 subscriptions); SMB roles on `[storage-account-2]` |
| [User] | `admin@...` | Owner (DevOps subscription); SMB elevated/contributor/privileged roles on `[storage-account-1]/data` |
| [Client] (guest) | `[guest-gmail-account]#EXT#@...` | Owner — all management groups + `Azure subscription 1` (I05) |

**Group principals:**

| Group | Role | Scope |
|-------|------|-------|
| `Azure-Readers` | Reader | ERP subscription; `rg-connectivity-network`; Bastion resource |
| `PROD-Files-Read` | Storage File Data SMB Share Reader | `[storage-account-2]/data` and `/share` |
| `PROD-Files-Modify` | Storage File Data SMB Share Contributor | `[storage-account-2]/data` and `/share` |
| `PROD-Files-Admins` | Storage File Data SMB Share Elevated Contributor | `[storage-account-2]/data` and `/share` |

**Unresolvable principal (I04):**

| Object ID | Type | Role | Subscriptions |
|----------|------|------|--------------|
| `[GUID]` | ForeignGroup | **Owner** | Connectivity, DevOps, ERP, Identity, Management, Security (6 of 8) |

`ForeignGroup` indicates a group from another Entra tenant (likely [Provider]) or a deleted group. Owner on 6 subscriptions from an unresolvable external principal is a standing privilege escalation risk. Raise with [Provider] to identify and remove.

### 7.6 Management Group Hierarchy

```
Tenant Root Group ([tenant-id])
  [Client]
    Platform
      Connectivity   (Connectivity subscription)
      Identity       (Identity subscription)
      Management     (Management subscription)
      Security       (Security subscription)
    LandingZone
      Production     (ERP, avd-prod-01 subscriptions)
      Development    (DevOps subscription)
```

`Azure subscription 1` sits directly under Tenant Root, outside the [Client] hierarchy.

---

## 8. Identity Services — Azure AD Domain Services

### 8.1 Overview

Azure AD Domain Services (AADDS) provides a managed Windows Server Active Directory domain
in Azure. Microsoft operates the domain controllers; no VMs are provisioned or maintained
for this role. Identities are synchronised one-way from Entra ID into the AADDS domain.

| Property | Value |
|----------|-------|
| Managed domain name | `aadds.[destination-tenant].onmicrosoft.com` |
| Domain controller IPs | `[IP-REDACTED]`, `[IP-REDACTED]` (in `vnet-identity-aue`) |
| Subscription | Identity |
| Resource group | `rg-identity-network` |
| SKU | Standard |
| Identity sync | One-way from Entra ID (cloud-only accounts) |

The domain name uses the `aadds.` prefix on the `.onmicrosoft.com` tenant domain. The custom
domain `[client-domain]` was not used for the AADDS domain because it was not yet
released from the [Source Tenant] tenant at the time AADDS was provisioned (March 2026).

### 8.2 Purpose in this Environment

AADDS exists because the custom in-house ERP application (running on ERP-PROD and ERP-SQL)
requires traditional Windows domain services — Kerberos authentication, LDAP queries,
domain trust for machine accounts, and/or Group Policy. [Client] is cloud-only
(no on-premises Active Directory), so AADDS provides the domain layer that the ERP
application expects without deploying and managing Windows Server domain controllers.

Key functions provided:

| Function | Detail |
|----------|--------|
| Domain join | ERP-PROD and ERP-SQL are joined to the AADDS domain |
| Kerberos / NTLM | ERP application authenticates users against the AADDS domain |
| LDAP | Application queries (user lookup, group membership) resolved via AADDS |
| DNS | All VNets use [IP-REDACTED] / [IP-REDACTED] as DNS servers — AADDS provides name resolution for the domain and forwards Azure DNS queries |
| Identity source | Entra ID users sync into AADDS — ERP users log in with their `@[client-domain]` credentials |

### 8.3 Management VM

The `aadds-mgt` VM (Standard_D2s_v5, `vnet-identity-aue`, [IP-REDACTED]) is a Windows Server
jump box used to administer the AADDS domain. Microsoft does not expose console access to
the actual AADDS domain controller VMs, so all domain administration tasks (creating OUs,
applying GPOs, managing domain computer accounts) are performed from this VM via
standard AD tools (ADUC, GPMC, ADSI Edit).

### 8.4 Relationship to Azure Files

AADDS is **not** used for Azure Files identity-based authentication in this environment:

| Storage account | Auth method | Detail |
|-----------------|-------------|--------|
| `[storage-account-2]` | AADKERB (Entra Kerberos) | Newer approach — no AADDS required; authenticates directly via Entra ID |
| `[storage-account-1]` | None configured | Accessed by ERP application via storage account key over private endpoint; user-mounted SMB not in scope for this account |

### 8.5 Open Items

| # | Item | Status |
|---|------|--------|
| AADDS-01 | Confirm ERP-PROD and ERP-SQL are domain-joined to `aadds.[destination-tenant].onmicrosoft.com` | Open — verify via `dsregcmd /status` or ADUC on aadds-mgt |
| AADDS-02 | Confirm no GPOs are blocking VPN client or Intune MDM enrolment | Open — review via GPMC on aadds-mgt |

---

## 9. Design Deviations

The following table compares the design specification (`az-design-erp-migration-v01.md`) against what was deployed.

| # | Component | Designed | Deployed | Impact | Resolution |
|---|-----------|---------|---------|--------|-----------|
| D01 | ERP-PROD VM size | D8s_v5 (8 vCPU / 32 GB) | D4s_v5 (4 vCPU / 16 GB) | 50% CPU and memory reduction — ERP application performance risk under load | Review with [Provider]; resize before go-live if ERP performance requires it (I06) |
| D02 | ERP-SQL VM size | E8s_v5 (8 vCPU / 64 GB) | E4s_v5 (4 vCPU / 32 GB) | 50% CPU and memory reduction — SQL query performance and concurrency risk | Review with [Provider]; resize before go-live if SQL performance requires it (I07) |
| D03 | ERP server migration approach | V2V migration from [Source Tenant] on-premises | Fresh build in Azure | Approach change accepted — VMs provisioned and running; ERP application install remaining | No issue — note for record |
| D04 | File share migration tool | AzCopy or Azure File Sync | Robocopy | Robocopy used for resume capability and NTFS permission preservation; migration complete | No issue — note for record |
| D05 | Recovery Services vault location | Management subscription (CAF pattern) | ERP subscription (`rg-prod-erp`) | Backup admin access scoped to ERP rather than centralised Management | Accept as deployed or discuss remediation post go-live |
| D06 | AADKERB on `[storage-account-1]` | Configured (Entra Kerberos for SMB) | Not configured | Intune `CFG-[Client]-KerberosTGT` profile cannot be applied; users cannot authenticate to ERP file share via Entra identity | Must configure before Intune KerberosTGT profile is deployed (I03) |
| D07 | Storage network access | Private endpoint only (Deny all public) | Allow all networks (public endpoint open) | Storage accessible from internet; private endpoint not enforced | Change `NetworkDefaultAction` to Deny on both accounts |
| D08 | Defender for Servers | Plan 2 (EDR, FIM, JIT, vulnerability assessment) | Free tier | No endpoint detection, file integrity monitoring, or vulnerability assessment on ERP-PROD and ERP-SQL | Enable Plan 2 or 30-day trial; confirm scope with [Provider] |
| D09 | Key Vault | Deployed in Management or Security subscription | Not deployed | Secrets stored outside Azure Key Vault; no centralised audit trail or rotation policy | Deploy Key Vault post go-live; DNS infrastructure pre-provisioned in hub |
| D10 | JIT VM Access | Configured (Defender for Servers) | Not configured | VM ports not protected by time-limited, source-restricted JIT policy | Azure Bastion compensates; enable JIT when Defender for Servers Plan 2 is activated |

---

## 10. Open Issues Register

Issues are drawn from the project RAID log. P1 blockers must be resolved before go-live on 31 March 2026.

| ID | Priority | Category | Description | Owner | Status |
|----|---------|---------|-------------|-------|--------|
| I01 | **P1 — Blocker** | Backup | ERP-SQL backup is IRPending — initial seed backup has never run. SQL database has no backup. | [Provider] | Open |
| I02 | **P1 — Blocker** | Backup | `[storage-account-1]/data` (6 TiB) backup is IRPending — initial seed backup has never run. 6 TiB initial replication will take significant time — start immediately. | [Provider] | Open |
| I03 | P2 | Storage / Identity | AADKERB not configured on `[storage-account-1]`. Entra Kerberos required for Intune `CFG-[Client]-KerberosTGT` profile and group-based RBAC model. | [Provider] | Open |
| I04 | P2 | Security / RBAC | Unresolvable ForeignGroup (`23b92538-...`) has Owner role on 6 subscriptions. Likely [Provider] deployment artifact — confirm identity and remove. | [Provider] | Open |
| I05 | P2 | Security / RBAC | Guest Gmail account (`[guest-gmail-account]#EXT#@...`) has Owner on all management groups. Review and remove or downgrade post go-live. | [Provider] | Open |
| I06 | P3 | Compute | ERP-PROD is D4s_v5 (4 vCPU / 16 GB) vs designed D8s_v5 (8 vCPU / 32 GB). Resize risk: requires VM stop. | [Provider] | Open |
| I07 | P3 | Compute | ERP-SQL is E4s_v5 (4 vCPU / 32 GB) vs designed E8s_v5 (8 vCPU / 64 GB). Resize risk: requires VM stop + SQL downtime. | [Provider] | Open |

---

## Document Control

| Version | Date | Author | Change |
|---------|------|--------|--------|
| 1.0 | 2026-03-26 | [Provider] / Florin Neagu | Initial delivery version — consolidated from six component as-built documents |
