# Validation Record — Azure Infrastructure Migration

| Field | Value |
|-------|-------|
| **Workstream** | Azure Infrastructure (azr) |
| **Scope** | Azure landing zone, ERP servers, Azure Files — [Client] |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Discovery date** | 2026-03-20 |
| **As-built record** | `azr-asbuilt-infrastructure-v01.md` |
| **Acceptance criteria** | `azr-acceptance-migration-v01.md` |
| **Last updated** | 2026-03-26 |

This document records the validation state of each Azure infrastructure component as at the discovery date (2026-03-20). Unlike M365 and EPM validation records (which follow pre-defined test cases against services being configured), Azure infrastructure was deployed by the [Provider] Azure team prior to this engagement's delivery phase. Validation here is component-based: each deployed resource is assessed as Pass (deployed and confirmed operational), Pending (deployed but not yet validated or requiring further action), or Blocker (a go-live blocker per the RAID log).

Evidence is sourced from automated discovery scripts (`src/azure/Get-Dst*.ps1`) run on 2026-03-20 and the six component as-built documents.

---

## Validation Results

### V1 — Networking

| VC ID | Component | Result | Evidence | Issue |
|-------|-----------|--------|----------|-------|
| VC-NET-01 | Hub VNet `vnet-hub-aue` ([IP-RANGE]) deployed | Pass | Confirmed in networking discovery; subnets AzureFirewallSubnet, GatewaySubnet, AzureBastionSubnet, Hub-Infra present | — |
| VC-NET-02 | Spoke VNet `vnet-prod-aue` ([IP-RANGE]) deployed and peered to hub | Pass | ERP-Prod-Subnet, ERP-Sql-Subnet, PrivateEndpoints subnets confirmed; peering to hub active with UseRemoteGateways | — |
| VC-NET-03 | Spoke VNet `vnet-identity-aue` ([IP-RANGE]) deployed and peered | Pass | Identity VNet confirmed; peering active | — |
| VC-NET-04 | Spoke VNet `vnet-management-aue` ([IP-RANGE]) deployed and peered | Pass | Management-Subnet and PrivateEndpoints subnets confirmed; peering active | — |
| VC-NET-05 | Azure Firewall `azfw-hub-aue` deployed — private IP `[IP-REDACTED]` | Pass | Firewall confirmed in AzureFirewallSubnet; private IP `[IP-REDACTED]`; Standard SKU | — |
| VC-NET-06 | UDRs — all spokes route [IP-RANGE] to `azfw-hub-aue` | Pass | Route tables attached to all spoke subnets; next hop `[IP-REDACTED]` confirmed | — |
| VC-NET-07 | VPN Gateway `vpngw-hub-aue` deployed — P2S OpenVPN + Entra ID | Pass | VpnGw1 SKU; public IP `[IP-REDACTED]`; P2S pool `[IP-RANGE]`; OpenVPN + Entra ID auth confirmed | — |
| VC-NET-08 | Azure Bastion `bas-hub-aue` deployed — Standard SKU | Pass | Bastion in AzureBastionSubnet; public IP `[IP-REDACTED]`; Standard SKU (native client support) | — |
| VC-NET-09 | Private endpoints for storage accounts deployed | Pass | Private endpoints in `PrivateEndpoints` subnets of `vnet-prod-aue` and `vnet-management-aue`; private DNS zones `privatelink.file.core.windows.net` and `privatelink.blob.core.windows.net` present in hub | — |
| VC-NET-10 | `vnet-management-aue` linked to hub private DNS zones | Pending | Not confirmed at discovery time — DNS resolution for storage private endpoints from management VNet may fail | — |
| VC-NET-11 | `[storage-account-1]` `NetworkDefaultAction` changed to Deny | Pending | Currently `Allow` — public endpoint open despite private endpoint presence | — |
| VC-NET-12 | `[storage-account-2]` `NetworkDefaultAction` changed to Deny | Pending | Currently `Allow` — public endpoint open despite private endpoint presence | — |
| VC-NET-13 | Orphaned NIC `erp-prod918` and public IP `ERP-PROD-ip` ([IP-REDACTED]) removed | Pending | Orphaned NIC with public IP found in discovery — unnecessary internet exposure | — |

---

### V2 — Compute

| VC ID | Component | Result | Evidence | Issue |
|-------|-----------|--------|----------|-------|
| VC-CMP-01 | ERP-PROD (D4s_v5) deployed and running in ERP-Prod-Subnet | Pass | VM confirmed: 4 vCPU, 16 GB, IP `[IP-REDACTED]`, State = Running | I06 — undersized |
| VC-CMP-02 | ERP-SQL (E4s_v5) deployed and running in ERP-Sql-Subnet | Pass | VM confirmed: 4 vCPU, 32 GB, IP `[IP-REDACTED]`, State = Running | I07 — undersized |
| VC-CMP-03 | mgt VM deployed and running in Management-Subnet | Pass | VM confirmed: E4s_v5, IP `[IP-REDACTED]`, State = Running | — |
| VC-CMP-04 | ERP-PROD 6 TiB data disk (`ERP-data`, LUN 1) attached | Pass | Data disk confirmed attached to ERP-PROD in compute discovery | — |
| VC-CMP-05 | Azure Monitor Agent installed on ERP-PROD, ERP-SQL, mgt | Pass | `AzureMonitorWindowsAgent` v1.0, State = Succeeded on all three production VMs | — |
| VC-CMP-06 | `SqlIaaSAgent` installed on ERP-SQL | Pass | Extension confirmed: Publisher `Microsoft.SqlServer.Management`, v2.0, State = Succeeded | — |
| VC-CMP-07 | ERP-PROD VM sized to design spec (D8s_v5 / 8 vCPU / 32 GB) | Pending | Deployed D4s_v5 (4 vCPU, 16 GB) — 50% undersized vs design. Resize decision required before ERP go-live | I06 |
| VC-CMP-08 | ERP-SQL VM sized to design spec (E8s_v5 / 8 vCPU / 64 GB) | Pending | Deployed E4s_v5 (4 vCPU, 32 GB) — 50% undersized vs design. Resize decision required before ERP go-live | I07 |
| VC-CMP-09 | ERP application installed and services running on ERP-PROD | Pending | ERP application not yet installed — fresh-build VMs are provisioned; application install is the remaining ERP workstream | — |
| VC-CMP-10 | SQL Server service running and reachable from ERP-PROD | Pending | Cannot confirm until ERP application installed (VC-CMP-09) | — |
| VC-CMP-11 | ERP client loads to login screen on a test endpoint | Pending | Cannot validate until ERP application installed and VPN connectivity confirmed end-to-end | — |
| VC-CMP-12 | Stray test VMs (`test02` Running, `test03` Stopped) decommissioned | Pending | Both VMs confirmed present at discovery; confirm with [Provider] whether in use; delete if not required | — |

---

### V3 — Storage

| VC ID | Component | Result | Evidence | Issue |
|-------|-----------|--------|----------|-------|
| VC-STG-01 | `[storage-account-1]` storage account deployed | Pass | StorageV2/LRS, ERP subscription, `rg-prod-erp`, Australia East | — |
| VC-STG-02 | `[storage-account-1]/data` file share created at 6 TiB quota | Pass | Share `data` confirmed: quota 6 TiB, type Azure Files | — |
| VC-STG-03 | `[storage-account-2]` storage account deployed | Pass | StorageV2/LRS, ERP subscription, `rg-prod-erp`, Australia East | — |
| VC-STG-04 | `[storage-account-2]/data` and `/share` file shares created (1.5 TiB each) | Pass | Both shares confirmed: quota 1.5 TiB each, Protected backup state | — |
| VC-STG-05 | File migration complete — all in-scope folders on `[storage-account-1]/data` | Pass | Migration completed via Robocopy prior to go-live; NTFS permissions preserved | — |
| VC-STG-06 | Spot-check of `[storage-account-1]/data` top-level folder structure vs source | Pending | Manual spot-check not yet performed; mount via Bastion and compare | — |
| VC-STG-07 | AADKERB configured on `[storage-account-1]` | Pending | AADKERB = None at discovery. Required for Intune `CFG-[Client]-KerberosTGT` profile and Entra group-based RBAC model on ERP file share | I03 |
| VC-STG-08 | Entra group RBAC model applied to `[storage-account-1]` (consistent with `[storage-account-2]`) | Pending | Currently only [User] direct-user assignments. AADKERB must be configured first (I03), then add PROD-Files-Read/Modify/Admins groups | I03 |
| VC-STG-09 | Test user can mount `[storage-account-1]/data` and perform file operations | Pending | Blocked on I03 (AADKERB) and Kerberos TGT propagation to enrolled device | I03 |
| VC-STG-10 | `[storage-account-2]` AADKERB domain field populated (currently blank/space) | Pending | AADKERB is configured on `[storage-account-2]` but domain field is blank — confirm whether this affects TGT acquisition | — |

---

### V4 — Backup and Disaster Recovery

| VC ID | Component | Result | Evidence | Issue |
|-------|-----------|--------|----------|-------|
| VC-BCK-01 | Recovery Services vault `backupvault` deployed | Pass | Vault confirmed: ERP subscription, `rg-prod-erp`, AlwaysON immutability (locked), soft delete AlwaysON | — |
| VC-BCK-02 | Backup policy `bk-Policy-Onceaday` assigned to ERP-PROD and ERP-SQL | Pass | Policy confirmed assigned: 30-day daily, 12-week weekly, 60-month monthly, 10-year yearly | — |
| VC-BCK-03 | ERP-PROD backup Protected — seed backup completed | Pass | Protection state = Protected; last backup 2026-03-19 14:16 UTC; status = Completed | — |
| VC-BCK-04 | ERP-SQL backup seed backup completed | **Blocker** | Protection state = IRPending; LastBackupTime = 1/01/2001 (never run). SQL database has no backup — unrecoverable on VM loss | I01 |
| VC-BCK-05 | Backup policy `DailyPolicy-mmwto1nr` assigned to file shares | Pass | Policy confirmed assigned to both `[storage-account-1]/data` and `[storage-account-2]` shares | — |
| VC-BCK-06 | `[storage-account-2]/data` and `/share` backup Protected | Pass | Both shares: Protection state = Protected; last backup 2026-03-19 19:42 UTC; status = Completed | — |
| VC-BCK-07 | `[storage-account-1]/data` (6 TiB) backup seed completed | **Blocker** | Protection state = IRPending; no backup ever run. 6 TiB initial replication required — start immediately; seeding will take significant time before go-live | I02 |
| VC-BCK-08 | Backup failure alert rule configured | Pending | No `alert-backup-failure` rule found in monitoring discovery. No notification path if nightly backup fails | — |
| VC-BCK-09 | SQL-in-VM (MSSQL) backup configured if required | Pending | `HourlyLogBackup` MSSQL policy exists but no items registered. Confirm with [Provider] whether SQL log backup is required | — |

---

### V5 — Monitoring

| VC ID | Component | Result | Evidence | Issue |
|-------|-----------|--------|----------|-------|
| VC-MON-01 | Log Analytics workspace `law-platform-aue` deployed | Pass | Workspace confirmed: Management subscription, `rg-management-monitoring`, Workspace ID `b4d92c2b-...`, 30-day retention | — |
| VC-MON-02 | DCR `dcr-erp-windows-vms-aue` deployed and targeting ERP VMs | Pass | DCR confirmed: ERP subscription, collects Windows Event logs and Performance counters, targets `law-platform-aue` | — |
| VC-MON-03 | DCR `dcr-mgt-windows11-aue` deployed and targeting management VM | Pass | DCR confirmed: Management subscription, collects Windows Event logs and Performance counters, targets `law-platform-aue` | — |
| VC-MON-04 | Alert rules deployed — CPU, disk, logon, firewall | Pass | Five alert rules confirmed: `alert-vm-cpu-high-mgt`, `alert-vm-cpu-high-erp`, `alert-vm-disk-low`, `alert-failed-logons`, `alert-firewall-denies`; all enabled | — |
| VC-MON-05 | Action group `ag-platform-alerts-aue` configured with notification recipient | Pass | Action group confirmed: routes to `admin1@[destination-tenant].onmicrosoft.com` | — |
| VC-MON-06 | `alert-vm-cpu-high-*` metric alerts linked to action group | Pending | Action group linkage not captured in CSV for metric alerts — verify in portal that notifications fire on CPU threshold breach | — |
| VC-MON-07 | Backup failure alert rule configured | Pending | No alert rule for Azure Backup job failures found. Add alert or enable Backup notification emails | — |
| VC-MON-08 | Second notification recipient added to action group | Pending | Single recipient (`admin1`) only. No resilience if [Admin 1] is unavailable | — |
| VC-MON-09 | VM patching strategy confirmed | Pending | No Automation Account deployed. Patching strategy not documented — confirm whether WSUS, manual schedule, or another mechanism is in use | — |
| VC-MON-10 | Log Analytics retention extended to 90 days | Pending | Currently 30 days — below recommended minimum for security investigations | — |

---

### V6 — Security and RBAC

| VC ID     | Component                                                                     | Result  | Evidence                                                                                                                                                                          | Issue |
| --------- | ----------------------------------------------------------------------------- | ------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----- |
| VC-SEC-01 | Management group hierarchy confirmed ([client] → Platform / LandingZone)      | Pass    | Hierarchy confirmed from RBAC scope paths: Connectivity, Identity, Management, Security under Platform; ERP and DevOps under LandingZone/Production and Development               | —     |
| VC-SEC-02 | Foundational CSPM active (free tier)                                          | Pass    | FoundationalCspm = Standard (free, always included); Discovery = Standard                                                                                                         | —     |
| VC-SEC-03 | [Admin 1] (`admin1`) — Owner + UAA on all 8 subscriptions            | Pass    | Confirmed from RBAC discovery (83 role assignments)                                                                                                                               | —     |
| VC-SEC-04 | [Admin 2] (`admin2`) — Owner (Connectivity) + UAA (all subscriptions)      | Pass    | Confirmed from RBAC discovery                                                                                                                                                     | —     |
| VC-SEC-05 | `Azure-Readers` group assigned Reader on ERP subscription and Bastion         | Pass    | Group Reader assignment confirmed on ERP subscription, `rg-connectivity-network`, and Bastion resource                                                                            | —     |
| VC-SEC-06 | PROD-Files-Read/Modify/Admins groups assigned SMB roles on `[storage-account-2]` | Pass    | All three groups confirmed with correct SMB Storage File Data roles on both `[storage-account-2]` shares                                                                             | —     |
| VC-SEC-07 | ForeignGroup (`23b92538-...`) Owner removed from 6 subscriptions              | Pending | Unresolvable external principal (ForeignGroup) holds Owner on Connectivity, DevOps, ERP, Identity, Management, Security subscriptions. Raise with [Provider] to identify and remove | I04   |
| VC-SEC-08 | Gmail guest account Owner removed from all management groups                  | Pending | `[tenant-setup-account]#EXT#@...` has Owner on all management groups and `Azure subscription 1`. Review with [Provider] and remove or downgrade post-deployment                 | I05   |
| VC-SEC-09 | Defender for Servers Plan 2 enabled on ERP subscription                       | Pending | All Defender plans are Free tier. Design called for Plan 2 (EDR, FIM, JIT, vulnerability assessment). Enable or confirm out-of-scope with [Provider]                                | —     |
| VC-SEC-10 | Security contacts configured in Defender for Cloud                            | Pending | No security contact set on any subscription. Microsoft cannot send breach or security notifications without a contact                                                             | —     |
| VC-SEC-11 | Key Vault deployed in Management or Security subscription                     | Pending | No Key Vault deployed. Private DNS zone pre-provisioned in hub. Deploy post go-live                                                                                               | —     |
| VC-SEC-12 | JIT VM Access policies configured                                             | Pending | No JIT policies configured. Azure Bastion (Standard SKU) compensates. Enable JIT when Defender for Servers Plan 2 is activated                                                    | —     |

---

## Validation Summary

| Area | Total | Pass | Pending | Blocker |
|------|-------|------|---------|---------|
| V1 — Networking | 13 | 9 | 4 | 0 |
| V2 — Compute | 12 | 6 | 6 | 0 |
| V3 — Storage | 10 | 5 | 5 | 0 |
| V4 — Backup and DR | 9 | 4 | 3 | 2 |
| V5 — Monitoring | 10 | 5 | 5 | 0 |
| V6 — Security and RBAC | 12 | 6 | 6 | 0 |
| **Total** | **66** | **35** | **29** | **2** |

---

## Go-Live Blockers

| Blocker | Component | RAID ID | Action Required |
|---------|-----------|---------|----------------|
| ERP-SQL backup IRPending | VC-BCK-04 | I01 | Trigger initial seed backup of `ERP-SQL` in Recovery Services vault. Confirm `Protection state = Protected` and a successful backup job before go-live on 31 March 2026 |
| `[storage-account-1]/data` backup IRPending | VC-BCK-07 | I02 | Trigger initial seed backup of `[storage-account-1]/data` (6 TiB) in Recovery Services vault. Allow substantial time for seed replication — start immediately |

---

## Pending Workstreams

The following workstreams are not yet executed. All associated validation items above are Pending until these workstreams complete.

| Workstream | Owner | Status | Validation items blocked |
|-----------|-------|--------|------------------------|
| ERP application installation (ERP-PROD + ERP-SQL) | ERP team / [Provider] | Not started | VC-CMP-09, VC-CMP-10, VC-CMP-11 |
| AADKERB configuration on `[storage-account-1]` | [Provider] | Not started (I03) | VC-STG-07, VC-STG-08, VC-STG-09 |
| VM resize decision — ERP-PROD and ERP-SQL | [Provider] + [Client] | Pending decision (I06, I07) | VC-CMP-07, VC-CMP-08 |
| ForeignGroup Owner removal | [Provider] | Not started (I04) | VC-SEC-07 |
| Gmail guest Owner removal | [Provider] | Not started (I05) | VC-SEC-08 |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — component-based validation record; 66 items across 6 areas; 35 Pass / 29 Pending / 2 Blockers; evidence sourced from discovery scripts run 2026-03-20 |
