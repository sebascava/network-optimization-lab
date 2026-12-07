# Audit content

Argument: a topic slug or `all`.

Run this with the **content auditor subagent**, in a fresh context and not the subagent that
integrated the content. Follow `docs/AUDIT_CHECKLIST.md` section A strictly.

1. Run `python scripts/validate_content.py --strict` and `python scripts/run_code_lab_tests.py`.
2. For every exercise of the topic(s): solve it from the statement alone first, then compare with
   the stored answer. Recompute every number and trace with code (Elixir solvers via `mix run` if
   they exist, otherwise Python with NetworkX/SciPy in a scratch script that you delete afterwards).
3. Check both languages, LaTeX, neutrality, originality, time estimates, why-questions.
4. Fix clear defects in small commits (`content: fix ...`); report anything that needs the author.
5. Finish with: verified N of N, list of fixes, open issues.
