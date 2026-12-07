import networkx as nx


def graph_summary(edges: list) -> dict:
    """n, m, degrees, components and odd-degree vertices of an undirected network."""
    G = nx.Graph()
    G.add_edges_from(edges)
    degrees = dict(G.degree())
    return {
        "n": G.number_of_nodes(),
        "m": G.number_of_edges(),
        "degrees": degrees,
        "components": nx.number_connected_components(G),
        "odd": sorted(v for v, d in degrees.items() if d % 2 == 1),
    }
