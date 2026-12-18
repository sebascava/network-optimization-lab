## The problem

The capacitated vehicle routing problem (CVRP) has a depot, customers with demands $q_i$ and identical vehicles with capacity $Q$. Every customer is served by exactly one route, every route starts and ends at the depot and its load must not exceed $Q$. The goal is the minimum total distance. With one vehicle and enough capacity it is the TSP, so it is at least as hard. Two decisions are combined: which customers share a vehicle (clustering) and in which order each vehicle visits them (routing).

## Model and cuts

With arc variables $x_{ij}$, one arc into and one out of every customer and at most $K$ arcs leaving the depot, the load variables $u_i$ with $u_j\ge u_i+q_j-Q(1-x_{ij})$ and $q_i\le u_i\le Q$ forbid subtours without the depot and enforce the capacity. The big-$M$ term gives a weak relaxation. A stronger family are the rounded capacity inequalities: at least $\lceil q(S)/Q\rceil$ arcs must enter every customer set $S$. They are exponentially many, so Branch & Cut adds them only when the LP solution violates one.

## Construction heuristics

The savings algorithm starts with one round trip per customer and merges routes by decreasing saving $s_{ij}=c_{0i}+c_{0j}-c_{ij}$, joining only endpoints of different routes when the load stays within $Q$. It is fast and usually a few percent above the optimum. The sweep algorithm sorts customers by their angle around the depot, fills vehicles in this order and solves a small TSP per cluster; its result depends on the start customer.

## Improvement between routes

Local search with several routes uses relocate (move a customer), swap (exchange two customers of different routes), 2-opt (reverse a part of one route) and 2-opt* (exchange the tails of two routes). Every move must keep the loads feasible. Relocate and swap change the clustering, 2-opt only the order within a route.

## Metaheuristics

A metaheuristic guides these moves so that the search escapes local optima; it gives no bound and no proof of optimality. Simulated annealing accepts a worse neighbour with probability $e^{-\Delta/T}$ and lowers the temperature $T$ over time. Tabu search always moves to the best admissible neighbour and forbids recently used moves for a number of iterations, unless an aspiration rule allows a new best solution. Large neighbourhood search destroys part of the solution and repairs it; genetic algorithms code a solution as a giant tour and cut it into routes with a split procedure.
