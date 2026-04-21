# _project-management/ — Document Index

This folder contains all project management and tracking documents for the **[Client] M365 Tenant Separation** project.
None of these files are project output — they support the planning, execution, and delivery process.

Document names follow PMI/PMBOK 7 terminology where a direct equivalent exists.

---

## Documents

### `project_charter.md` — Project Charter
**Written once at engagement initiation. Static.**

The foundational project document. Defines what the project is, why it exists, what it will and
won't deliver, and how success is measured. Covers ~60-70 user separation from [Source Tenant]'s
Microsoft 365 tenancy into a greenfield [Client] cloud-only tenant (go-live 31 March 2026).

Sections: Overview · Objectives · Scope · Deliverables · Timeline · Assumptions · Risks · Success Criteria

---

### `project_log.md` — Project Log (RAID Register)
**Updated whenever a risk, assumption, issue, or dependency changes status.**

RAID tables only — Risks, Assumptions, Issues, and Dependencies with their current status.
Rows are opened, updated, and closed inline as the project evolves. Never deleted.

Use this to understand the current health of the project: what is blocked, what is open,
what is resolved.

*PMI reference: PMBOK 7 uses "Project Log" as the umbrella term for combined registers.*

---

### `_session-log.md` — Session Log
**A new entry is prepended at the end of every working session.**

Detailed chronological diary of all working sessions, newest first. Captures:
- Scripts authored and executed (with execution results)
- Design decisions and the rationale behind them
- Key findings, caveats, and commit hashes
- "Immediate next actions" at each session close

Use this to re-orient at the start of a session, understand how a specific decision was reached,
or trace the history of a particular script or artefact.

---

### `wbs.md` — Work Breakdown Structure
**Updated at the end of every working session.**

A checklist of all 114 tasks required to complete the project, organised across three workstreams:
- **WBS 1 — Azure Infrastructure** (discovery, go-live blockers, security hardening, VM remediation)
- **WBS 2 — M365 Migration** (tenant setup, mailboxes, shared mailboxes, OneDrive, SharePoint, DNS cutover)
- **WBS 3 — Endpoint Management** (Intune baseline, Autopilot hash pipeline, device migration execution)

Tick a checkbox when a task is fully complete. The progress counter at the top shows overall
completion (e.g. `53 / 114 tasks complete`).

*PMI reference: WBS is a core PMBOK artifact. This file extends it with completion tracking,
making it a practical hybrid of WBS + Activity List.*

---

### `decision_log.md` — Decision Log
**Add an entry whenever a significant non-obvious decision is made.**

Records the key design and approach decisions made during this project, including:
- D-001: Autopilot full reset over Manual Disjoin/Rejoin
- D-003: Hard gate — per-user OneDrive validated before device reset
- D-007: BitTitan mailbox auth (OAuth replaces deprecated ApplicationImpersonation)
- D-008: BitTitan OneDrive auth (delegated PKCE, not Entra app registrations)

*PMI reference: Decision Log is a formal artifact introduced in PMBOK 7.*

Essential for re-orienting across sessions and preventing settled choices from being re-litigated.

---

### `requirements.md` — Requirements Register
**Static; updated only if SOW acceptance criteria change.**

42 requirements from SOW Section 5.4 Acceptance Criteria ([Provider], 23 Feb 2026). Organised
across 9 groups (Tenant & Identity, Exchange Online, OneDrive, Teams, SharePoint, ERP
Infrastructure, ERP Connectivity, Azure Files, Cutover, Handover & Sign-Off). Priority,
status, and notes per requirement.

---

### `artefact_index.md` — Artefact Index
**Updated at the end of every working session via `/end-session`.**

One-line reference for every script and vault document in the project, organised by category
(governance docs, design docs, migration procedures, Intune docs, Azure as-built docs,
PowerShell scripts by tenant/purpose, input data).

Use this to quickly locate a script or document without browsing the repo tree.

---

### `next-actions.md` — Next Actions
**Updated at the end of every working session.**

Single-screen daily priorities file. Answers "what do I do right now?" without opening
any other document. Three tiers:
- 🔴 Must Do Now — blocking or time-critical (max 2 items)
- 🟡 Do This Week — important but not immediately blocking (max 2 items)
- ⏳ Waiting / Check When Ready — externally gated; review when trigger fires

Each item has a one-line "why" and a concrete "do" with a pointer to the relevant runbook.

**Open this file first at the start of every session.**

---

## Legacy Reference

### `wako-vault/project-progress.md`
The original chronological project diary (predates `_project-management/`). **Deprecated** — its content
has been migrated to `_session-log.md` (Chronological Event Log) and `artefact_index.md`
(Document Index). Retained read-only for historical reference.

---

## How These Documents Work Together

```
project_charter.md    -> Defines the destination (what done looks like)
        |
        v
     wbs.md            -> Defines every step to get there (114-task checklist)
        |
        v
project_log.md         -> Tracks current health (RAID: risks, issues, blockers)
        |
        v
_session-log.md         -> Tracks what happened and how (detailed session diary)
        |
        v
decision_log.md        -> Records why the path changed or choices were made
        |
        v
artefact_index.md      -> One-line reference for every script and document
        |
        v
next-actions.md        -> What to do right now (updated each session)
```

**Start of a new session:** Open `next-actions.md` first — it gives you the 2–3 most
important actions immediately. For full context, read `_session-log.md` (most recent entry)
and `project_log.md` (open RAID items).

**End of a session:** Run `/end-session` — it writes a detailed entry to `_session-log.md`,
updates RAID rows in `project_log.md`, ticks completed tasks in `wbs.md`, adds new decisions
to `decision_log.md`, and updates `artefact_index.md`.
