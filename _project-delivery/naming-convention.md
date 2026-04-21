# _project-delivery Naming Convention

## Pattern

```
{wbs}-{doctype}-{topic}-v{N}.md
```

All segments lowercase, hyphen-separated. All four parts required.

---

## WBS Workstream Codes

<!-- Adapt these codes for each new project -->

| Code   | Workstream |
|--------|------------|
| `m365` | M365 Tenant Setup & Email Migration |
| `epm`  | Endpoint / Device Migration |
| `az`   | Azure Infrastructure |
| `prj`  | Project-level / cross-workstream |

---

## Doctype Tokens

| Token        | Full name                  | When to use |
|--------------|----------------------------|-------------|
| `design`     | Solution design            | Active working design; iterate version on each revision |
| `testplan`   | Test plan                  | What will be tested and how; created when build begins |
| `testcases`  | Test cases                 | Specific test scenarios; added as design stabilises |
| `runbook`    | Deployment runbook         | Step-by-step operator procedure for a specific activity |
| `config`     | Configuration guide        | Named component settings, values, rationale |
| `sop`        | Standard operating procedure | Post-go-live steady-state procedures for support handover |
| `acceptance` | Acceptance criteria        | Client-facing criteria linked to requirements register |
| `validation` | Technical validation result | Evidence of execution: outputs, pass/fail, screenshots |
| `asbuilt`    | As-built record            | Configuration as actually deployed (optional retained type) |
| `tracker`    | Progress tracker           | Phase-based task checklist (optional retained type) |
| `summary`    | Design summary             | Quick-reference companion to a design doc |
| `ref`        | Reference document         | External reference or converted source doc |
| `analysis`   | Options analysis           | Trade-off comparison or decision analysis |

---

## Versioning Rules

- Version suffix always present: `-v01`, `-v02`, ..., `-v11`, etc.
- Increment `vN` on each substantive revision of an active document.
- Before saving a new version, move the superseded file to `_archive/`.
- Session-scoped logs and summaries use a session prefix: `-s02-v01`
  (session number `s0N` + version within that session `vN`).
- Never use `-FINAL`, `-NEW`, or `-v2-FINAL` in filenames.

---

## Examples

| Filename                              | WBS   | Doctype    | Topic               | Version |
|---------------------------------------|-------|------------|---------------------|---------|
| `epm-design-autopilot-v01.md`         | `epm` | `design`   | autopilot           | v01     |
| `epm-testplan-autopilot-v01.md`       | `epm` | `testplan` | autopilot           | v01     |
| `epm-runbook-device-reset-v01.md`     | `epm` | `runbook`  | device-reset        | v01     |
| `epm-config-intune-policies-v01.md`   | `epm` | `config`   | intune-policies     | v01     |
| `epm-validation-autopilot-v01.md`     | `epm` | `validation` | autopilot         | v01     |
| `m365-design-tenant-v11.md`           | `m365`| `design`   | tenant              | v11     |
| `m365-runbook-bittitan-mailbox-v01.md`| `m365`| `runbook`  | bittitan-mailbox    | v01     |
| `m365-sop-mailbox-management-v01.md`  | `m365`| `sop`      | mailbox-management  | v01     |
| `prj-acceptance-sow-criteria-v01.md`  | `prj` | `acceptance`| sow-criteria       | v01     |
