## The location planning problem

Location decisions are strategic: a store, depot or emergency station is used for years. A location
model needs a clear statement of its **assumptions**: discrete candidate sites or a continuous plane, one or
several facilities, with or without capacities, which objective. There is no single right assumption, but it
must be written down, because it decides the model.

Typical objectives:

- **p-median**: choose $p$ sites minimising the demand-weighted sum of distances;
- **p-center**: choose $p$ sites minimising the largest distance of any customer;
- **set covering**: minimise the number of sites so that every customer is within a threshold;
- **fixed-charge location**: minimise fixed opening costs plus transport costs.

## One facility in the plane

Customers $i \in I$ at $(x_i, y_i)$ with demand $d_i$; the facility may be placed anywhere at $(x, y)$:

$$
\min_{x,\, y \in \mathbb{R}} \ \sum_{i \in I} d_i \sqrt{(x_i - x)^2 + (y_i - y)^2}
$$

The demand **multiplies** the distance, because every unit of demand travels it; large customers pull the
facility towards them. The model is nonlinear and solved numerically, for example with iterative heuristics
that repeatedly move the point to a weighted average of the customer locations.

Its weaknesses are typical for simple models: the optimal point may be unusable (a river, a motorway), road
distances differ from straight lines, and costs, capacities and customer behaviour are ignored.

## Facility location with fixed costs

Candidate sites $j \in J$ with fixed cost $f_j$; serving customer $i$ from $j$ costs $c_{ij}$.

$$
\begin{aligned}
\min\ & \sum_{j \in J} f_j\, y_j + \sum_{i \in I} \sum_{j \in J} c_{ij}\, x_{ij} \\
\text{s.t.}\ & \sum_{j \in J} x_{ij} = 1 && \forall i \in I \qquad \text{(assignment)} \\
& x_{ij} \le y_j && \forall i \in I,\ j \in J \qquad \text{(linking)} \\
& \sum_{j \in J} y_j \le p && \text{(optional limit)} \\
& x_{ij}, y_j \in \{0,1\}
\end{aligned}
$$

Without the assignment constraints the minimisation sets every variable to zero. Without linking, customers
could be assigned to closed sites and no fixed cost would ever be paid.

## The set covering problem

A customer $i$ is **covered** by location $j$ if the distance $d_{ij}$ is at most the threshold $S_i$
(for example a legal response time). This gives the 0-1 parameter $a_{ij}$ and the model

$$
\min \sum_{j \in J} x_j \quad \text{s.t.} \quad \sum_{j \in J} a_{ij}\, x_j \ge 1 \ \ \forall i \in I, \qquad x_j \in \{0,1\}.
$$

Rows give the constraints: $U_i = \{ j : a_{ij} = 1 \}$ lists the locations that can cover $i$. Columns
give the decisions: $L_j = \{ i : a_{ij} = 1 \}$ lists the customers that $j$ covers. Every location costs one unit.
A smaller threshold gives fewer ones and usually needs more facilities.

## Reducing the matrix

The SCP is NP-hard, so its size is reduced first. Repeat while something changes:

1. **Infeasible row**: $U_s = \emptyset$ means no location can cover $s$.
2. **Essential location**: $U_s = \{t\}$ forces $x_t = 1$; delete column $t$ and all rows it covers.
3. **Dominating rows**: if $U_s \subseteq U_t$, delete row $t$; any cover of $s$ also covers $t$.
4. **Dominated columns**: if $L_t \subseteq L_s$, delete column $t$ and set $x_t = 0$; $s$ does everything $t$ does at the same cost.

Rows are reduced before columns, and the column test is applied to the reduced matrix. Deleting a row does not
fix any variable. Deleting a dominated column may remove some optimal solutions, but never all of them, so the
optimal number of facilities is preserved. What remains after the reduction is solved by inspection or by
branch and bound.
