# Audit checklist

Used by the Antigravity auditor subagents (workflows `audit-code`, `audit-content`,
`audit-phase` in `.agents/workflows/`). Claude Code uses it only when the user asks for it.

Report findings ranked: **critical** (wrong answers, security, data loss, rule violations),
**major** (broken feature, missing translation, failing test), **minor** (style, naming, docs).
End with "verified N of N", defects fixed, open issues.

## A. Content audit (workflow `audit-content <slug|all>`)

1. `python scripts/validate_content.py` passes (no errors; warnings listed).
2. For each exercise: solve it from the statement alone **before** reading the stored answer.
   - All data present (units, directions, tie rules, start values)?
   - Exactly one valid answer for each auto-checked part (or the checker accepts all valid ones)?
   - Answer format stated in the prompt and consistent with the answer kind?
3. Recompute every numeric answer and every trace with code (Elixir solver or Python with
   NetworkX/SciPy). Any mismatch is critical.
4. Why-questions ask for reasoning, not a restatement; the model answer actually explains why.
5. Time estimates plausible (exam level 4 to 10 min).
6. English and Spanish: same meaning, same numbers, same notation; no untranslated fragments.
7. LaTeX: balanced delimiters, renders in KaTeX (no unsupported macros), notation per
   `docs/CONTENT_SCHEMA.md` section 7.
8. Neutrality: no forbidden terms (generic and local lists), no references to lessons, sheets,
   slides, people, institutions, dates.
9. Originality: no exercise reproduces third-party material (same scenario with same data).
10. Code Lab: `python scripts/run_code_lab_tests.py` passes; tests are meaningful (would catch a
    wrong algorithm, e.g. BFS instead of Dijkstra); worked example runs and its explanation
    matches the code; tests run under 2 s each.

## B. Code audit (workflow `audit-code [path|phase]`)

1. `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test` green.
2. No database dependency, no Ecto; content not hard-coded in templates or modules.
3. Solvers: pure functions, documented tie-breaking, trace format matches `PROBLEM_CATALOG.md`,
   tests include brute-force comparison on small instances.
4. Generators: deterministic for a given seed; produce connected/feasible instances; parameters
   validated.
5. Checking: normalisation (whitespace, case, `∞`/`inf`, pair order for undirected edges, set
   cells) tested; partial credit logic tested.
6. LiveViews: no unbounded assigns (use streams for long lists), no blocking work in `mount/3`
   beyond content lookup, URL params validated (generator id, seed, lang).
7. Security: no user code executed on the server; no `String.to_atom/1` on user input; no
   `raw/1` on user input (content HTML is trusted only because it is produced at compile time);
   CSP compatible with KaTeX and the Pyodide CDN.
8. i18n: every UI string through Gettext; both `.po` files complete (`mix gettext.extract --merge`
   leaves no empty `msgstr` in `es`).
9. Accessibility: keyboard reachable controls, focus visible, labels on inputs, KaTeX MathML on,
   graph SVG has a text alternative.
10. Progress hook: versioned, migrations tested, survives corrupted JSON.
11. Code Lab (F5): Web Worker isolation, time limit, worker restart, no network access from user
    code beyond Pyodide package loading.

## C. Phase audit (workflow `audit-phase F<n>`)

Check every acceptance criterion of the phase in `docs/ROADMAP.md`, run the app
(`mix phx.server`) and exercise the feature in both languages. Report per criterion: pass/fail
with evidence.
