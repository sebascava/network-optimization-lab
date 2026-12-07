---
description: F2 - Checking engine, practice screen, solvers with traces, seeded generators, practice hub
---

# F2 · Practice

Read first: `docs/SPEC.md` 4.5 and 4.6, `docs/PROBLEM_CATALOG.md`, `docs/ARCHITECTURE.md` 3.

1. `NetLab.Checking.check(answer_spec, input)` for `number`, `choice`, `multi_choice`, `sequence`,
   `set`, `table`, `matrix`; `self_check` returns the rubric. Normalisation: trim, case-insensitive
   tokens, `∞`/`inf`, `{a,b}` set cells, undirected pair tokens. Return the first wrong row/cell.
   Unit tests for every kind.
2. Answer input components for every kind (table input: fixed columns, add/remove rows, keyboard
   friendly; set and sequence inputs: token entry).
3. `PracticeLive` for static exercises: parts, hints (max 3, usage recorded), stopwatch, check,
   two-layer solution, why-question with free text and self-assessment, rubric checklist.
   Route: `/topics/:slug/practice/:exercise_id`.
4. Solvers (pure Elixir, with traces) in the order of the catalog. Start with
   `NetLab.Solvers.ShortestPath` (`dijkstra/3`, `bidirectional/4`, `astar/4`). Tie rules as options.
   ExUnit tests: hand-checked cases (the pilot exercises) + property tests against brute force
   (all simple paths) on random small graphs.
5. Generators: `generate(params, seed)` returning an instance plus statement placeholders;
   deterministic by seed (`:rand.seed(:exsss, seed)`); ensure connectivity / feasibility.
   Route: `/topics/:slug/practice/gen/:generator_id?seed=…`; "new instance" button.
6. Test: every static exercise with `verify` equals its solver result.
7. `PracticeHubLive` with filters (topic, level, type, status).

Acceptance: `docs/ROADMAP.md` F2. Then run the `audit-phase F2` workflow with the phase auditor subagent.
