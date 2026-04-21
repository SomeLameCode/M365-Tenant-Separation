# Acceptance Criteria — Azure Infrastructure Migration

| Field | Value |
|-------|-------|
| **Workstream** | Azure Infrastructure (azr) |
| **Scope** | Azure landing zone, ERP servers, Azure Files — [Client] |
| **SOW reference** | [Provider] SOW Section 5.4 — Acceptance Criteria (23 Feb 2026) |
| **Requirements register** | `_project-management/requirements.md` |
| **As-built record** | `azr-asbuilt-infrastructure-v01.md` |
| **Validation record** | `azr-validation-migration-v01.md` |
| **Last updated** | 2026-03-26 |

This document records the SOW acceptance criteria that the Azure workstream is responsible for, the Azure deliverable that satisfies each criterion, and the current status. Customer sign-off against these criteria is required before the engagement is considered complete.

> **ERP server approach note:** REQ-019 references a V2V migration. The agreed approach was changed to a fresh build in Azure — ERP-PROD and ERP-SQL were provisioned as new VMs. This meets the intent of REQ-019 (ERP servers operational in Azure). ERP application installation is the remaining step.

> **File share migration note:** REQ-028 and REQ-030 reference file migration. File migration was completed via Robocopy prior to go-live. Robocopy preserved NTFS permissions (REQ-028 satisfied) and migrated all in-scope folders (REQ-030 satisfied). Spot-check validation (REQ-031) and end-user file access validation (REQ-032) remain pending AADKERB configuration (I03).

---

## Acceptance Criteria

### ERP Infrastructure

| REQ ID | Acceptance Criterion | Azure Deliverable | Status | Notes |
|--------|---------------------|-------------------|--------|-------|
| REQ-019 | ERP servers successfully provisioned in Azure | ERP-PROD (D4s_v5, `[IP-REDACTED]`) and ERP-SQL (E4s_v5, `[IP-REDACTED]`) deployed in `vnet-prod-aue`; VMs running | In Progress | VMs provisioned; ERP application installation pending. Approach changed from V2V to fresh build — intent of REQ-019 is met once application is installed and services are running |
| REQ-020 | VM configuration matches target specification in design document | `azr-asbuilt-infrastructure-v01.md` — VM inventory table; design deviations D01/D02 documented | Open | Both VMs are undersized vs design: ERP-PROD D4s_v5 (deployed) vs D8s_v5 (designed); ERP-SQL E4s_v5 (deployed) vs E8s_v5 (designed). Resize decision required (I06, I07) |
| REQ-021 | SQL Server service running, healthy, and reachable from ERP application | `SqlIaaSAgent` extension installed on ERP-SQL; SQL-in-VM features enabled | Open | SQL Server service status and connectivity to ERP application cannot be confirmed until ERP application is installed (REQ-022) |
| REQ-022 | ERP application services launch successfully | VMs provisioned and running; Azure Firewall, VPN, and network routing in place | Open | ERP application not yet installed. Application install is the outstanding workstream for the Azure/ERP team |
| REQ-023 | ERP client loads to the login screen without error | Network routing (hub-spoke, Firewall, UDRs) confirmed in `azr-asbuilt-infrastructure-v01.md` | Open | Cannot validate ERP client login until application is installed (REQ-022) |
| REQ-024 | Users can successfully authenticate to the ERP environment via designated access method | `CFG-[Client]-VPN-AzureGateway` Intune profile deployed to enrolled devices; OpenVPN + Entra ID auth to `vpngw-hub-aue` (`[IP-REDACTED]`); P2S pool `[IP-RANGE]` routes to ERP subnets | Open | VPN infrastructure is ready. End-to-end authentication cannot be validated until ERP application is installed. EPM workstream owns VPN profile delivery — see `epm-acceptance-device-migration-v01.md` REQ-024 |
| REQ-025 | Network routing and firewall rules allow access from target environment to ERP servers | Hub-spoke UDRs route all traffic through `azfw-hub-aue`; ERP-PROD and ERP-SQL in `vnet-prod-aue`; Bastion available for admin access | Open | Firewall application rules for ERP traffic must be confirmed once ERP application ports are known. Network infrastructure is in place |

---

### Azure Files

| REQ ID | Acceptance Criterion | Azure Deliverable | Status | Notes |
|--------|---------------------|-------------------|--------|-------|
| REQ-027 | Azure file share created with correct capacity and configuration | `[storage-account-1]/data` — 6 TiB quota; StorageV2/LRS; private endpoint in `PrivateEndpoints` subnet; deployed in ERP subscription | Open | Share created and sized correctly. AADKERB not configured (I03) — required for Kerberos TGT-based access from Intune-enrolled devices. Network access `NetworkDefaultAction=Allow` should be changed to Deny to enforce private-only access |
| REQ-028 | NTFS permissions applied like-for-like with source environment | File migration completed via Robocopy — NTFS permission-preserving copy | Done | Robocopy preserves NTFS ACLs on file copy. RBAC-layer access (Azure Files SMB permissions) still requires AADKERB configuration on `[storage-account-1]` before Entra group-based access model can be applied |
| REQ-029 | Test accounts can access the Azure file share from a test endpoint | `CFG-[Client]-KerberosTGT` Intune profile deployed to all devices; `[storage-account-2]` accessible via AADKERB | Open | **Blocker (I03):** AADKERB not configured on `[storage-account-1]`. The KerberosTGT profile acquires a TGT for Entra Kerberos — this will fail for `[storage-account-1]` until AADKERB is enabled on that account. `[storage-account-2]` has AADKERB configured and is accessible |
| REQ-030 | All in-scope folders migrated to the target environment | File migration completed via Robocopy prior to go-live | Done | Robocopy completed. Spot-check validation (REQ-031) recommended to confirm folder structure consistency |
| REQ-031 | Spot-check of top-level folder structures confirms consistency with source | File migration complete; spot-check validation planned | Open | Manual spot-check required: compare top-level folder list on `[storage-account-1]/data` against source. Confirm with [Client] representative |
| REQ-032 | File open, save, and create actions function correctly for a test user | `[storage-account-1]/data` mounted and accessible via Robocopy-migrated data | Open | End-to-end file access test requires AADKERB configuration (I03) and Kerberos TGT propagation to an enrolled device. Cannot validate until I03 is resolved |

---

### Cutover

| REQ ID  | Acceptance Criterion                                                                        | Azure Deliverable                                                                                      | Status | Notes                                                                                                                                                                        |
| ------- | ------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ | ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| REQ-036 | Users can access the ERP system (login only; functional checks are customer responsibility) | VPN connectivity to `vnet-prod-aue` via `vpngw-hub-aue`; Bastion for admin access; Firewall in place   | Open   | ERP application install required before user login can be tested. Customer is responsible for ERP functional/business testing (REQ-026 is N/A per SOW)                       |
| REQ-037 | Users can access Azure file shares                                                          | `[storage-account-1]/data` — 6 TiB; `[storage-account-2]/data` and `/share` — 1.5 TiB each; file data migrated | Open   | `[storage-account-2]` accessible (AADKERB configured). `[storage-account-1]` blocked on I03 (AADKERB). Full user access requires I03 resolution and enrolled-device VPN connectivity |
| REQ-038 | No P1 or P2 issues outstanding at cutover                                                   | Recovery Services vault configured; backup policies assigned; `ERP-PROD` backup healthy                | Open   | **Two P1 blockers open:** I01 (ERP-SQL IRPending — never backed up); I02 (`[storage-account-1]/data` IRPending — 6 TiB never backed up). Both must be resolved before go-live     |

---

### Documentation and Handover

| REQ ID | Acceptance Criterion | Azure Deliverable | Status | Notes |
|--------|---------------------|-------------------|--------|-------|
| REQ-039 | Migration Design Document updated with all as-built changes | `azr-asbuilt-infrastructure-v01.md` — consolidated as-built record; design deviation table (D01-D10); open issues (I01-I07) | In Progress | As-built record complete. Final pass to be performed after ERP application install and remaining issues resolved |
| REQ-040 | As-built documentation covering M365, ERP, and file migration outcomes delivered | `azr-asbuilt-infrastructure-v01.md`, `azr-acceptance-migration-v01.md` (this document), `azr-validation-migration-v01.md`, `azr-sop-infrastructure-v01.md` | In Progress | Azure delivery set in progress. Final versions after issue resolution |
| REQ-041 | All high and critical issues resolved, or agreed workaround in place | Open Azure issues: I01 (ERP-SQL IRPending), I02 ([storage-account-1]/data IRPending), I03 (AADKERB), I04 (ForeignGroup Owner), I05 (Gmail Owner), I06/I07 (VM sizing) | Open | I01 and I02 are go-live blockers. I03 blocks file share access. I04/I05 are security risks requiring removal. I06/I07 require a resize decision |
| REQ-042 | Customer validates systems operational and signs off formally | All Azure acceptance criteria above met; customer confirms ERP accessible, file shares accessible, infrastructure stable | Open | Final sign-off gate; triggered once all criteria are met and ERP application is operational |

---

## Outstanding Actions Before Sign-Off

| #   | Action                                                                                                           | Owner               | Priority                        | Dependency                                                                    |
| --- | ---------------------------------------------------------------------------------------------------------------- | ------------------- | ------------------------------- | ----------------------------------------------------------------------------- |
| 1   | Trigger initial backup of `ERP-SQL` — confirm seed backup completes before go-live                               | [Provider]            | P1 — Blocker (I01)              | None — action immediately                                                     |
| 2   | Trigger initial backup of `[storage-account-1]/data` (6 TiB) — monitor progress; allow sufficient time before go-live | [Provider]            | P1 — Blocker (I02)              | None — action immediately; 6 TiB seeding takes significant time               |
| 3   | Configure AADKERB on `[storage-account-1]` storage account                                                            | [Provider]            | P2 (I03)                        | Required before REQ-027, REQ-029, REQ-032, REQ-037 can be closed              |
| 4   | Identify and remove ForeignGroup (`23b92538-...`) Owner role from 6 subscriptions                                | [Provider]            | P2 (I04)                        | Raise with [Provider] Azure team to confirm identity before removal             |
| 5   | Review and remove (or downgrade) Gmail guest Owner role from all management groups                               | [Provider]            | P2 (I05)                        | Confirm with [Provider] whether guest account is still required post-deployment |
| 6   | Resize decision for ERP-PROD (D4s_v5 → D8s_v5) and ERP-SQL (E4s_v5 → E8s_v5)                                     | [Provider] + [Client] | P3 (I06, I07)                   | Resize requires VM stop; schedule maintenance window if proceeding            |
| 7   | Install ERP application on ERP-PROD and ERP-SQL; confirm SQL service, ERP services, and ERP client launch        | [Provider] / ERP team | Required for REQ-019 to REQ-023 | Azure VMs and network are ready                                               |
| 8   | Confirm Azure Firewall application rules for ERP application ports                                               | [Provider]            | Required for REQ-025            | ERP application ports known once application is installed                     |
| 9   | Perform spot-check of `[storage-account-1]/data` top-level folder structure against source                            | [Provider] + [Client] | Required for REQ-031            | Can be done now — mount via Bastion + direct access                           |
| 10  | Change `NetworkDefaultAction` to Deny on both storage accounts; add `AzureServices` exception                    | [Provider]            | Security hardening              | Coordinate with ERP application team to confirm no public-endpoint dependency |
| 11  | Complete Azure delivery documentation set; final as-built pass after ERP install                                 | [Provider]            | Required for REQ-039, REQ-040   | After ERP application workstream completes                                    |

---

## Sign-Off

| Role | Name | Signature | Date |
|------|------|-----------|------|
| Project Manager — [Provider] | | | |
| Technical Lead — [Provider] | | | |
| Authorised Representative — [Client] | | | |

---

## Change History

| Version | Date | Author | Change |
|---------|------|--------|--------|
| v01 | 2026-03-26 | [Admin 2] | Initial version — Azure acceptance criteria mapped from requirements.md REQ-019 to REQ-042; reflects fresh-build ERP approach and Robocopy file migration completion |
