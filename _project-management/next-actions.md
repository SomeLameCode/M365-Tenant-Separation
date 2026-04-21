# Next Actions — [Client] Migration

**Updated:** 2026-04-20 (EPM as-built complete. DMARC p=quarantine still overdue. 18-device Phase 2 issue opened.) | **Go-live:** 31 March 2026 (complete)

---

## Project Status: COMPLETE -- Mop-up

All active migration tasks are complete. Remaining items are post-migration hygiene
and close-out documentation.

## Mop-up Checklist

| # | Item | Priority | Notes |
|---|------|----------|-------|
| 1 | **DMARC p=quarantine** | 🔴 OVERDUE (was 2026-04-14) | Update `_dmarc.[client-domain]` at Netregistry to `v=DMARC1; p=quarantine; pct=25; rua=mailto:dmarc-reports@[client-domain]`; then progress per §5.4 of m365-asbuilt-tenant-v01.md; resolve I23 |
| 2 | **Phase 2 Autopilot re-enrolment — 18 devices** | ⏳ Pending engagement | 18 devices enrolled but Autopilot process incomplete; no Intune policies applied; I24 / E-OI-01; [Provider] to own (D-036); requires new engagement scoping with client |
| 3 | **Clean up MigrationWiz app registrations** | 🟡 Do this week | Remove `MigrationWiz - [Source Tenant] Source` from [Source Tenant] tenant and `MigrationWiz - [Client] Destination` from [Client] tenant; migration complete; D-035 |
| 4 | **Mimecast decommission** | 🟡 Coordinate with [Source Tenant] IT | [Source Tenant]-side activity; status not confirmed post go-live; M-OI-01 |

---

> **Note -- password resets:** Use `src/endpoint-mgmt/Set-DstUserPassword-Rest.ps1` for any
> admin password reset. Custom passwords cannot be set (CA policy). Script returns a
> system-generated temp password; user changes it on first logon. See D-031.
