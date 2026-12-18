## Why heuristics

Exact methods give an optimal tour and a proof, but their running time can grow exponentially. Heuristics build and improve tours quickly, also for very large instances, but they give no proof of optimality. The two work together: a heuristic tour is an upper bound and the first incumbent of Branch & Bound.

## Insertion heuristics

Start with a small subtour $T$ and add one vertex at a time. Inserting $k$ between neighbours $i$ and $j$ costs the detour $\Delta_{ij}(k)=d_{ik}+d_{kj}-d_{ij}$, which is never negative when the triangle inequality holds. Choose where to insert by the smallest detour. Choose which vertex to insert by a rule: random, cheapest, nearest or farthest, where the distance to the subtour is $d(k,T)=\min_{x\in T}d_{kx}$. Farthest insertion usually gives better tours than nearest insertion, because far vertices fix the outline of the tour first.

## Convex hull and Christofides

In the plane the vertices of the convex hull appear in an optimal tour in hull order, and an optimal tour has no crossing edges. The hull heuristic starts from the hull and inserts the inner vertices. Christofides' algorithm works for any symmetric costs with the triangle inequality: build a minimum spanning tree, match the odd-degree vertices at minimum cost, find an Euler circuit in tree plus matching and shortcut repeated vertices. The tour is at most $\frac32$ times the optimum, because the tree is at most $L(\mathrm{OPT})$ and the matching at most $\frac12L(\mathrm{OPT})$.

## Local search and 2-opt

A neighbourhood $N(x)$ is the set of solutions reachable by one small move. Local search moves to a better neighbour until none exists; the result is a local optimum. For tours with symmetric costs the 2-opt neighbourhood replaces two edges $(a,b)$ and $(c,d)$ by $(a,c)$ and $(b,d)$ and reverses the path between them. The gain is $d_{ab}+d_{cd}-d_{ac}-d_{bd}$. A pass over all pairs costs $O(n^2)$; 3-opt reconnects three edges and costs $O(n^3)$ per pass.

## Reading the result

A heuristic tour $T$ gives only $z^*\le L(T)$. To judge its quality compare it with an independent lower bound (for example a 1-tree) or with the proven guarantee. In practice one constructs a tour and then improves it by local search.
