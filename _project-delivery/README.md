# _project-delivery/ — Document Index

This folder holds all delivery artefacts for the project — designs, runbooks,
test plans, configuration guides, SOPs, acceptance criteria, and validation results.
Files are organised in a flat structure; workstream and document type are encoded
in every filename following the pattern `{wbs}-{doctype}-{topic}-v{N}.md`.

See `naming-convention.md` for the full reference on WBS codes, doctype tokens,
and versioning rules.

---

## Documents

### `naming-convention.md` — Naming Convention Reference
**Written at project kickoff. Updated only if WBS codes or doctype tokens change.**

Defines the `{wbs}-{doctype}-{topic}-v{N}.md` pattern and lists all valid
workstream codes (`m365`, `epm`, `az`, `prj`) and doctype tokens (`design`,
`testplan`, `testcases`, `runbook`, `config`, `sop`, `acceptance`, `validation`,
and optional retained types). Includes versioning rules and worked examples.

Use this when naming a new document or checking whether an existing filename is correct.

---

### `_delivery-status.md` — Delivery Status
**Updated at the close of every session by `/end-delivery`.**

A status grid showing the current state of each document type across all workstreams
(rows = doctypes, columns = workstreams). Also contains a flat document register
listing every active delivery file with its status and last-updated date.

Use this to get an at-a-glance view of what is in-flight, what is complete, and
what has not been started. Read this first when picking up a delivery session.

---

### `_delivery-log.md` — Delivery Log
**A new entry is prepended at the end of every working session by `/end-delivery`.**

Session-by-session record of what was built, configured, and tested. Each entry
captures: named objects created or changed, test/validation results, documents
updated, and acceptance items progressed. Newest entries first.

Companion to `_project-management/_session-log.md` — that file covers PM activity
(RAID, decisions, WBS); this file covers delivery activity (artefacts, configs, tests).
Do not mix them: one commit per folder.

---

### `_acceptance-register.md` — Acceptance Register
**Updated by `/end-delivery` whenever a criterion is tested or signed off.**

Master sign-off table for all delivery acceptance criteria. One row per SOW
acceptance criterion, linked to `_project-management/requirements.md` via Req ID.
Columns: criterion, owner, status, validation evidence (link to a `validation` doc),
and sign-off date.

This is the single source of truth for client sign-off status. The summary table
at the bottom shows counts by workstream. Use this to prepare handover and final
acceptance meetings.

---

## Subdirectories

### `_archive/`
Superseded versions of delivery documents. When a document is revised, move the
old version here before saving the new version. Never delete superseded files —
the archive is the audit trail. Files retain their original names in the archive.

### `images/`
Extracted images and screenshots referenced in delivery documents. Name images
with the document slug as a prefix (e.g. `epm-validation-autopilot-screenshot-01.png`).

---

## How These Documents Work Together

```
naming-convention.md   -> Governs how every file in this folder is named

_delivery-status.md     -> At-a-glance state of all delivery work (read first)
        |
        v
[design docs]          -> What we are building (living; versioned)
        |
        v
[testplan + testcases] -> What we intend to test and how
        |
        v
[runbooks + config]    -> How to build and configure it (operator / engineer)
        |
        v
[validation docs]      -> Evidence that it works
        |
        v
_acceptance-register.md -> Client sign-off status (linked to requirements)
        |
        v
[sops]                 -> How to operate it post-handover
        |
        v
_delivery-log.md        -> Running record of what was done each session
```

**Start of session:** Read `_delivery-status.md` — it shows what is in-flight.

**End of session:** Run `/end-delivery` — it updates `_delivery-log.md`,
refreshes `_delivery-status.md`, versions changed docs, records validation
results, and updates `_acceptance-register.md` for any sign-offs.

**Rule:** Never mix `_project-delivery/` and `_project-management/` changes
in one git commit.
