## Arc routing versus node routing

Vehicle routing problems come in two families. In **node routing** the customers sit at vertices (parcel delivery,
the travelling salesman problem). In **arc routing** the service happens along the edges: street sweeping, snow
clearing, waste collection, meter reading, road marking. The basic arc routing questions are: can every street be
traversed exactly once in a closed tour, and if not, which streets must be traversed twice so that the tour is as
short as possible?

## Euler graphs

A closed walk that uses every edge exactly once is an **Eulerian circuit**; a graph that has one is an **Euler graph**.

**Theorem.** A connected graph has an Eulerian circuit if and only if every vertex has even degree.

The reason: each visit to a vertex uses one edge to arrive and one to leave, so the edges at every vertex come in pairs.
Conversely, in a connected graph with even degrees a walk can only get stuck at its start, and the remaining edges again
have even degrees, so sub-circuits can be found and joined. A connected graph with exactly two odd vertices has an
**Euler path** that starts at one odd vertex and ends at the other.

Eulerian circuits are not unique, but every one of them uses every edge once, so all have the same cost
$\sum_{(i,j) \in E} c_{ij}$.

## Constructing an Eulerian circuit

1. $Z := (s)$.
2. Let $v$ be the vertex of smallest index in $Z$ that still has an unvisited edge.
3. From $v$, walk over unvisited edges, always to the end vertex of smallest index, until the current vertex has no
   unvisited edge left; this happens at $v$. The walk is a sub-circuit $K$.
4. Replace the first occurrence of $v$ in $Z$ by $K$. Repeat while unvisited edges remain.

The index rules only make the result unique for exercises; any choice produces a valid circuit.

## The Chinese postman problem

If some vertices have odd degree, some edges must be traversed more than once. The **Chinese postman problem** asks for
the shortest closed tour that traverses every edge at least once:

1. $V_u$ := the vertices of odd degree (their number is even by the handshake lemma).
2. Compute the shortest-path distances $d_{ij}$ between all pairs in $V_u$.
3. Find a **minimum-cost perfect matching** $M$: split $V_u$ into pairs with minimum total distance.
4. For every pair in $M$, add the edges of its shortest path a second time; now all degrees are even.
5. Construct an Eulerian circuit in this extended graph and read the repeated edges as traversed twice.

The tour length is

$$
\sum_{(i,j) \in E} c_{ij} + \sum_{(i,j) \in M} d_{ij} .
$$

## Matching and complexity

For $2k$ odd vertices there are $(2k - 1)(2k - 3) \cdots 3 \cdot 1$ perfect matchings: 3 for four vertices, 15 for six,
945 for ten and more than 650 million for twenty. Enumeration is fine for small cases; otherwise the matching is solved
as a MIP:

$$
\min \sum_{(i,j) \in E_u} d_{ij}\, x_{ij} \quad \text{s.t.} \quad \sum_{(i,j) \in \delta(k)} x_{ij} = 1 \ \ \forall k \in V_u, \qquad x_{ij} \in \{0,1\},
$$

where $\delta(k)$ contains the pairs with endpoint $k$ (efficient polynomial matching algorithms also exist). Running times
such as $O(2^n)$ grow so fast that even modest instances become intractable; this exponential behaviour is typical of
NP-hard problems.
