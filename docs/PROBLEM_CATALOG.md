# Problem catalog

Problem types per topic, how each is answered and checked, which generator and solver it needs,
and which Code Lab exercises belong to it. This is the bridge between the content and the code:
generators and solvers are implemented from this list.

Level: 1 basic · 2 exam level · 3 challenge. Exam-level problems take 4 to 10 minutes.
Every exercise ends with a "why" question.

Status: ✅ content ready · 🟡 partial · ⏳ coming soon

---

## 1. Modelling fundamentals ⏳

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| Verbal analysis: entities, data, decisions, objective, conditions | `self_check` (rubric) | — |
| Small LP/IP in explicit form (production mix) | `self_check` + optional `number` (optimal value) | `lp_small` (vertex enumeration in 2D) |
| Same model in implicit (indexed) form | `self_check` | — |
| Choose the variable type (binary / integer / continuous) | `choice` | — |

Why-questions: what breaks without a constraint, why integer, explicit vs implicit form.

Code Lab: `python-basics` (variables, lists, dictionaries, loops, functions; worked example
with a small cost table), `lp-with-scipy` (the production mix with `scipy.optimize.linprog`).

## 2. Location planning ⏳

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| Single facility, demand-weighted Euclidean distance: formulation | `self_check` | — |
| Objective value for a given location | `number` | `weber_eval` |
| Uncapacitated facility location (fixed costs + assignment, at most p sites): formulation | `self_check` | — |
| Covering table from distances and radii (`U_i`) | `matrix` (0-1) | `set_cover_matrix` |
| Set covering model | `self_check` | — |
| Matrix reduction (infeasible rows, essential locations, dominating rows, dominated columns) | `sequence` of steps + `set` of remaining rows/columns | `set_cover_reduction` (solver `SetCover.reduce/1` with trace) |
| Minimum number of facilities and which | `number` + `set` | `SetCover.solve/1` (enumeration for n ≤ 12) |

Why-questions: why the assignment constraint, why reduce rows before columns, why a reduced
model can still have several optima, model limitations (geography, soft factors).

Code Lab: `weiszfeld-iteration` (iterative single-facility heuristic), `set-cover-reduction`
(implement the four reduction tests), `facility-location-milp` (`scipy.optimize.milp`).

## 3. Networks and trees ⏳

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| Vertex/edge sets, components, degrees from a drawing | `set`, `number` table | `graph_basics` |
| Walk / path / cycle classification | `multi_choice` | `walk_classify` |
| Complete network? number of edges `n(n−1)/2` | `choice`, `number` | — |
| Directed: in/out-degree, predecessors, successors | `table` | `digraph_basics` |
| All spanning trees of a small graph, minimum one | `number` + `set` | `Mst.all_spanning_trees/1` (n ≤ 5) |
| Kruskal trace | `table` columns `edge, weight, choice` (`take`/`skip`) + `number` | `kruskal_trace` / `Mst.kruskal/2` |
| Prim trace (start vertex given) | `table` columns `step, edge, weight` + `number` | `prim_trace` / `Mst.prim/3` |
| Model from a cost matrix (∞ = no edge), then MST | `set` + `number` | `kruskal_trace` with matrix input |

Why-questions: why the MST need not be unique but is still optimal, why Kruskal skips a
cycle-closing edge, cut property.

Code Lab: `graphs-with-networkx` (build, draw, degrees, attributes), `kruskal-from-scratch`
(union-find fragment), `prim-from-scratch`, `mst-at-scale` (random complete graph with 50 to 500
vertices, compare with `networkx.minimum_spanning_tree`, timing).

## 4. Shortest paths ✅ (pilot topic)

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| Shortest paths from one vertex by inspection | `table` columns `end, path, length` | `ShortestPath.dijkstra/3` |
| Dijkstra trace (stop when target is final, or all vertices) | `table` columns `i, d(...), p(...), R, S` | `dijkstra_trace` / `ShortestPath.dijkstra/3` |
| Path and length read from the trace | `sequence` + `number` | same |
| Bidirectional Dijkstra trace and the final minimisation over `S_F × S_B` | `table` + `number` | `bidijkstra_trace` / `ShortestPath.bidirectional/4` |
| A* with given estimates `h` (admissible or not) | `sequence` of fixed vertices + `number` | `astar_trace` / `ShortestPath.astar/4` |
| Concept: negative weights, negative cycles, stop rule | `choice` + `self_check` | — |

Answer format conventions (stated in each exercise's `rules`): iteration 1 is the iteration that
fixes the source; ties are broken by the smallest label, then the vertex order of the instance;
in the bidirectional search, forward and backward steps alternate starting forward.

Code Lab: `shortest-paths-networkx` (use `nx.dijkstra_path`, `nx.bellman_ford_path`, compare),
`dijkstra-from-scratch` (✅ pilot), `shortest-path-benchmark` (Dijkstra vs bidirectional vs A* on
random graphs with 1,000 vertices, count fixed vertices and time).

## 5. Transportation problem ⏳

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| LP formulation (supply, demand, balance) | `self_check` | — |
| Bipartite graph of the instance | `self_check` | — |
| Method of increasing costs (cheapest cell first) | `matrix` (plan) + `number` (cost) + `sequence` of chosen cells | `transport_increasing` / `Transportation.increasing_costs/1` |
| Vogel's approximation method with regrets per step | `table` (step, row regrets, column regrets, chosen cell, amount) + `matrix` + `number` | `transport_vogel` / `Transportation.vogel/1` |
| Unbalanced instance: dummy supplier/demander | `matrix` + `self_check` | `transport_unbalanced` |
| What two heuristic values say about the optimum | `choice` + `self_check` | `Transportation.optimal/1` (small LP via exact method for checking only) |

Note: tableau orientation (suppliers as rows or columns) must be stated in the exercise.

Code Lab: `transportation-milp` (SciPy `milp`; notebook export with an optional Gurobi cell),
`vogel-from-scratch`, `heuristics-vs-optimum` (random instances, gap statistics).

## 6. Maximum flows ⏳

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| Max-flow LP with return arc and bounds `(l, u)` | `self_check` | — |
| Ford-Fulkerson labelling from a given start flow | `table` (iteration, semi-path, ε, new flow value) + final `number` | `ford_fulkerson_trace` / `MaxFlow.ford_fulkerson/3` |
| Labels of one scan (`(i^+, ε_j)` / `(i^-, ε_j)`) | `table` | same |
| Is a given flow optimal? Find an augmenting semi-path or a cut | `choice` + `set` (cut) + `number` | `MaxFlow.min_cut/2` |
| Minimum cut capacity `Σu − Σl` | `number` + `set` | same |

Rules to state: scanning order (first labelled, first scanned; then vertex order), start flow
given as matrix `X`.

Code Lab: `max-flow-networkx`, `ford-fulkerson-from-scratch` (labelling fragment), `max-flow-at-scale`.

## 7. Eulerian circuits and the Chinese postman problem ⏳

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| Euler circuit / Euler path exists? why | `choice` + `self_check` | `Euler.classify/1` |
| Euler circuit with the smallest-index procedure | `sequence` | `euler_trace` / `Euler.circuit/2` |
| Chinese postman: odd vertices, matchings, added edges, tour, cost | `set` + `number` + `sequence` | `postman_trace` / `Postman.solve/2` (matching by enumeration, ≤ 8 odd vertices) |
| Postman with given distance and predecessor matrices | same | same |
| Matching MIP formulation | `self_check` | — |

Code Lab: `euler-hierholzer`, `chinese-postman` (shortest paths + matching by enumeration +
circuit), `matching-count` (growth of `(2k−1)!!`).

## 8. Travelling salesman problem I: bounds and construction 🟡

| Problem type | Answer kind | Generator / solver |
|---|---|---|
| Minimum 1-tree for a given vertex (MST on the rest + two cheapest edges) | `set` + `number` | `one_tree` / `Tsp.one_tree/2` |
| Best 1-tree bound over all vertices | `table` (vertex, bound) + `number` | same |
| Nearest neighbour tour from a given start | `sequence` + `number` | `nearest_neighbor` / `Tsp.nearest_neighbor/2` |
| Interval for the optimum from lower and upper bounds | `number` × 2 + `self_check` | — |
| Why a 1-tree bound is usually better than an MST bound | `self_check` | — |

Code Lab: `tsp-nearest-neighbor`, `one-tree-bound`, `tsp-brute-force-vs-heuristic`.

## 9. Travelling salesman problem II ⏳

To be defined when the topic is available (expected: formulations with subtour elimination,
improvement heuristics such as 2-opt, insertion heuristics).

## 10. Integer and combinatorial optimization, vehicle routing ⏳

Expected: branch and bound (knapsack), VRP formulations, savings heuristic.
Code Lab planned: `knapsack-branch-and-bound` (bound by LP relaxation, search tree),
`savings-heuristic`.

## 11. Outlook ⏳

Probably no exercises; theory only.

---

## Solver and generator implementation order

Driven by the roadmap (F2): shortest paths (pilot) → MST → transportation → max flow →
Euler/postman → set covering → TSP bounds → later topics.
