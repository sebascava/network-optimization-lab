# AGENTS.md: rules for every coding agent in this repository

This file is read by Google Antigravity (workspace rules) and imported by `CLAUDE.md`
(Claude Code). Keep it short; details live in `docs/`.

## What this project is

`network-optimization-lab` is a bilingual (English/Spanish) practice web app for network
optimization and transportation models. Practice first, theory second. Phoenix LiveView, no
database. Read `docs/SPEC.md` before any feature work and `docs/ARCHITECTURE.md` before touching
the code structure.

## Source-of-truth documents

| Document | Purpose |
|---|---|
| `docs/SPEC.md` | What the app does: screens, behaviour, acceptance criteria |
| `docs/ARCHITECTURE.md` | Modules, data flow, decisions and their reasons |
| `docs/CONTENT_SCHEMA.md` | Format of `content/` (topics, exercises, Code Lab) |
| `content/schema/*.schema.json` | Machine-readable schema, used by `scripts/validate_content.py` |
| `docs/PROBLEM_CATALOG.md` | Problem types per topic, answer formats, generators, solvers |
| `docs/CODE_LAB.md` | Code Lab design (Pyodide, tests, notebook export) |
| `docs/ROADMAP.md` | Phases F0 to F6 with acceptance criteria |
| `docs/WEEKLY_UPDATE.md` | How new topics are added each week |
| `docs/AUDIT_CHECKLIST.md` | What an audit checks (used by the Antigravity auditor subagents) |

If code and documents disagree, stop and ask, or update the document in the same change and say so.

## Division of work

- **Antigravity does everything**: it builds the app, including **all visual design** (layout,
  colours, typography, components, motion), and it also runs every audit with its own subagents
  (see "Antigravity subagents" below). The documents describe *what* each screen must do, never
  how it looks. The workflows in `.agents/workflows/` describe each phase and each audit
  (`audit-code`, `audit-content`, `audit-phase`).
- **Claude Code is not part of the normal flow.** It audits **only when the user explicitly asks
  for it** (an independent second opinion). Never schedule it, assume it, or tell the user to run
  it as a routine step. See `CLAUDE.md`.
- **New content** (topics, exercises, Code Lab) is produced outside the repo and dropped into
  `content/` as files that follow the schema. Agents validate and integrate it; they do not
  invent course content.

## Hard rules

1. **No database.** No Ecto, no Postgres, no SQLite. Content is read from `content/` at compile
   time; user progress lives in the browser (`localStorage`).
2. **Content is data.** Never hard-code theory, exercises or translations of content into
   templates or modules. Adding a topic must require only new files in `content/`.
3. **Bilingual everywhere.** Every user-visible string exists in English and Spanish: UI strings
   through Gettext (`priv/gettext/{en,es}`), content through `en`/`es` fields. English is the
   source language. Mathematical notation is identical in both languages.
4. **Formulas are LaTeX.** Inline `$...$`, display `$$...$$`, rendered client-side by KaTeX.
   Never write formulas as plain text such as `sum_i x_i`. Follow the notation conventions in
   `docs/CONTENT_SCHEMA.md` section "Notation conventions".
5. **Neutral repository.** No names of universities, courses, modules, lecturers, tutors,
   semesters, lesson or sheet numbers, slide pages, or dates of classes anywhere in the repo
   (code, content, comments, commit messages, docs). Topics are identified by slug and order only.
6. **Original content only.** Do not copy third-party exercise sheets, solutions, slides or
   notebooks into the repo. All exercises use new scenarios and new data.
7. **Every answer is verified.** Static exercise answers must match the Elixir solvers (or a
   Python check in `scripts/`). Code Lab solutions must pass their tests; starters must fail them.
8. **Solvers are pure Elixir.** Algorithms in `lib/net_lab/solvers/` are pure functions with
   ExUnit tests, no external solver binaries.
9. **The Code Lab runs only in the browser** (Pyodide in a Web Worker). The server never
   executes user code.
10. **Determinism.** Generated instances are reproducible from `{generator, params, seed}`.
    The seed is part of the URL so a problem can be shared and revisited.

## Conventions

- Elixir app `:network_optimization_lab`, root module `NetLab`, web module `NetLabWeb`.
- Phoenix generator guidelines live in `.agents/rules/phoenix-guidelines.md` (created in F0).
- Run before declaring a task done:
  `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test`,
  `python scripts/validate_content.py`, `python scripts/run_code_lab_tests.py`.
- Commit messages in English, imperative mood, one logical change per commit.
- Windows is the main development machine: prefer cross-platform commands and paths.

## Antigravity subagents

| Role | Responsibility |
|---|---|
| Elixir engineer | Contexts, solvers, generators, checking, LiveViews |
| Frontend designer | Visual design system, components, responsive layout, accessibility |
| JS integrator | Hooks: KaTeX, localStorage progress, graph rendering, Pyodide worker, editor |
| Test engineer | ExUnit (solvers against brute force on small instances), LiveView tests |
| Content integrator | Loads new `content/` files, runs the validator, reports schema problems |
| Code auditor | Reviews code per `docs/AUDIT_CHECKLIST.md` section B (workflow `audit-code`) |
| Content auditor | Recomputes answers and checks content per section A (workflow `audit-content`) |
| Phase auditor | Verifies the acceptance criteria of a phase per section C (workflow `audit-phase`) |

**Independence rule for auditors:** an auditor subagent must be a different subagent from the one
that wrote the code or content under review, must start from a fresh context, and must solve
exercises from the statement alone before reading the stored answer. Auditors fix clear defects
with tests in small commits, report design issues instead of redesigning, and never mark their
own work as audited.
