## The shortest path problem

Navigation systems, public transport planners and vehicle routing tools all rely on one
building block: the cheapest route between locations in a weighted network $N = (V, E, D)$.
The weight $d_{ij}$ of an edge can be a distance, a travel time or a cost.

A path $W = (v_1, \dots, v_p)$ has the weight

$$
L(W) = \sum_{i=1}^{p-1} d_{v_i v_{i+1}} .
$$

Three questions are usually distinguished:

1. the shortest path from $s$ to **one** destination $z$ (navigation),
2. from $s$ to **every** vertex (for example, a depot serving all customers),
3. between **all pairs** of vertices (needed before planning tours, where every pairwise distance is used).

Each question contains the previous one, so an algorithm for question 2 also answers question 1.

Listing all paths is hopeless: their number grows explosively with the size of the network. Taking
the cheapest first edge is not enough either: the cheapest edge leaving $s$ is often not on the
shortest path. We need a systematic method.

## Why negative cycles break the problem

If a cycle has negative total weight, every additional round of the cycle lowers the weight of
the route, so there is no smallest weight at all. A shortest path therefore exists only in networks
**without negative cycles**.

Two conditions must not be confused:

- *no negative cycle* is needed for the problem to make sense;
- *all weights non-negative*, $d_{ij} \ge 0$, is an extra condition that Dijkstra's algorithm needs.

Negative weights as such are not the problem for the definition, but they break Dijkstra's argument
(see below).

## Dijkstra's algorithm

Dijkstra's algorithm answers question 2 (and question 1 if we stop early). It keeps for every vertex

- a **distance label** $d(i)$: the length of the best path from $s$ to $i$ found so far,
- a **predecessor** $p(i)$: the vertex before $i$ on that path,

and two sets: $R$, the vertices with a **preliminary** label, and $S$, the vertices with a **final** label.

**Initialisation.** $d(s) := 0$, $d(i) := \infty$ for $i \ne s$, $p(s) := 0$, $R := \{s\}$, $S := \emptyset$.

**Iteration.**

1. Choose $i \in \arg\min\{\, d(k) : k \in R \,\}$.
2. Move $i$ from $R$ to $S$: its label is now final.
3. For every successor $k \notin S$ of $i$: if $d(i) + d_{ik} < d(k)$, set
   $d(k) := d(i) + d_{ik}$, $p(k) := i$ and add $k$ to $R$.

**Stop** when $R = \emptyset$ (all distances known) or, for a single destination, as soon as
$z \in S$. The path is read backwards: $z, p(z), p(p(z)), \dots, s$.

The algorithm is **label-setting**: in every iteration exactly one label becomes final. A useful
picture is walking in fog: you always move on to the nearest crossing you already know about.

In a written answer, show the updating: labels at the vertices of a drawing or a table with one row
per iteration (chosen vertex, $d$, $p$, $R$, $S$).

## Why the smallest label can be fixed

Suppose $i$ has the smallest label in $R$. Any other route from $s$ to $i$ starts inside $S$ and must
leave $S$ at some vertex $k \in R$. Its length is at least $d(k) \ge d(i)$, and the rest of the route
from $k$ to $i$ cannot shorten it because all weights are non-negative. So no route found later can
beat $d(i)$, and fixing $i$ is safe.

This is exactly where negative weights break the method: a negative edge after $k$ could make the
route through $k$ shorter after all.

A label assigned to a vertex is only an **upper bound** until the vertex is fixed. Declaring it final
too early is the most common mistake.

## Bidirectional Dijkstra

For a single destination $z$ we can search from both ends: a forward search from $s$ with labels
$d$, predecessors $p$ and sets $S_F$, $R_F$, and a backward search from $z$ with labels $d'$
(distance to $z$), successors $s(\cdot)$ and sets $S_B$, $R_B$. In a directed network the backward
search follows arcs against their direction. The two searches alternate, one step each.

**Stop** when the vertex just fixed is already final in the other search. The length of the shortest
path is then

$$
\min\{\, d(i) + d_{ij} + d'(j) \;:\; i \in S_F,\ j \in S_B \,\}
$$

over all pairs joined by an edge, or with $i = j$ (then $d_{ii} = 0$).

The vertex where the searches meet **need not lie on the shortest path**; it only certifies an
upper bound $d(m) + d'(m)$. Any route that is shorter must cross between the two sides over an edge
whose endpoints are already final, so the minimisation above finds it.

Because two "circles" of small radius around $s$ and $z$ contain far fewer vertices than one large
circle around $s$, the bidirectional search usually labels much fewer vertices.

## A* search

A* changes only the choice rule of Dijkstra: choose the vertex of $R$ with the smallest priority

$$
d(i) + h(i),
$$

where $h(i)$ is an **estimate** of the remaining distance from $i$ to $z$ that never overestimates it
(a lower bound). On road maps the straight-line distance is such an estimate. The stored labels $d$
remain true path lengths; $h$ only steers the order.

With $h \equiv 0$, A* is Dijkstra. A good lower bound lets A* skip vertices that lie "behind" $s$,
while staying exact. If $h$ overestimates somewhere, A* can fix $z$ through a worse route and return
a suboptimal path.

## Speed-ups in practice

Real road networks have millions of vertices. Besides the bidirectional search and A*, practical
route planners use:

- **hierarchies of the network**: long trips use major roads only;
- **precomputed shortcuts** (for example contraction hierarchies), which reduce a query to a few
  hundred labelled vertices;
- **time-dependent weights** and time-expanded networks when travel times depend on the time of day.

All of them keep the basic idea of label-setting with non-negative weights.
