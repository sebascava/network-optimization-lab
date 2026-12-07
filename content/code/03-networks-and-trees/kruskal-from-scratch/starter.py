def kruskal(vertices: list, edges: list):
    """Minimum spanning tree. Returns (tree edges in the order taken, total weight)."""
    parent = {v: v for v in vertices}

    def find(v):
        while parent[v] != v:
            parent[v] = parent[parent[v]]
            v = parent[v]
        return v

    tree, total = [], 0
    # TODO: sort the edges, add every edge whose ends lie in different components, stop at n - 1 edges
    # TODO: raise ValueError if fewer than n - 1 edges were chosen
    return tree, total
