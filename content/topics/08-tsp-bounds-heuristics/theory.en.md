## The problem

Find the shortest closed tour that visits every vertex exactly once (a Hamiltonian circuit). Unlike arc routing, the vertices matter. No polynomial algorithm is known: the problem is NP-hard, and with symmetric costs there are $\frac{(n-1)!}{2}$ tours.

## Integer model and subtours

The binary variable $x_{ij}$ is 1 if the tour goes directly from $i$ to $j$.

$$
\begin{aligned}
\min\ & \sum_{i \in V} \sum_{j \in V} c_{ij}\, x_{ij} \\
\text{s.t.}\ & \sum_{i \in V} x_{ij} = 1 && \forall j \in V \\
& \sum_{i \in V} x_{ji} = 1 && \forall j \in V \\
& u_i - u_j + n\, x_{ij} \le n - 1 && \forall i, j \in V \setminus \{1\},\ i \ne j \\
& 1 \le u_i \le n - 1 && \forall i \in V \setminus \{1\} \\
& x_{ij} \in \{0,1\} && \forall i, j \in V,\ i \ne j
\end{aligned}
$$

Without the position constraints the model is an assignment problem and allows subtours. If $x_{ij} = 1$ the constraint forces $u_j \ge u_i + 1$; if $x_{ij} = 0$ it never restricts. A cycle avoiding the depot would need ever increasing positions. One constraint per vertex subset also works, but there are exponentially many.

## Lower bounds

Removing one edge from a tour leaves a spanning tree, so the minimum spanning tree is a lower bound. A minimum 1-tree for $s$ has $n$ edges and is usually tighter. Every $s$ gives a valid bound; the maximum is the best.

## Upper bounds

Every feasible tour is an upper bound. The nearest-neighbour rule builds one quickly but gives no guarantee of optimality.

## Branch & Bound

Split the set of tours, bound each part with a relaxation and discard parts with $\mathrm{LB} \ge \mathrm{UB}$. With 1-trees, branch on an edge at a vertex of degree above 2. The degree rule and the subtour rule fix further variables without losing any tour. A better first tour, tighter bounds and a good search order shrink the tree.
