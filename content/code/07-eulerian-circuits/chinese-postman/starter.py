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
    # TODO: odd vertices, shortest distances between them, best perfect matching
    return base, []
