# Delivery Status

> Updated by `/end-delivery` at the close of each session.
> Status values: `-` Not started | `WIP` In progress | `DRAFT` Under review | `DONE` Complete | `N/A` Not applicable

---

## Status by Workstream and Document Type

| Doctype      | m365 | epm  | az   | prj |
|--------------|------|------|------|-----|
| `design`     | DONE | DONE | N/A  | -   |
| `testplan`   | DONE | DONE | N/A  | -   |
| `testcases`  | DONE | DONE | N/A  | -   |
| `runbook`    | DONE | DONE | N/A  | -   |
| `config`     | -    | DONE | N/A  | -   |
| `asbuilt`    | DONE  | DONE | DONE | -   |
| `sop`        | DONE | DONE | DONE | -   |
| `acceptance` | DONE | DONE | WIP  | -   |
| `validation` | DONE | DONE | WIP  | -   |

---

## Document Register

| Filename | Doctype | WBS | Status | Last Updated |
|----------|---------|-----|--------|--------------|
| `epm-design-autopilot-v01.md` | `design` | epm | DONE | 2026-03-26 |
| `epm-summary-s02-v01.md` | `summary` | epm | DONE | 2026-03-26 |
| `epm-sop-device-management-v01.md` | `sop` | epm | DONE | 2026-04-09 |
| `epm-testplan-device-migration-v01.md` | `testplan` | epm | DONE | 2026-03-26 |
| `epm-testcases-device-migration-v01.md` | `testcases` | epm | DONE | 2026-04-09 |
| `epm-validation-device-migration-v01.md` | `validation` | epm | DONE | 2026-04-09 |
| `epm-acceptance-device-migration-v01.md` | `acceptance` | epm | DONE | 2026-04-09 |
| `epm-runbook-autopilot-v01.md` | `runbook` | epm | DONE | 2026-04-09 |
| `epm-config-intune-v01.md` | `config` | epm | DONE | 2026-04-09 |
| `epm-config-profile-vpn-v01.md` | `config` | epm | DONE | 2026-04-09 |
| `epm-config-profile-onedrive-v01.md` | `config` | epm | DONE | 2026-04-09 |
| `epm-analysis-mgr-comparison-v01.md` | `analysis` | epm | DONE | 2026-03-26 |
| `epm-asbuilt-devices-v01.md` | `asbuilt` | epm | DONE | 2026-04-20 |
| `epm-ref-script-devicehash-v01.md` | `ref` | epm | DONE | 2026-03-26 |
| `m365-design-tenant-v01.md` | `design` | m365 | DONE | 2026-03-31 |
| `m365-runbook-bittitan-mailbox-user-v01.md` | `runbook` | m365 | DONE | 2026-04-09 |
| `m365-runbook-bittitan-mailbox-shared-v02.md` | `runbook` | m365 | DONE | 2026-04-09 |
| `m365-runbook-bittitan-onedrive-prestage-v02.md` | `runbook` | m365 | DONE | 2026-04-09 |
| `m365-runbook-bittitan-sharepoint-prestage-v02.md` | `runbook` | m365 | DONE | 2026-04-09 |
| `m365-summary-s02-v01.md` | `summary` | m365 | DONE | 2026-03-26 |
| `m365-ref-crosstenant-migration-v01.md` | `ref` | m365 | DONE | 2026-03-26 |
| `m365-ref-smsmfa-script-v01.md` | `ref` | m365 | DONE | 2026-03-26 |
| `m365-testplan-migration-v01.md` | `testplan` | m365 | DONE | 2026-03-26 |
| `m365-testcases-migration-v01.md` | `testcases` | m365 | DONE | 2026-04-09 |
| `m365-validation-migration-v01.md` | `validation` | m365 | DONE | 2026-04-09 |
| `m365-acceptance-migration-v01.md` | `acceptance` | m365 | DONE | 2026-04-09 |
| `m365-asbuilt-tenant-v01.md` | `asbuilt` | m365 | DONE  | 2026-04-17 |
| `m365-sop-tenant-management-v01.md` | `sop` | m365 | DONE | 2026-04-09 |
| `m365-runbook-cutover-v01.md` | `runbook` | m365 | DONE | 2026-04-09 |
| `_summary-golive-support-v01.md` | `summary` | prj | DONE | 2026-04-02 |
| `prj-ref-observations-v01.md` | `ref` | prj | DONE | 2026-04-08 |
| `azr-asbuilt-infrastructure-v01.md` | `asbuilt` | az | DONE | 2026-04-10 |
| `azr-asbuilt-universalprint-v01.md` | `asbuilt` | az | DRAFT | 2026-04-10 |
| `azr-acceptance-migration-v01.md` | `acceptance` | az | WIP | 2026-03-26 |
| `azr-validation-migration-v01.md` | `validation` | az | WIP | 2026-03-26 |
| `azr-sop-infrastructure-v01.md` | `sop` | az | DONE | 2026-03-26 |

---

## Last Updated

Date: 2026-04-20
Session: EPM Session -- EPM device migration as-built authored (epm-asbuilt-devices-v01.md, v01 DONE); epm asbuilt status updated from N/A to DONE; index.md updated; m365-asbuilt-tenant-v01.md §6.3 and related docs updated with actual filename

Previous session (2026-04-17): M365 Session -- M365 tenant as-built authored (m365-asbuilt-tenant-v01.md, v1.2 DONE); accuracy-reviewed against source CSVs, validation record, runbook, and design doc; Copy-DstSharedMailboxContent.ps1 authored (superseded by BitTitan); m365 asbuilt status updated to DONE

Previous session (2026-04-13): Azure Session -- Universal Print as-built (azr-asbuilt-universalprint-v01); Azure infrastructure as-built updated; Azure Files how-to authored (src/how-to/); Intune bulk export script authored (Get-DstIntuneProfiles.ps1, 11 categories); discovery gap analysis: share name discrepancy (acct not data), orphaned RBAC, 3 undocumented access groups identified

Previous session (2026-04-09): M365 + EPM Session -- post go-live as-built close-out: 9 M365 high-effort docs updated with post go-live actuals (M1-M7); 7 EPM docs updated; src/input/ and src/output/ deleted; device hash CSVs moved to endpoint-mgmt/input/Done/

Previous session (2026-04-09 earlier): prj -- session log split (delivery vs management); renamed to _session.md; prj-ref-observations-v01.md added.

Previous session (2026-04-02): Day 2 post go-live -- [Source Tenant] source-tenant cleanup: 59 migrated users disabled; GAL hide and SMTP forwarding set via on-premises AD PowerShell; user mailboxes, OneDrive, shared mailboxes, Autopilot rollout all confirmed complete.

Previous: 2026-03-31 -- Go-live day (final) -- DNS cutover complete; all UPNs updated to @[client-domain]; SharePoint migration complete; pilot Autopilot enrolment complete; epm-runbook-autopilot, epm-config-intune, m365-design-tenant revised for go-live state (commit e19c019)
