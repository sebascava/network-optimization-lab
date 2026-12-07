## The optimization approach

Planning problems in logistics and transportation are solved in four steps:

1. **Sketch the problem**: what is decided, what is the goal, which conditions must hold.
2. **Formulate a mathematical model**, usually a linear program (LP) or a mixed-integer program (MIP),
   often on a network.
3. **Choose a solution method**: exact (guaranteed optimal) or heuristic (good but not guaranteed).
4. **Solve and analyse** the solution; if it is not usable, go back to step 1.

In this course all information is assumed to be known in advance (static, deterministic models).

## From the real problem to the model

| Real problem | Model |
|---|---|
| problem entities (products, cities, machines) | **sets** |
| data (profits, distances, capacities) | **parameters** |
| problem decisions | **decision variables** |
| planning objective | **objective function** |
| condition framework | **constraints** |

A **parameter** has a known value; a **variable** has an unknown value but a known **domain**. Only variables
need a domain: binary $\{0,1\}$ for yes/no decisions, integer $\mathbb{N}$ for counts, continuous
$\mathbb{R}_{\ge 0}$ for quantities. A quantity that links two entities gets two indices, for example
$x_{ij}$ for the amount sent from $i$ to $j$.

Describe every constraint **in words first**, then translate it. Finally, test the model on a tiny example:
write out each constraint with numbers and check that it does what the words say.

## Explicit and implicit form

The **explicit form** writes the numbers directly:

$$
\max\ 25 x_1 + 15 x_2 \quad \text{s.t.}\quad 3 x_1 + x_2 \le 21,\ \ x_1 + 2 x_2 \le 12,\ \ x_1, x_2 \in \mathbb{N}.
$$

The **implicit form** uses sets and parameters, so the same model works for any data:

$$
\begin{aligned}
\max\ & \sum_{i \in P} p_i\, x_i \\
\text{s.t.}\ & \sum_{i \in P} t_{ij}\, x_i \le c_j && \forall j \in M \\
& x_i \in \mathbb{N} && \forall i \in P
\end{aligned}
$$

In the implicit form every set, parameter and variable must be defined, because the symbols are the only
carriers of meaning. Realistic problems need it: a constraint "for all $j \in M$" stands for hundreds of
written constraints.

## Standard patterns

| Pattern | Formula | Meaning |
|---|---|---|
| Capacity | $\sum_{i} a_{ij} x_i \le c_j \ \forall j$ | use of each resource within its limit |
| At most $k$ | $\sum_{j} y_j \le k$ | choose at most $k$ options |
| Assignment | $\sum_{j} x_{ij} = 1 \ \forall i$ | every customer to exactly one site |
| Linking | $x_{ij} \le y_j \ \forall i, j$ | assign only to an open site |
| Dependency | $y_B \le y_A$ | B only if A |
| Mutual exclusion | $y_A + y_B \le 1$ | not both |

A model is always a trade-off: the simpler it is, the less realistic; the more realistic, the harder to
solve. A model that ignores geography, customer behaviour or capacities can produce a solution that is optimal
on paper but unusable in practice.
