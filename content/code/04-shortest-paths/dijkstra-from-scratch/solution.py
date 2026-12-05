import heapq
import math


def dijkstra(graph: dict, source) -> tuple[dict, dict]:
    """Shortest distances and predecessors from `source`.

    graph[u][v] is the non-negative weight of the arc [u, v].
    Returns (dist, pred) with one entry per vertex of `graph`:
      dist[v] = shortest distance (math.inf if unreachable)
      pred[v] = predecessor on a shortest path (None for the source and unreachable vertices)
    """
    dist = {v: math.inf for v in graph}
    pred = {v: None for v in graph}
    dist[source] = 0

    heap = [(0, source)]   # plays the role of R
    final = set()          # plays the role of S

    while heap:
        label, u = heapq.heappop(heap)
        if u in final:
            continue                      # stale entry: u was fixed with a smaller label
        final.add(u)                      # the label of u is now final

        for v, w in graph[u].items():
            if v in final:
                continue
            if dist[u] + w < dist[v]:     # strictly smaller only
                dist[v] = dist[u] + w
                pred[v] = u
                heapq.heappush(heap, (dist[v], v))

    return dist, pred
