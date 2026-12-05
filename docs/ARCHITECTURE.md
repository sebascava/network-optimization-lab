# Architecture

## 1. Overview

```
content/ (YAML + Markdown)  ──compile time──▶  NetLab.Content (structs in memory)
                                                    │
                     ┌──────────────────────────────┼─────────────────────────────┐
                     ▼                              ▼                             ▼
          NetLab.Generators              NetLab.Solvers                 NetLab.Checking
       (random instances, seeded)   (pure algorithms + traces)    (compare answers, normalise)
                     └───────────────┬──────────────┘                             │
                                     ▼                                            │
                              NetLabWeb LiveViews  ◀──────────────────────────────┘
                                     │
                    JS hooks: KaTeX · Progress (localStorage) · Graph · Editor · Pyodide worker
```

Phoenix is a server: the app always runs as an Elixir process (`mix phx.server` locally, or a
release/Docker image when deployed). There is **no database**.

Why Phoenix LiveView and not a static site: the solvers and generators run in Elixir on the
server, so every algorithmic exercise can produce unlimited new instances with exact,
step-by-step expected answers, without shipping solver code to the browser.

## 2. Project creation (F0)

```
mix phx.new _phx_tmp --app network_optimization_lab --module NetLab --no-ecto --no-mailer
```

Generated into a temporary folder and moved into the repository root, so that the existing
`README.md`, `AGENTS.md` and `docs/` are not overwritten. Phoenix's own generated `AGENTS.md`
(LLM usage rules for Phoenix 1.8) is kept as `.agents/rules/phoenix-guidelines.md`.
See `.agents/workflows/f0-scaffold.md`.

Dependencies to add: `yaml_elixir` (content), `earmark` or `mdex` (Markdown to HTML, must leave
`$...$` untouched for KaTeX), `jason` (already present). JS: `katex`, an editor for the Code Lab
(CodeMirror 6), no other frontend framework required.

## 3. Modules

```
lib/net_lab/
  content.ex                 # public API: topics/0, topic!/1, exercise!/2, code_exercises/1 …
  content/loader.ex          # reads content/ at compile time (@external_resource), validates
  content/{topic,exercise,part,answer,notation_item,flashcard,code_exercise,graph}.ex  # structs
  solvers/
    graph.ex                 # graph struct helpers (from content instance format)
    mst.ex                   # Kruskal, Prim (with trace)
    shortest_path.ex         # Dijkstra, bidirectional Dijkstra, A* (with trace)
    set_cover.ex             # 0-1 matrix, reduction tests (with trace)
    transportation.ex        # increasing costs, Vogel (with trace), balance check
    max_flow.ex              # Ford-Fulkerson labelling with lower bounds (with trace), min cut
    euler.ex                 # degree check, Euler circuit procedure (with trace)
    postman.ex               # Chinese postman: odd vertices, matching by enumeration, tour
    tsp.ex                   # nearest neighbour, 1-tree bound, (later) 2-opt, insertion
    knapsack.ex              # branch and bound (later)
    vrp.ex                   # savings (later)
  generators/                # one module per generator id; generate(params, seed) -> instance
  checking.ex                # check(answer_spec, user_input) -> {:ok | :partial | :wrong, details}
lib/net_lab_web/
  live/home_live.ex
  live/topic_live.ex         # tabs: essentials, theory, notation, algorithms, examples, flashcards
  live/practice_live.ex      # one exercise (static or generated)
  live/practice_hub_live.ex
  live/exam_live.ex
  live/flashcards_live.ex
  live/code_lab_live.ex
  live/progress_live.ex
  components/                # function components: formula, graph_svg, data_table, answer inputs
```

### Solver contract

Every solver returns the result **and** a trace in the format the exercises expect:

```elixir
@spec dijkstra(Graph.t(), source :: term, opts) ::
        %{dist: map, pred: map, path: list | nil, length: number | nil, tree: [{u, v}],
          trace: [%{iteration: pos_integer, chosen: term, d: map, p: map, r: list, s: list}]}
```

Tie-breaking rules are explicit options and follow the rules stated in the exercise
(default: smallest label, then smallest vertex order as listed in the instance). The trace
format must match the `table` answer columns defined in `docs/PROBLEM_CATALOG.md`.

Solvers are tested with ExUnit, including property tests against brute force on small random
instances (e.g. MST weight equals the minimum over all spanning trees for n ≤ 6).

## 4. Content loading

- `NetLab.Content.Loader` reads `content/topics/index.yml` and each topic folder at compile time
  and stores the result in module attributes (`@external_resource` on every file, so `mix`
  recompiles when content changes; in dev, the live reloader watches `content/`).
- Validation happens twice: `scripts/validate_content.py` (JSON Schema, CI and agents) and the
  loader itself (raises a clear compile error naming file and field).
- Static exercise answers can be cross-checked at test time: a test iterates over every static
  exercise whose `verify` field names a solver and asserts the stored answer equals the solver.

## 5. Rendering

- **Formulas**: content keeps LaTeX between `$...$` / `$$...$$`. A `KaTeX` hook runs
  `renderMathInElement` on mount and on every LiveView update of the element
  (`phx-hook="Math"`). Use `output: "htmlAndMathml"` for accessibility.
- **Markdown**: converted to HTML on the server at compile time. The converter must not alter text
  inside math delimiters (escape or pre-extract math before conversion).
- **Graphs**: instances carry vertex coordinates; a function component renders an SVG on the
  server (vertices, edges, weights, arrows for arcs, highlighted elements for traces). No JS graph
  library is needed. If coordinates are missing, use a deterministic circular layout.
- **Tables and matrices**: function components; infinite values shown as `∞`.

## 6. Progress (browser only)

- One localStorage key: `nol:progress:v1`, JSON document:

```json
{
  "version": 1,
  "lang": "es",
  "exercises": { "shortest-paths/ex-courier-dijkstra": { "attempts": 2, "best": 1.0, "last": "2026-12-05", "seconds": 410, "hints": 1, "why": "partly" } },
  "generated": { "shortest-paths/dijkstra_trace": { "attempts": 5, "correct": 4, "seconds": 1820 } },
  "notation": { "shortest-paths/d(i)": { "box": 3, "due": "2026-12-08" } },
  "flashcards": { "shortest-paths/fc-label-final": { "box": 2, "due": "2026-12-06" } },
  "exams": [ { "date": "2026-12-05", "problems": 10, "score": 7.5, "seconds": 3300 } ],
  "code_lab": { "shortest-paths/dijkstra-from-scratch": { "passed": true, "last": "2026-12-05" } },
  "last_visited": "/topics/shortest-paths/practice/ex-courier-dijkstra"
}
```

- A `Progress` JS hook loads the document on connect and pushes it to the LiveView
  (`pushEvent("progress:loaded", doc)`); the LiveView sends updates back with
  `push_event("progress:save", delta)`. The server never stores progress.
- Schema changes bump `version` and include a migration function in the hook.
- Export/import as a `.json` file from the Progress page.

## 7. Internationalisation

- UI: Gettext with `en` and `es` locales; a plug and an `on_mount` hook read `?lang=` or the stored
  choice (default from the browser's `Accept-Language`, fallback `en`).
- Content: every user-visible content field is a map `%{en: ..., es: ...}`; a helper
  `t(field, locale)` returns the requested language or falls back to English with a flag.

## 8. Code Lab

Runs entirely in the browser; see `docs/CODE_LAB.md`. The server only serves the exercise
statement, the starter code and the test file.

## 9. Testing and CI

- ExUnit: solvers, generators (determinism by seed), checking, content loader, LiveView smoke tests.
- Python: `scripts/validate_content.py`, `scripts/run_code_lab_tests.py`.
- GitHub Actions: `.github/workflows/content.yml` (Python checks) exists from the start;
  F0 adds `elixir.yml` (format, compile with warnings as errors, tests).

## 10. Deployment (F6)

`mix phx.gen.release --docker` produces a Dockerfile. Options: run locally with Docker, or deploy
to any host that runs containers. Decided in F6.

## 11. Decisions log

| Decision | Reason |
|---|---|
| No database | Content is versioned files; progress is personal and fits in localStorage |
| YAML + Markdown instead of JSON | LaTeX backslashes need no escaping; long texts stay readable |
| Content loaded at compile time | Fast, simple, validated at build time; content changes are commits |
| Server-side SVG for graphs | No JS dependency; traces can highlight elements easily |
| Pyodide in a Web Worker | No server-side code execution; UI stays responsive |
| SciPy `milp` instead of Gurobi in the browser | Gurobi cannot run in the browser; notebooks export allows Gurobi locally |
