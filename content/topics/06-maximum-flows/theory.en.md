## The maximum flow problem

How many trains per day can run from one city to another, how much water can a pipe system deliver, how many
people per minute can leave an area? All are **maximum flow** problems: a directed network $G = (V, E)$ with a
source $q$ and a sink $s$, and on every arc $[i, j]$ a lower bound $l_{ij}$ and an upper bound (capacity)
$u_{ij}$. Lower bounds model minimum service levels or contracts; often they are 0.

The decision is the flow $x_{ij}$ on every arc. Adding an artificial **return arc** $[s, q]$ with bounds
$(0, \infty)$ closes the flow into a circulation:

$$
\begin{aligned}
\max\ & x_{sq} \\
\text{s.t.}\ & \sum_{k \in P(i)} x_{ki} - \sum_{j \in \mathrm{Su}(i)} x_{ij} = 0 && \forall i \in V \\
& l_{ij} \le x_{ij} \le u_{ij} && \forall [i, j] \in E
\end{aligned}
$$

Without the return arc, conservation would hold only at the intermediate vertices and the flow value would have to
be written as the outflow of $q$.

## Semi-paths and augmentation

Suppose a feasible flow is given. A **semi-path** from $q$ to $s$ may use arcs in their direction (**forward**) or
against it (**backward**):

- a forward arc $[i, j]$ can carry $u_{ij} - x_{ij}$ more units;
- a backward arc $[j, i]$ can carry $x_{ji} - l_{ji}$ fewer units.

The augmentation $\varepsilon$ is the smallest of these amounts along the semi-path. Adding $\varepsilon$ on the
forward arcs and subtracting it on the backward arcs keeps conservation and bounds, and raises the flow value by
$\varepsilon$. A backward step reroutes flow that an earlier choice sent in an unfavourable direction.

**Optimality criterion.** A flow is maximal exactly when no flow-augmenting semi-path from $q$ to $s$ exists.

## The labelling algorithm of Ford and Fulkerson

Labels record how a vertex can be reached and by how much the flow could grow on the way:

1. Label $q$ with $(s^+, \infty)$.
2. Scan a labelled vertex $i$. For a forward arc $[i, j]$ with $x_{ij} < u_{ij}$, label $j$ with
   $(i^+, \min\{\varepsilon_i, u_{ij} - x_{ij}\})$. For a backward arc $[j, i]$ with $x_{ji} > l_{ji}$, label $j$ with
   $(i^-, \min\{\varepsilon_i, x_{ji} - l_{ji}\})$.
3. If $s$ is labelled, follow the labels back to $q$, augment by $\varepsilon_s$, erase all labels and restart.
4. If no labelled vertex is left to scan, stop: the flow is maximal.

The scanning order does not change the maximum value, but it changes which semi-paths are found; in an exercise the
order must be fixed to get a unique answer.

## Cuts and duality

A **cut** splits the vertices into $S$ with $q \in S$ and $\bar S$ with $s \in \bar S$. Its capacity is

$$
c(S, \bar S) = \sum_{i \in S,\ j \in \bar S} u_{ij} \; - \sum_{i \in \bar S,\ j \in S} l_{ij} .
$$

Every unit of flow must cross from $S$ to $\bar S$, and flow that must come back (lower bounds of backward arcs) does
not count, so **every flow value is at most every cut capacity** (weak duality). The **max-flow min-cut theorem**
states that the maximum flow equals the minimum cut capacity (strong duality).

When the labelling algorithm stops, the labelled vertices form a minimum cut: all arcs leaving $S$ are full and all
arcs entering $S$ are at their lower bound. The minimum cut shows the bottleneck of the network, which is where an
investment in capacity would pay off.
