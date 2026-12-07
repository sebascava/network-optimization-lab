# Roadmap

Each phase ends with an audit by an Antigravity auditor subagent (workflow `audit-phase F<n>`) against the acceptance
criteria below. A phase is done only when all criteria pass. The Antigravity workflow for each
phase is in `.agents/workflows/`.

## F0 · Scaffold

Workflow: `f0-scaffold.md`

- Phoenix project generated (`--no-ecto --no-mailer`), moved into the repo root without
  overwriting `README.md`, `AGENTS.md`, `docs/`, `content/`, `scripts/`.
- Phoenix's generated `AGENTS.md` saved as `.agents/rules/phoenix-guidelines.md`.
- Phoenix's `.gitignore` appended to the existing one (which already ignores
  `scripts/forbidden_terms.local.txt`, `priv/static/notebooks/`, Python caches).
- `.tool-versions` with the Elixir and Erlang versions in use.
- Dependencies: `yaml_elixir`, Markdown library; JS: `katex`.
- Gettext with `en` and `es`; language switch works on a placeholder page; `?lang=` respected.
- `NetLab.Content.Loader` loads `content/topics/index.yml` and the pilot topic; a test asserts it.
- KaTeX hook renders a test formula.
- GitHub Actions `elixir.yml` (format, compile `--warnings-as-errors`, test).
- **Acceptance**: `mix test` green; `python scripts/validate_content.py` green; home page lists all
  topics from `index.yml` in both languages; a formula renders.

## F1 · Theory and notation

Workflow: `f1-theory.md`

- Topic page with Essentials, Theory (Markdown + LaTeX, table of contents), Algorithms,
  Notation table, Worked examples (step reveal with graph highlighting), Flashcards (basic flip).
- Server-side SVG graph component (vertices, edges, weights, arcs, highlights, text alternative).
- Matrix/table component (∞ shown as ∞).
- Notation drills (3 kinds, SPEC 4.3).
- Visual design system defined and applied (designer subagent).
- **Acceptance**: the pilot topic is fully browsable in EN and ES; every formula renders; the worked
  example can be stepped through; keyboard navigation works; no hard-coded content.

## F2 · Practice

Workflow: `f2-practice.md`

- `NetLab.Checking` for all answer kinds (SPEC 4.5), with unit tests.
- Practice screen for static exercises: parts, hints, stopwatch, two-layer solution, why-question
  with self-assessment, rubric for `self_check`.
- Solvers with traces and ExUnit tests (property tests vs brute force), in the order of
  `PROBLEM_CATALOG.md`: shortest paths first, then MST, transportation, max flow, Euler/postman,
  set covering, TSP bounds.
- Generators with seed in the URL; "new instance" button.
- Test that every static exercise with `verify` matches its solver.
- Practice hub with filters.
- **Acceptance**: pilot exercises solvable and checked correctly (including wrong-answer feedback
  that points to the first wrong row/cell); 50 random seeds per generator produce valid,
  solvable instances; `verify` test green.

## F3 · Progress and review

Workflow: `f3-progress.md`

- Progress hook (localStorage `nol:progress:v1`), events wired into practice, drills, flashcards.
- Progress page: per topic, time versus expected, notation mastery; export/import/reset.
- Leitner scheduling for flashcards and notation.
- "Weak spots first" ordering in the practice hub; "continue where you left off" on Home.
- **Acceptance**: progress survives reload; export → reset → import restores the same state; a
  corrupted or old-version document is migrated or reset with a message, never crashes.

## F4 · Exam simulation

Workflow: `f4-exam.md`

- Configuration, global countdown, per-problem budget, no hints/solutions while running.
- Mixed static (level 2) and generated problems across ready topics.
- Review screen and exam history.
- **Acceptance**: a 10-problem, 60-minute simulation can be completed and reviewed; time-up ends the
  exam and saves partial results; history visible on the Progress page.

## F5 · Code Lab

Workflow: `f5-code-lab.md`

- Pyodide in a Web Worker; CodeMirror editor; run, test, reset, show solution; time limit.
- Worked example block runnable; Matplotlib output as image.
- `scripts/build_notebooks.py` integrated into the build; notebook download per exercise.
- Code Lab hub and topic links; Code Lab progress.
- **Acceptance**: the pilot exercise runs in Chrome, Firefox and Edge; starter fails and solution
  passes inside the browser exactly as in `run_code_lab_tests.py`; an infinite loop is stopped by
  the time limit; the UI stays responsive while code runs.

## F6 · Publication

Workflow: `f6-publish.md`

- Final README with screenshots; repository `sebascava/network-optimization-lab`.
- Release and Dockerfile (`mix phx.gen.release --docker`); run instructions with Docker.
- Decide hosting (container host) or keep local + Docker only.
- Final neutrality scan of the whole history (`git log -p` searched with the forbidden-terms lists).
- **Acceptance**: a fresh clone runs with `mix setup && mix phx.server` and with Docker; audit report
  with no open critical issue.

## Continuous: weekly content

From F0 on, new topics arrive weekly (`docs/WEEKLY_UPDATE.md`). Content work does not wait for
the phases: a topic can be `ready` in `content/` before its generators exist; exercises without
generators are still usable as static exercises.
