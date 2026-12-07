# Audit code

Argument: optional path, phase (`F<n>`) or `since <git-ref>`. Default: changes since the last
commit tagged `audit-*`, or the last 20 commits.

Run this with the **code auditor subagent**, in a fresh context and not the subagent that wrote
the code. Follow `docs/AUDIT_CHECKLIST.md` section B.

1. Run `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test`.
2. Read the diff; check the hard rules in `AGENTS.md`, solver/generator/checking contracts in
   `docs/ARCHITECTURE.md` and `docs/PROBLEM_CATALOG.md`, security, i18n, accessibility.
3. Fix clear defects with tests in small commits (`fix: ...`). Do not change visual design;
   report design issues.
4. Finish with findings ranked critical / major / minor, fixes made, open issues. Then tag the
   commit: `git tag audit-<yyyy-mm-dd>`.
