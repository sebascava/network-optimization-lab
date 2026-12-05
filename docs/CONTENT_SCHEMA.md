# Content schema

All learning content lives in `content/`. The app never hard-codes content. Machine-readable
schemas are in `content/schema/`; `scripts/validate_content.py` checks every file against them
and applies the extra rules listed at the end of this document.

## 1. Layout

```
content/
  topics/
    index.yml                     # all topics in order, with status (ready / coming_soon)
    04-shortest-paths/
      topic.yml                   # essentials, notation, algorithms, worked examples, exercises,
                                  # generators, flashcards, mistakes
      theory.en.md                # theory text, English
      theory.es.md                # theory text, Spanish
  code/
    04-shortest-paths/
      dijkstra-from-scratch/
        exercise.yml              # statement, worked example, task, hints
        starter.py                # code with gaps, given to the user
        solution.py               # reference solution
        tests.py                  # tests run against the user's code
  schema/                         # JSON Schemas
  _templates/                     # empty templates to copy for new content
```

Folder prefix `NN-` sets the order on disk only; the `order` field is authoritative.

## 2. Localised text (`L`)

Every user-visible field is a map with `en` (required) and `es` (expected):

```yaml
title:
  en: Shortest paths
  es: Caminos más cortos
```

Text fields may contain Markdown (bold, lists, tables) and LaTeX. Use YAML block scalars (`|`)
for multi-line text; inside them LaTeX backslashes need no escaping.

## 3. `index.yml`

```yaml
topics:
  - slug: shortest-paths
    order: 4
    status: ready
    title: { en: Shortest paths, es: Caminos más cortos }
```

## 4. `topic.yml`

| Field | Type | Meaning |
|---|---|---|
| `slug`, `order`, `status` | string, int, enum | Must match `index.yml` |
| `title`, `summary` | L | Name and one-paragraph summary |
| `prerequisites` | [slug] | Topics to know first |
| `essentials` | [L] | The half-page "what you need to solve exercises"; shown first |
| `notation` | [notation item] | Symbol table and drill source |
| `algorithms` | [algorithm] | Step lists with stop rule and pitfalls |
| `worked_examples` | [worked example] | Step-by-step solved examples |
| `exercises` | [exercise] | Static exercises with fixed data |
| `generators` | [generator] | Exercise templates with random instances |
| `flashcards` | [flashcard] | Front/back cards |
| `mistakes` | [L] | Typical mistakes |

### 4.1 Notation item

```yaml
- id: label-d
  symbol: 'd(i)'                         # LaTeX, no delimiters
  read: { en: "d of i", es: "d de i" }
  meaning: { en: "...", es: "..." }
  example: { en: "$d(4) = 12$ ...", es: "..." }
  distractors: ['d_i(s)', 'p(i)']        # near misses for the 'meaning to symbol' drill
```

### 4.2 Algorithm

```yaml
- id: dijkstra
  name: { en: Dijkstra's algorithm, es: Algoritmo de Dijkstra }
  input: { en: ..., es: ... }
  steps: [ { en: ..., es: ... }, ... ]
  stop: { en: ..., es: ... }
  pitfalls: [ { en: ..., es: ... } ]
```

### 4.3 Instance (used by exercises and worked examples)

Graph:

```yaml
instance:
  kind: graph
  graph:
    directed: false
    vertices: [ { id: "1", x: 0, y: 0 }, { id: "2", x: 2, y: 1 } ]   # x, y optional (layout)
    edges:    [ { u: "1", v: "2", w: 7 } ]                           # flows: l, c, x instead of / besides w
```

Matrix or table (cost matrices, transport tableaux, 0-1 matrices):

```yaml
instance:
  kind: matrix
  rows: ["1", "2", "3"]
  cols: ["4", "5", "6", "7"]
  cells: [[19, 30, 50, 12], [70, 30, 40, 60], [40, 10, 60, 20]]      # null = no entry, "inf" = ∞
  caption: { en: Cost per unit, es: Costo por unidad }
```

### 4.4 Exercise

```yaml
- id: ex-courier-dijkstra
  type: trace                 # formulation | trace | compute | concept
  level: 1                    # 1 basic | 2 exam level | 3 challenge
  minutes: 6
  title: L
  statement: L                # self-contained: all data, units, the exact question
  instance: { ... }           # optional, drawn by the app
  rules: L                    # tie-breaking and conventions that make the answer unique
  parts:
    - id: a
      prompt: L               # includes the required answer format
      answer: { kind: ..., ... }
      hints: [L, L, L]        # optional: understand, structure, nudge
      solution:
        key: L                # "Answer and key idea", 2 to 3 lines
        full: L               # "Full working", every step
  why:
    prompt: L                 # mandatory reasoning question
    answer: L
  verify:                     # optional, checked by tests against the Elixir solver
    solver: dijkstra
    args: { source: "1", target: "4" }
    parts: [a, b]
```

### 4.5 Answer kinds

| `kind` | `value` | Extra fields |
|---|---|---|
| `number` | number | `tolerance` (default 0) |
| `choice` | index (0-based) | `options` |
| `multi_choice` | list of indices | `options` |
| `sequence` | list of tokens, e.g. `["1","3","2","4"]` | `accept_reversed` |
| `set` | list of tokens, e.g. `["(1,3)","(2,4)"]` | `undirected_pairs` |
| `table` | list of rows (lists of cells) | `columns`, `column_types` (`number`, `token`, `set`) |
| `matrix` | list of rows | — |
| `self_check` | — | `rubric` (list of L) |

Cell conventions in `table` and `matrix`: infinity is `"inf"` (shown as ∞), an empty or
unchanged cell is `"-"`, a set cell is written `"{2,3}"` and compared as a set (`"{}"` for ∅).

### 4.6 Generator

A generator turns `params` + `seed` into an instance; the named solver produces the answers.

```yaml
- id: gen-dijkstra-trace
  generator: dijkstra_trace           # see PROBLEM_CATALOG.md
  type: trace
  level: 2
  minutes: 8
  title: L
  params: { vertices: [5, 6], directed: random, weights: [1, 9], density: 0.5 }
  statement: L                         # template with {{source}}, {{target}} …
  rules: L
  parts:
    - id: a
      prompt: L
      answer_from: trace
      kind: table
      columns: [i, R, S]
      column_types: [token, set, set]
  why: { prompt: L, answer: L }
```

### 4.7 Worked example

```yaml
- id: we-dijkstra-five
  title: L
  intro: L
  instance: { ... }
  steps:
    - title: L
      text: L
      highlight: { vertices: ["1"], edges: [["1","2"]] }
  result: L
```

## 5. Theory files

`theory.en.md` and `theory.es.md`: Markdown with `##` sections (one per subtopic) and LaTeX.
Both files must have the same number of `##` sections in the same order (the validator checks it).
No references to slides, lessons, sheets, dates, or people.

## 6. Code Lab exercise

See `docs/CODE_LAB.md` for the design. `exercise.yml` fields: `id`, `topic`, `order`, `level`
(`use` | `complete` | `scale`), `minutes`, `title`, `goal`, `packages`, `worked_example`
(`explanation`, `code`, `expected_output`), `task`, `function` (`name`, `signature`), `hints`,
`explore`, `notebook`. Every exercise has a worked example with an explanation.

## 7. Notation conventions (LaTeX)

The notation follows the conventions of standard network optimization teaching. Use them exactly
so that the user practises the notation that will be written by hand.

| Concept | LaTeX | Rendered |
|---|---|---|
| Sets (uppercase) | `I, J, P, M, V, E` | $I, J, P, M, V, E$ |
| Element, index range | `i \in I` | $i \in I$ |
| Sum with index set below | `\sum_{i \in P} t_{ij}\, x_i` | $\sum_{i \in P} t_{ij}\, x_i$ |
| Double index | `x_{ij}`, `c_{ki}` | $x_{ij}$ |
| Quantifier on a constraint | `\quad \forall j \in M` | $\quad \forall j \in M$ |
| Variable domains | `x_i \in \mathbb{N}`, `y_j \in \{0,1\}`, `x_{ij} \ge 0` | |
| Network | `N = (V, E)`, weighted `N = (V, E, D)` | |
| Undirected edge / arc | `(i, j)` / `[i, j]` | |
| Predecessors, successors | `P(i)`, `\mathrm{Su}(i)` | |
| Degrees | `\deg(i)`, `\deg^-(i)`, `\deg^+(i)` | |
| Edge weight | `d_{ij}` | |
| Dijkstra labels and sets | `d(i)`, `p(i)`, `R`, `S` | |
| Bidirectional sets | `S_F, R_F, S_B, R_B`, backward label `d'(i)` | |
| Transportation | `a_k` (supply), `b_i` (demand), `c_{ki}`, `x_{ki}` | |
| Flows | source `q`, sink `s`, bounds `l_{ij}, u_{ij}`, flow `x_{ij}`, return arc `[s, q]` | |
| Cuts | `(S, \bar S)`, `c(S, \bar S)` | |
| Set covering | `a_{ij}`, `U_i`, `L_j` | |

Models are written as an aligned block:

```latex
$$
\begin{aligned}
\max\ & \sum_{i \in P} p_i\, x_i \\
\text{s.t.}\ & \sum_{i \in P} t_{ij}\, x_i \le c_j && \forall j \in M \\
& x_i \in \mathbb{N} && \forall i \in P
\end{aligned}
$$
```

## 8. Extra validation rules (beyond JSON Schema)

1. Every `L` has `es` (warning if missing, error in CI for `status: ready` topics).
2. `slug`, `order`, `status`, `title` in `topic.yml` match `index.yml`.
3. Ids are unique within a topic (exercises, generators, notation, flashcards, worked examples).
4. Every `ready` topic has `theory.en.md` and `theory.es.md` with the same `##` structure.
5. `$` delimiters are balanced in every text field.
6. `table` answers: every row has as many cells as `columns`; `column_types` has the same length.
7. Graph instances: every edge endpoint is a declared vertex; no duplicate vertex ids.
8. Neutral content: no forbidden terms. Generic terms ("exercise sheet", "lecture", "tutorial",
   "slide", "semester", …) are listed in `scripts/forbidden_terms.txt`. Specific names (institution,
   course, people) are listed in `scripts/forbidden_terms.local.txt`, which is git-ignored so the
   names never enter the repository; the validator reads it when it exists.
9. Code Lab: the four files exist; `function.name` is defined in `starter.py` and `solution.py`.
