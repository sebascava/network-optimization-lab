def kruskal(vertices: list, edges: list):
    """Minimum spanning tree. Returns (tree edges in the order taken, total weight)."""
    parent = {v: v for v in vertices}

    def find(v):
        while parent[v] != v:
            parent[v] = parent[parent[v]]
            v = parent[v]
        return v

    tree, total = [], 0
    for u, v, w in sorted(edges, key=lambda e: (e[2], min(e[0], e[1]), max(e[0], e[1]))):
        if len(tree) == len(vertices) - 1:
            break
        ru, rv = find(u), find(v)
        if ru != rv:
            parent[ru] = rv
            tree.append((u, v, w))
            total += w
    if len(tree) != len(vertices) - 1:
        raise ValueError("the network is not connected")
    return tree, total
