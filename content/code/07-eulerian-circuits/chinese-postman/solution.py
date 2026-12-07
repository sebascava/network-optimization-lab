import networkx as nx


def matchings(vertices):
    if not vertices:
        yield []
        return
    first, rest = vertices[0], vertices[1:]
    for k in range(len(rest)):
        for m in matchings(rest[:k] + rest[k + 1:]):
            yield [(first, rest[k])] + m


def postman(edges: list):
    """Length of an optimal Chinese postman tour and the minimum matching of the odd vertices."""
    G = nx.Graph()
    G.add_weighted_edges_from(edges)
    base = sum(w for _, _, w in edges)
    odd = sorted(v for v in G if G.degree(v) % 2)
    if not odd:
        return base, []
    dist = {v: nx.single_source_dijkstra_path_length(G, v) for v in odd}
    cost = lambda m: sum(dist[a][b] for a, b in m)
    best = min(matchings(odd), key=cost)
    return base + cost(best), best
