import heapq
import math


def dijkstra(graph: dict, source) -> tuple[dict, dict]:
    """Shortest distances and predecessors from `source`.

    graph[u][v] is the non-negative weight of the arc [u, v].
    Returns (dist, pred) with one entry per vertex of `graph`:
      dist[v] = shortest distance (math.inf if unreachable)
      pred[v] = predecessor on a shortest path (None for the source and unreachable vertices)
    """
    dist = {}
    pred = {}

    # TODO 1: initialise dist (math.inf) and pred (None) for every vertex; dist[source] = 0

    heap = [(0, source)]   # plays the role of R
    final = set()          # plays the role of S

    while heap:
        label, u = heapq.heappop(heap)
        # TODO 2: skip the entry if u is already final; otherwise add u to final

        # TODO 3: relax every arc [u, v] leaving u (strictly smaller labels only)
        pass

    return dist, pred
