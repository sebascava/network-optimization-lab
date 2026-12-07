# Audit phase

Argument: `F<n>`.

Run this with the **phase auditor subagent**, in a fresh context and not the subagent that built
the phase.

1. Read the phase in `docs/ROADMAP.md` and its workflow in `.agents/workflows/`.
2. Run the code checks (`docs/AUDIT_CHECKLIST.md` B1) and, if content changed, A1.
3. Start the app (`mix phx.server`) and verify every acceptance criterion in English and Spanish.
4. Report each criterion as pass/fail with evidence; list defects ranked critical / major / minor.
5. Fix clear defects in small commits; leave design decisions to the designer subagent.
