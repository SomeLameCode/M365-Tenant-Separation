# azr-asbuilt-universalprint-v01 — Azure Universal Print As-Built

**Project:** [Client] — M365 + Azure Tenant Separation
**Workstream:** AZR — Azure Infrastructure
**Document type:** As-Built
**Status:** DRAFT — open items noted below
**Date:** 2026-04-10
**Author:** [Provider]

---

## 1. Overview

Microsoft Universal Print is a cloud-based print service included in Microsoft 365 Business
Premium. It replaces traditional print servers by registering printers directly in Azure and
delivering print jobs via the Microsoft cloud. Users add printers through Windows Settings;
no driver installation or VPN connectivity to a print server is required.

[Client] was provisioned with Universal Print as part of the new M365 tenant. All six
production printers are FUJIFILM Apeos series multifunction devices, which support Universal
Print natively (no on-premises connector required). Printers were registered to the [Client]
tenant on or immediately after go-live (31 March 2026).

**Service:** Microsoft Universal Print
**Tenant:** [destination-tenant].onmicrosoft.com
**Licensing:** Included in Microsoft 365 Business Premium (up to 25 printers per license, pooled)
**Printers registered:** 6
**Sites covered:** 6
**Connector required:** No (all printers are native Universal Print devices)

---

## 2. Printer Inventory

All printers are FUJIFILM Apeos series, accepting jobs, and shared via printer shares.

| Printer Share Name | Model | Site | Registered (UTC) | Printer ID (GUID) |
|--------------------|-------|------|------------------|-------------------|
| STARSC01 | FUJIFILM Apeos C2561 | Location5 | 2026-04-02 | [GUID] |
| STARBRIN01 | FUJIFILM Apeos C3061 | Location1 North | 2026-04-02 | [GUID] |
| STARLYN01 | FUJIFILM Apeos C3061 | Location4 | 2026-04-02 | [GUID] |
| STARHO2 | FUJIFILM Apeos C3061 | Head Office — Floor 2 | 2026-04-02 | [GUID] |
| STARHO1 | FUJIFILM Apeos C3061 | Head Office — Floor 1 | 2026-04-02 | [GUID] |
| STARTUL01 | FUJIFILM Apeos C3061 | Location6 | 2026-03-31 | [GUID] |

Notes:
- STARTUL01 was the first printer registered (go-live day, 31 March 2026)
- All remaining printers registered 1-2 April 2026 (immediately post-cutover)
- `IsAcceptingJobs = True` on all printers at time of inventory (2026-04-10)

---

## 3. Printer Shares and Access Control

Each printer has a corresponding printer share. Access is restricted (`AllowAllUsers = False`)
and controlled via Entra ID security groups — one group per site.

| Share Name | Share ID (GUID) | Entra Group | Site |
|------------|-----------------|-------------|------|
| STARSC01 | [GUID] | Printer Location5 | Location5 |
| STARBRIN01 | [GUID] | Printer Location1 North | Location1 North |
| STARLYN01 | [GUID] | Printer Location4 | Location4 |
| STARHO2 | [GUID] | Printer HO 2 | Head Office — Floor 2 |
| STARHO1 | [GUID] | Printer HO1 | Head Office — Floor 1 |
| STARTUL01 | [GUID] | Printer Location6 | Location6 |

Access control design:
- Users are added to their site's Entra group (e.g. "Printer Location5") to gain access
  to that site's printer share.
- Users travelling to another site can be added to that site's group temporarily.
- AllowAllUsers is explicitly set to False on all shares — no open access.

---

## 4. Connector

One connector object was found registered in the Universal Print tenant at time of inventory.
Connector detail export did not complete successfully during the discovery run (object schema
issue with the UniversalPrintManagement PowerShell module); connector identity confirmed via
console output only.

**Connector count:** 1
**Connector detail:** Pending re-run with corrected export (connector name and host machine TBC)

Note: All six production printers operate as native Universal Print devices
(`HasPhysicalDevice = False`, no ConnectorId on printer objects). The registered connector
is not required for current production printing operations. It may represent a legacy
registration or a connector installed during initial testing.

**Action required:** Confirm connector identity and host machine. If unused, consider
deregistering to keep the tenant clean.

---

## 5. Deployment Method

Printers were registered directly from each physical device's control panel or web interface
using the FUJIFILM Universal Print registration workflow. No Windows connector software was
installed or required.

**Intune printer deployment:** Not confirmed. Check whether printer shares are pushed to user
devices via an Intune Configuration Profile (Devices -> Configuration -> search "print").
If no Intune profile exists, users are adding printers manually via Settings -> Printers &
scanners -> Add a printer.

**Action required:** Confirm whether Intune deployment profile exists and, if so, capture
profile name and assigned groups.

---

## 6. Discovery Method

Inventory collected using `src/azure/Get-DstUniversalPrint.ps1` on 2026-04-10.
Output: `src/azure/output/20260410-154750/`

Files produced:
- `up-connectors.csv` — connector objects (export incomplete; see section 4)
- `up-printers.csv` — printer inventory with registration dates
- `up-shares.csv` — printer share names and printer mappings
- `up-share-members.csv` — per-share Entra group access list

---

## 7. Open Items

| # | Item | Owner | Status |
|---|------|-------|--------|
| UP-01 | Confirm connector identity and host machine | [Provider] | Open |
| UP-02 | Confirm Intune printer deployment profile (or absence) | [Provider] | Open |
| UP-03 | Confirm no printers were excluded from Universal Print (all sites covered) | [Client] | Open |
