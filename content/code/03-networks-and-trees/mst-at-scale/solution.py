import heapq


def prim(adj: dict, start) -> float:
    """Total weight of a minimum spanning tree (Prim with a lazy heap)."""
    in_tree = set()
    heap = [(0, start)]
    total = 0
    while heap and len(in_tree) < len(adj):
        w, v = heapq.heappop(heap)
        if v in in_tree:
            continue
        in_tree.add(v)
        total += w
        for u, wu in adj[v].items():
            if u not in in_tree:
                heapq.heappush(heap, (wu, u))
    return total
