---
description: Review code changed since the last audit, or a given path or phase
argument-hint: "[path | F<n> | since <git-ref>]"
---

Audit the code: $ARGUMENTS (default: changes since the last commit tagged `audit-*`, or the last 20 commits).

Follow `docs/AUDIT_CHECKLIST.md` section B.

1. Run `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test`.
2. Read the diff; check the hard rules in `AGENTS.md`, solver/generator/checking contracts in
   `docs/ARCHITECTURE.md` and `docs/PROBLEM_CATALOG.md`, security, i18n, accessibility.
3. Fix clear defects with tests in small commits (`fix: ...`). Do not change visual design;
   report design issues.
4. Finish with findings ranked critical / major / minor, fixes made, open issues. Then tag the
   commit: `git tag audit-<yyyy-mm-dd>`.
