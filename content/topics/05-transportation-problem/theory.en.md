## The transportation problem

A homogeneous good (cars, gravel, pallets, bikes) is available at suppliers $k \in S$ in amounts $a_k$ and
needed by demanders $i \in T$ in amounts $b_i$. Sending one unit from $k$ to $i$ costs $c_{ki}$. The network is
bipartite: arcs only go from suppliers to demanders. Decide the amounts $x_{ki} \ge 0$:

$$
\begin{aligned}
\min\ & \sum_{k \in S} \sum_{i \in T} c_{ki}\, x_{ki} \\
\text{s.t.}\ & \sum_{i \in T} x_{ki} = a_k && \forall k \in S \qquad \text{(supply)} \\
& \sum_{k \in S} x_{ki} = b_i && \forall i \in T \qquad \text{(demand)} \\
& x_{ki} \ge 0 && \forall k \in S,\ i \in T
\end{aligned}
$$

The model has $|S| \cdot |T|$ variables and $|S| + |T|$ equations. Because of its special structure (the
constraint matrix is totally unimodular), the LP has integer optimal solutions whenever all $a_k$ and $b_i$ are integers.

## The balance condition

Adding all supply equations and all demand equations counts the same variables twice, so the model is feasible
only if

$$
\sum_{k \in S} a_k = \sum_{i \in T} b_i .
$$

If supply exceeds demand, either write the supply constraints as $\le$, or add an artificial demander whose demand
is the difference and whose arcs cost 0. With excess demand, add an artificial supplier in the same way. The
**assignment problem** is the special case $a_k = b_i = 1$ with binary variables.

## Construction heuristics

Both heuristics repeat the same **construction step**: choose an open cell $(k, i)$, set
$x_{ki} := \min\{a_k, b_i\}$ with the *remaining* quantities, subtract it from both, and block every row or column
whose remaining quantity becomes 0. Every step blocks at least one row or column, so at most $|S| + |T| - 1$ cells
become positive; fewer if a row and a column are blocked together before the last step.

**Method of increasing costs.** Always choose the cheapest open cell (ties: smallest supplier, then smallest demander).
It is simple and myopic: cheap cells early can force expensive cells at the end.

**Vogel's approximation method.** For every open row and column compute the **regret**, the difference between the
second smallest and the smallest open cost. Choose the row or column with the largest regret and fill its cheapest
open cell; recompute all regrets after every step. A large regret means that losing the cheapest cell would be
expensive, so such rows and columns are served first. With a single open cell left in a row or column, the regret is
undefined and the remaining allocation is forced.

## Upper bounds and improvement

Each heuristic returns a feasible plan, so its cost is an **upper bound** on the optimal cost. Neither heuristic is
guaranteed to beat the other, although Vogel is often better. To prove optimality, or to improve a plan, one uses
cycle-based improvement methods (stepping-stone, MODI) or simply solves the LP with a solver.
