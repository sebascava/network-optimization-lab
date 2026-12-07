## Networks as models

A metro map, a road system or a pipeline grid can all be modelled as a **network** $N = (V, E)$: vertices
(stations, crossings, households) and edges (connections). An undirected edge is written $(i, j)$ and can be
used in both directions; a directed **arc** $[i, j]$ goes from $i$ to $j$ (one-way streets). A **weighted**
network $N = (V, E, D)$ attaches a length, time or cost $d_{ij}$ to every edge; weights often satisfy the
**triangle inequality** $d_{ik} \le d_{ij} + d_{jk}$.

## Degrees, walks and components

The **degree** $\deg(i)$ counts the edges at vertex $i$. Every edge has two ends, so

$$
\sum_{i \in V} \deg(i) = 2m ,
$$

and the number of vertices with odd degree is always even. In a directed network, $P(i)$ are the
predecessors and $\mathrm{Su}(i)$ the successors of $i$; $\deg^-(i) = |P(i)|$ and $\deg^+(i) = |\mathrm{Su}(i)|$,
and both sums equal $m$. A **complete** network has an edge between every pair: $m = \tfrac{1}{2} n (n - 1)$.

- A **walk** is a sequence of vertices joined by edges; vertices may repeat.
- A **path** is a walk without repeated vertices.
- A **cycle** is a walk that starts and ends at the same vertex.

A network is **connected** if every pair of vertices is joined by a path; its maximal connected parts are the
**components**. In directed networks, a strong component is connected by directed paths in both directions,
a weak component only when directions are ignored. A **bipartite** network splits its vertices into two groups
with edges only between the groups, for example suppliers and customers.

## Trees and spanning trees

A **tree** is connected and acyclic. For a network with $n$ vertices, any two of the properties
*connected*, *acyclic*, *$n - 1$ edges* imply the third. A forest with $k$ trees has $n - k$ edges; a vertex of
degree 1 is a **leaf**.

A **spanning tree** contains every vertex of the network. Among all spanning trees, a **minimum spanning tree
(MST)** has the smallest total weight. It answers questions such as: which cables or pipes connect all
households to a plant at minimum investment?

## Kruskal and Prim

**Kruskal** sorts all edges by weight and adds them one by one, skipping every edge that would close a cycle,
until $n - 1$ edges are chosen. During the algorithm the chosen edges form a forest whose trees merge.

**Prim** grows a single tree. It starts from a vertex (or the cheapest edge) and repeatedly adds the cheapest
edge that connects a tree vertex with a vertex outside the tree, until all vertices are reached. The weights in
Prim's order need not be increasing, because an edge only becomes a candidate once one of its ends is in the tree.

Both are greedy and both are exact. The reason is the **cut property**: for any split of the vertices into two
groups, the cheapest edge crossing between them belongs to some MST. If all weights are distinct, the MST is
unique; with ties there may be several MSTs, all with the same weight, and all of them are optimal.
