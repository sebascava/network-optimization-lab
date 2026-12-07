---
description: Integrate a new topic dropped into content/ (validate, add solvers/generators if needed, test)
---

# Add a topic

Read first: `docs/WEEKLY_UPDATE.md`, `docs/PROBLEM_CATALOG.md` (section of the topic).

1. Run `python scripts/validate_content.py` and `python scripts/run_code_lab_tests.py`. Report
   errors to the author instead of rewriting content.
2. For each `generators[].generator` id that does not exist yet: implement the generator and the
   solver it needs (pure Elixir, traces, tie rules) with ExUnit tests (hand-checked + brute force).
3. For each exercise with `verify`: make sure the solver exists and the `verify` test passes.
   A mismatch means either the content or the solver is wrong: investigate, do not silently change
   the stored answer; report it.
4. If a new answer kind or instance kind is needed, update `docs/CONTENT_SCHEMA.md`, the JSON schema
   and `NetLab.Checking` together.
5. Open the topic in the app in EN and ES and click through every tab and exercise.
6. Commit code (`feat: ...`) separately from content (`content: ...`).

Then run the `audit-content <slug>` workflow with the content auditor subagent.
