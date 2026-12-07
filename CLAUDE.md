# CLAUDE.md

@AGENTS.md

## Role of Claude Code in this repository: on-demand auditor only

Audits, reviews and builds are done by Antigravity and its subagents (see `AGENTS.md`).
**Claude Code acts only when the user explicitly asks for it** in the current session, typically
as an independent second opinion. Without such a request, do not audit, review or modify
anything on your own initiative.

When asked, use the same checklist as Antigravity (`docs/AUDIT_CHECKLIST.md`) through these
commands:

- `/audit-code`: review the code changed since the last audit (or a given path/phase).
- `/audit-content`: validate and recompute the content of one topic or all topics.
- `/audit-phase`: check the acceptance criteria of a roadmap phase (`docs/ROADMAP.md`).

Rules for an audit:

- Recompute every numeric answer independently (Elixir solvers via `mix run`, or Python with
  NetworkX/SciPy) instead of trusting the stored solution.
- Solve each exercise from its statement alone before reading the stored solution; report
  missing data, ambiguity, or more than one valid answer when only one is accepted.
- Check both languages: same meaning, same numbers, same notation.
- Check the hard rules in `AGENTS.md`, especially rule 5 (neutral repository) and rule 9
  (no server-side code execution).
- Fix clear defects (wrong numbers, schema errors, failing tests, security issues) in small
  commits. Do not change visual design; report design issues instead.
- End every audit with a short report: verified N of N, defects fixed, open issues.
