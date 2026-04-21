# SOP — [Client] Azure Infrastructure (Post Go-Live)

| Field | Value |
|-------|-------|
| **Workstream** | Azure Infrastructure (azr) |
| **Tenant** | [Client] (`[destination-tenant].onmicrosoft.com`) |
| **Audience** | IT administrator responsible for ongoing Azure infrastructure management |
| **As-built reference** | `azr-asbuilt-infrastructure-v01.md` |
| **Last updated** | 2026-03-26 |

This SOP covers day-to-day and periodic operations for the [Client] Azure infrastructure following go-live. It is scoped to the Azure environment — for M365 tenant operations (mailbox, OneDrive, SharePoint, Teams) refer to `m365-sop-tenant-management-v01.md`; for device management (Intune, Autopilot) refer to `epm-sop-device-management-v01.md`.

---

## Quick Reference

### Subscriptions

| Subscription | Purpose | Key Resource Groups |
|-------------|---------|-------------------|
| Connectivity | Network hub, Firewall, VPN, Bastion | `rg-connectivity-network` |
| Identity | AADDS management | `rg-identity-network` |
| Management | Monitoring (Log Analytics, alerts) | `rg-management-monitoring`, `rg-management-network` |
| ERP | Production ERP workload, storage, backup | `rg-prod-erp` |
| Security | Security tooling (reserved) | — |
| DevOps | Development and automation | — |

### Key Resources

| Resource | Type | Subscription | Resource Group | Detail |
|----------|------|-------------|---------------|--------|
| `ERP-PROD` | VM | ERP | `rg-prod-erp` | D4s_v5; IP `[IP-REDACTED]`; ERP application server |
| `ERP-SQL` | VM | ERP | `rg-prod-erp` | E4s_v5; IP `[IP-REDACTED]`; SQL Server |
| `mgt` | VM | Management | `rg-management-network` | E4s_v5; IP `[IP-REDACTED]`; management jump host |
| `backupvault` | Recovery Services vault | ERP | `rg-prod-erp` | AlwaysON immutability (permanent) |
| `[storage-account-1]` | Storage account | ERP | `rg-prod-erp` | ERP file share (`data`, 6 TiB) |
| `[storage-account-2]` | Storage account | ERP | `rg-prod-erp` | Data file shares (`data` + `share`, 1.5 TiB each) |
| `law-platform-aue` | Log Analytics workspace | Management | `rg-management-monitoring` | Workspace ID `[GUID]` |
| `azfw-hub-aue` | Azure Firewall | Connectivity | `rg-connectivity-network` | Private IP `[IP-REDACTED]`; Standard SKU |
| `vpngw-hub-aue` | VPN Gateway | Connectivity | `rg-connectivity-network` | Public IP `[IP-REDACTED]`; VpnGw1; OpenVPN + Entra ID |
| `bas-hub-aue` | Azure Bastion | Connectivity | `rg-connectivity-network` | Public IP `[IP-REDACTED]`; Standard SKU |
| `ag-platform-alerts-aue` | Action group | Management | `rg-management-monitoring` | Routes to `admin1@[destination-tenant].onmicrosoft.com` |

### Admin Accounts

| Account | Role | Notes |
|---------|------|-------|
| `admin1@[destination-tenant].onmicrosoft.com` | Owner + UAA — all subscriptions | Primary Azure admin; alert recipient |
| `admin2@[destination-tenant].onmicrosoft.com` | Owner (Connectivity) + UAA — all subscriptions | Secondary Azure admin |

---

## 1. VM Management

### 1.1 Start / Stop a VM

**Portal:** Azure portal → Virtual machines → select VM → Start / Stop / Restart

**Azure CLI:**
```bash
# Start
az vm start --resource-group rg-prod-erp --name ERP-PROD

# Stop (deallocate — stops billing)
az vm deallocate --resource-group rg-prod-erp --name ERP-PROD

# Restart
az vm restart --resource-group rg-prod-erp --name ERP-PROD
```

> Always use `deallocate` rather than `stop` to avoid continued compute charges on a stopped VM.

### 1.2 Connect to a VM via Azure Bastion

Bastion provides secure browser-based or native-client RDP/SSH without exposing VM ports to the internet.

**Portal (browser RDP):**
1. Azure portal → Virtual machines → `ERP-PROD` (or `ERP-SQL`, `mgt`)
2. Connect → Bastion
3. Enter VM local admin credentials (password retrieved via LAPS if applicable)
4. Connect

**Native client (local RDP via Bastion tunnel):**
```bash
az network bastion rdp --name bas-hub-aue --resource-group rg-connectivity-network \
  --target-resource-id <VM-resource-ID>
```

> Do not open RDP (3389) or SSH (22) NSG rules directly on VM subnets. All VM access must be via Bastion.

### 1.3 Resize a VM

Resizing requires stopping (deallocating) the VM first. Schedule a maintenance window.

```bash
# Step 1 — Deallocate
az vm deallocate --resource-group rg-prod-erp --name ERP-PROD

# Step 2 — Resize
az vm resize --resource-group rg-prod-erp --name ERP-PROD --size Standard_D8s_v5

# Step 3 — Start
az vm start --resource-group rg-prod-erp --name ERP-PROD
```

> **ERP-SQL resize note:** ERP-SQL runs SQL Server — stopping the VM causes SQL downtime. Coordinate with the ERP application team and [Client] before resizing. Confirm ERP application is shut down cleanly first.

> Open issues: I06 (ERP-PROD D4s_v5 → D8s_v5) and I07 (ERP-SQL E4s_v5 → E8s_v5) — resize decision pending.

### 1.4 Check VM Status and Extension Health

```bash
# VM power state
az vm get-instance-view --resource-group rg-prod-erp --name ERP-PROD \
  --query "instanceView.statuses[?starts_with(code,'PowerState')].displayStatus"

# Extension state
az vm extension list --resource-group rg-prod-erp --vm-name ERP-PROD \
  --query "[].{name:name, state:provisioningState}"
```

Expected extensions on ERP-PROD and ERP-SQL: `AzureMonitorWindowsAgent` (Succeeded). Expected on ERP-SQL additionally: `SqlIaaSAgent` (Succeeded).

---

## 2. Backup Monitoring

### 2.1 Daily Backup Health Check

**Portal:** Recovery Services vaults → `backupvault` (ERP subscription) → Backup items → Check Protection State for all items

Expected protection states:

| Item | Expected State |
|------|---------------|
| VM: `ERP-PROD` | Protected |
| VM: `ERP-SQL` | Protected (after I01 resolved) |
| Files: `[storage-account-1]/data` | Protected (after I02 resolved) |
| Files: `[storage-account-2]/data` | Protected |
| Files: `[storage-account-2]/share` | Protected |

Any item showing `Warning`, `Critical`, or `IRPending` requires immediate investigation.

**Azure CLI — check protection state:**
```bash
az backup item list --resource-group rg-prod-erp --vault-name backupvault \
  --query "[].{name:name, state:properties.protectionState, lastBackup:properties.lastBackupTime}"
```

### 2.2 Resolve IRPending State

IRPending means the backup policy is assigned but the initial seed backup has never completed. This is a go-live blocker for ERP-SQL (I01) and `[storage-account-1]/data` (I02).

**To trigger initial seed backup (portal):**
1. Recovery Services vaults → `backupvault` → Backup items
2. Select the item in IRPending state
3. Backup Now → select retention period → OK
4. Monitor job in Backup Jobs until Status = Completed

> `[storage-account-1]/data` is 6 TiB — initial seeding will take many hours. Start well before go-live on 31 March 2026.

### 2.3 Vault Immutability Warning

The `backupvault` has `AlwaysON` immutability (locked). This setting is **permanent and irreversible**. Consequences:
- Backup data cannot be deleted for the retention period (even by administrators)
- Retention policies cannot be shortened retroactively
- Accidental backup items cannot be force-deleted

This provides strong ransomware protection. Do not attempt to change immutability settings — the operation will be rejected.

### 2.4 Add Backup Failure Alert

No backup failure alert is currently configured. Add one to ensure notification if a nightly backup fails.

**Portal:** Recovery Services vaults → `backupvault` → Alerts → + New alert rule
- Signal: Backup Health Events
- Condition: Backup job failed
- Action group: `ag-platform-alerts-aue`

---

## 3. Storage Administration

### 3.1 File Share Quota Management

**Portal:** Storage accounts → select account → File shares → select share → Quota

```bash
# Check current usage and quota
az storage share show --account-name [storage-account-1] --name data \
  --query "{quota:properties.quota, shareUsageBytes:stats.shareUsageBytes}"
```

> `[storage-account-1]/data` is provisioned at 6 TiB. Azure Files charges for provisioned capacity (not used capacity) on premium tier and LRS — confirm billing model and adjust quota only if needed.

### 3.2 Configure AADKERB on `[storage-account-1]` (I03)

AADKERB enables Entra Kerberos authentication for Azure Files SMB. Required for the Intune `CFG-[Client]-KerberosTGT` profile and for applying the Entra group RBAC model to the ERP file share.

**PowerShell (run as Global Admin):**
```powershell
# Install module if not present
Install-Module -Name AzFilesHybrid -AllowClobber

Import-Module AzFilesHybrid

# Set Entra Kerberos on [storage-account-1]
Set-AzStorageAccount -ResourceGroupName "rg-prod-erp" `
    -AccountName "[storage-account-1]" `
    -EnableAzureActiveDirectoryKerberosForFile $true `
    -ActiveDirectoryDomainName "[client-domain]" `
    -ActiveDirectoryDomainGuid "<tenant-domain-GUID>"
```

After enabling AADKERB:
1. Apply Entra group RBAC assignments on `[storage-account-1]/data` (align with `[storage-account-2]` model)
2. Add `PROD-Files-Read`, `PROD-Files-Modify`, `PROD-Files-Admins` groups with appropriate Storage File Data SMB roles
3. Verify `CFG-[Client]-KerberosTGT` profile applies successfully on enrolled devices

### 3.3 Storage RBAC — Group Model

Target RBAC model for both storage accounts:

| Group | Role | Shares |
|-------|------|--------|
| `PROD-Files-Read` | Storage File Data SMB Share Reader | `data`, `share` |
| `PROD-Files-Modify` | Storage File Data SMB Share Contributor | `data`, `share` |
| `PROD-Files-Admins` | Storage File Data SMB Share Elevated Contributor | `data`, `share` |

`[storage-account-2]` already follows this model. `[storage-account-1]` must be aligned after AADKERB configuration (I03). Remove direct-user [User] assignments once group model is in place.

**Add group RBAC assignment:**
```bash
az role assignment create \
  --role "Storage File Data SMB Share Contributor" \
  --assignee-object-id <group-object-id> \
  --scope /subscriptions/<ERP-sub-id>/resourceGroups/rg-prod-erp/providers/Microsoft.Storage/storageAccounts/[storage-account-1]/fileServices/default/fileshares/data
```

### 3.4 Restrict Storage Network Access

Both storage accounts have `NetworkDefaultAction=Allow` — the public endpoint is accessible from any network. Change to `Deny` to enforce private-only access.

```bash
# Restrict to private endpoint + AzureServices exception
az storage account update --name [storage-account-1] --resource-group rg-prod-erp \
  --default-action Deny --bypass AzureServices

az storage account update --name [storage-account-2] --resource-group rg-prod-erp \
  --default-action Deny --bypass AzureServices
```

> Confirm with the ERP application team that no component accesses storage via the public endpoint before making this change.

---

## 4. Security Operations

### 4.1 Defender for Cloud Alerts

**Portal:** Microsoft Defender for Cloud → Security alerts (Management subscription or switch to ERP subscription)

Triage process:
1. Review alert severity (High / Medium / Low)
2. Identify affected resource (VM, storage account, subscription)
3. Follow remediation steps in the alert detail
4. Dismiss only after confirmed false positive or remediation complete

> Defender for Cloud is Free tier — Foundational CSPM is active but EDR, FIM, and vulnerability assessment are not available without Defender for Servers Plan 2.

### 4.2 Enable Defender for Servers Plan 2 (Pending)

A 30-day free trial is available on all paid Defender plans.

**Portal:** Defender for Cloud → Environment settings → select ERP subscription → Defender plans → Servers → Plan 2 → Save

Plan 2 enables:
- Endpoint detection and response (Microsoft Defender for Endpoint)
- File integrity monitoring
- Just-in-time VM access
- Vulnerability assessment (Qualys or MDAM)
- 500 MB/day free Log Analytics ingestion per server

### 4.3 Remove ForeignGroup Owner (I04)

An unresolvable ForeignGroup (`[GUID]`) holds Owner on 6 subscriptions (Connectivity, DevOps, ERP, Identity, Management, Security). This is a standing privilege escalation risk.

**Steps:**
1. Confirm with [Provider] Azure team: identify whether the group belongs to [Provider]'s tenant and is still required
2. If safe to remove — for each affected subscription:

```bash
az role assignment delete \
  --assignee "[GUID]" \
  --role Owner \
  --scope /subscriptions/<subscription-id>
```

### 4.4 Remove Gmail Guest Owner (I05)

Guest account `[tenant-setup-account]#EXT#@[destination-tenant].onmicrosoft.com` holds Owner on all management groups and `Azure subscription 1`.

**Steps:**
1. Confirm with [Provider] whether the guest account is still required (may have been used during initial tenant setup)
2. Remove Owner from management groups:

**Portal:** Microsoft Entra ID → Properties → Manage security defaults → then Azure portal → Management groups → [client] → Access control (IAM) → remove Owner assignment

3. Remove from `Azure subscription 1` if the subscription is not in use, or downgrade to Reader

### 4.5 Configure Security Contacts

**Portal:** Defender for Cloud → Environment settings → select subscription → Email notifications → enter security contact email and phone

Configure for each subscription (Connectivity, Identity, Management, ERP) or set once at the `[client]` management group level to cascade to all subscriptions.

### 4.6 RBAC Review

Periodically review RBAC assignments to confirm:
- No new unintended Owner assignments
- Former staff removed (check for departed [Provider] personnel)
- Group memberships (`Azure-Readers`, `PROD-Files-*`) reflect current staff

```bash
# List all role assignments in a subscription
az role assignment list --subscription <subscription-id> \
  --query "[].{principal:principalName, role:roleDefinitionName, scope:scope}" \
  --output table
```

---

## 5. Monitoring and Alerts

### 5.1 Log Analytics Queries

**Portal:** Log Analytics workspaces → `law-platform-aue` (Management subscription) → Logs

**Failed logon events (last 24 hours):**
```kusto
SecurityEvent
| where EventID == 4625
| where TimeGenerated > ago(24h)
| summarize count() by Account, Computer, IpAddress
| order by count_ desc
```

**VM CPU above 80% (last 1 hour):**
```kusto
Perf
| where ObjectName == "Processor" and CounterName == "% Processor Time"
| where TimeGenerated > ago(1h)
| summarize avg(CounterValue) by Computer, bin(TimeGenerated, 5m)
| where avg_CounterValue > 80
```

**Firewall deny events (last 24 hours):**
```kusto
AzureDiagnostics
| where Category == "AzureFirewallApplicationRule" or Category == "AzureFirewallNetworkRule"
| where action_s == "Deny"
| where TimeGenerated > ago(24h)
| summarize count() by msg_s, sourceIP_s
| order by count_ desc
```

**Disk space warning (less than 20% free):**
```kusto
Perf
| where ObjectName == "LogicalDisk" and CounterName == "% Free Space"
| where TimeGenerated > ago(1h)
| where CounterValue < 20
| summarize min(CounterValue) by Computer, InstanceName
```

### 5.2 Alert Rules — Reference

| Alert | Trigger | Action |
|-------|---------|--------|
| `alert-vm-cpu-high-erp` | CPU > threshold on ERP-PROD or ERP-SQL | Investigate load; check ERP application logs |
| `alert-vm-cpu-high-mgt` | CPU > threshold on mgt VM | Investigate running processes |
| `alert-vm-disk-low` | Low free disk space | Extend data disk or clean up |
| `alert-failed-logons` | Failed logon spike | Investigate source IPs; check for brute force |
| `alert-firewall-denies` | Firewall deny spike | Review firewall rule gaps; check for port scanning |

### 5.3 Update Action Group Recipients

**Portal:** Monitor → Action groups → `ag-platform-alerts-aue` → Email/SMS/Push/Voice → add recipient

Add a second recipient (shared mailbox or second admin) to ensure alerts are not missed when `admin1` is unavailable.

### 5.4 Extend Log Analytics Retention

**Portal:** Log Analytics workspaces → `law-platform-aue` → Usage and estimated costs → Data retention → set to 90 days (minimum recommended)

---

## 6. Firewall and Network Operations

### 6.1 Review Azure Firewall Logs

```kusto
-- Firewall deny events (KQL in law-platform-aue)
AzureDiagnostics
| where ResourceType == "AZUREFIREWALLS"
| where msg_s contains "Deny"
| where TimeGenerated > ago(24h)
| project TimeGenerated, msg_s, sourceIP_s, destinationPort_d
| order by TimeGenerated desc
```

### 6.2 Add Azure Firewall Rule

All outbound and cross-spoke traffic is routed through `azfw-hub-aue`. When ERP application firewall rules are required (e.g., ERP server calling an external service), add application or network rules.

**Portal:** Azure Firewall → `azfw-hub-aue` → Rules (classic) or Firewall Policy → Application / Network rule collections → Add rule

**CLI — add network rule to existing collection:**
```bash
az network firewall network-rule create \
  --resource-group rg-connectivity-network \
  --firewall-name azfw-hub-aue \
  --collection-name ERP-outbound \
  --name allow-erp-<service> \
  --protocols TCP \
  --source-addresses [IP-RANGE] \
  --destination-addresses <target-IP> \
  --destination-ports 443
```

> Document every firewall rule change in the project log with justification.

### 6.3 VPN Gateway Management

**Check connected P2S clients:**
**Portal:** VPN Gateway → `vpngw-hub-aue` → Point-to-site configuration → Connected users

**Revoke a VPN certificate (disconnect a user):**
**Portal:** VPN Gateway → `vpngw-hub-aue` → Point-to-site configuration → Revoked certificates → add the certificate thumbprint

**Regenerate VPN client configuration (after policy or certificate change):**
**Portal:** VPN Gateway → `vpngw-hub-aue` → Point-to-site configuration → Download VPN client → push updated profile to devices via Intune (`CFG-[Client]-VPN-AzureGateway`)

---

## 7. Troubleshooting Common Issues

### 7.1 User Cannot Connect to ERP via VPN

1. Confirm `CFG-[Client]-VPN-AzureGateway` profile status = Succeeded in Intune device view
2. On the device: Settings → Network → VPN → `[client]VPN` — attempt manual connect
3. If connection fails, collect VPN event log: `Applications and Services Logs → Microsoft → Windows → VpnClient → Operational`
4. Confirm `vpngw-hub-aue` is running: Azure portal → Virtual network gateways → `vpngw-hub-aue` → Status = Running
5. Confirm Azure Firewall is not blocking the VPN handshake (check firewall logs for denies from the P2S pool `[IP-RANGE]`)
6. Check Entra sign-in logs for the user (Entra ID → Sign-in logs) — look for failed VPN auth

### 7.2 User Cannot Access Azure File Share

1. Confirm AADKERB is configured on `[storage-account-1]` (I03) — without AADKERB, TGT acquisition fails
2. Confirm `CFG-[Client]-KerberosTGT` profile status = Succeeded on the enrolled device
3. Confirm user's Entra account is a member of `PROD-Files-Read` or `PROD-Files-Modify`
4. Test mapping the share manually on the device:
   ```
   net use Z: \\[storage-account-1].file.core.windows.net\data /user:Azure\<UPN>
   ```
5. If access denied, confirm RBAC assignment at the share level (not just storage account level)

### 7.3 ERP-SQL Backup Fails (IRPending / Warning)

1. Portal: Recovery Services vaults → `backupvault` → Backup items → Azure Virtual Machine → `ERP-SQL`
2. Check Last Backup Status and error code
3. If IRPending: trigger a manual seed backup (see Section 2.2)
4. If Warning/Error: check Backup Jobs for the job detail and follow the error remediation link
5. Confirm `AzureMonitorWindowsAgent` is Succeeded on ERP-SQL — AMA is required for backup health signals to flow to Log Analytics

### 7.4 Azure Monitor Alert Not Firing

1. Portal: Monitor → Alerts → confirm the alert rule is Enabled
2. For metric alerts (`alert-vm-cpu-high-*`): confirm the action group linkage in the alert rule definition (CSV did not capture action group for metric alerts — verify in portal)
3. For scheduled query alerts: check the KQL query in Log Analytics directly to confirm it returns data when the condition is met
4. Check action group: Monitor → Action groups → `ag-platform-alerts-aue` → Test → send test notification

### 7.5 VM Disk Space Low

**Extend managed disk (ERP-PROD data disk — `ERP-data`):**
```bash
# Step 1 — Stop VM
az vm deallocate --resource-group rg-prod-erp --name ERP-PROD

# Step 2 — Resize disk (example: extend from 6 TiB to 8 TiB)
az disk update --resource-group rg-prod-erp --name <disk-name> --size-gb 8192

# Step 3 — Start VM
az vm start --resource-group rg-prod-erp --name ERP-PROD

# Step 4 — Extend volume inside Windows (Disk Management or diskpart)
```

> Notify the ERP application team before stopping ERP-PROD — ERP services must be shut down cleanly.

---

## 8. Periodic Maintenance

| Task | Frequency | Owner | Notes |
|------|-----------|-------|-------|
| Backup health check — all protected items | Daily | Azure admin | Portal: Recovery Services vaults → `backupvault` → Backup items |
| Review Monitor alerts and action group | Weekly | Azure admin | Confirm no accumulated unreviewed alerts |
| RBAC review — Owner and UAA assignments | Monthly | Azure admin | Check for stale or unintended assignments; run `az role assignment list` per subscription |
| Log Analytics query — failed logons and firewall denies | Weekly | Azure admin | Baseline: < 10 failed logons/day per host; unexpected firewall deny spikes warrant investigation |
| Defender for Cloud recommendations | Monthly | Azure admin | Portal: Defender for Cloud → Recommendations; action High severity items |
| Azure Firewall rule review | Quarterly | Azure admin | Remove rules no longer required; confirm ERP application rules are still valid |
| VPN Gateway certificate expiry check | Annually | Azure admin | P2S VPN certificates — confirm expiry dates and renew before expiry |
| BitTitan app secret renewal | 2026-11-09 | M365 admin | `MigrationWiz – [Client] Destination` client secret expires 2026-12-09 — see `m365-sop-tenant-management-v01.md` Section 7 |

---

## 9. Escalation

| Tier                   | Contact                                             | When to engage                                                                                                                                    |
| ---------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Internal Azure admin   | `admin1` / `admin2`                           | First point of contact for all Azure issues                                                                                                       |
| [Provider] Azure team    | [Admin 1] ([Provider])                          | Design questions, unresolved infrastructure issues, ForeignGroup/RBAC cleanup (I04/I05)                                                           |
| Microsoft Support      | Azure portal → Help + support → New support request | Azure platform issues, unexpected outages, Defender for Cloud incidents                                                                           |
| ERP application vendor | Via [Client]                                        | ERP application errors ([Provider] validates boot, SQL, and service start only — functional ERP issues are customer responsibility per SOW REQ-026) |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — post go-live SOP for Azure infrastructure; covers VM management, backup, storage, security, monitoring, firewall, troubleshooting, and periodic maintenance |
