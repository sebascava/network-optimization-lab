import heapq


def prim(adj: dict, start) -> float:
    """Total weight of a minimum spanning tree (Prim with a lazy heap)."""
    in_tree = set()
    heap = [(0, start)]
    total = 0
    # TODO: pop the cheapest candidate, skip it if its vertex is already in the tree,
    #       otherwise add it and push the edges to vertices outside the tree
    return total
