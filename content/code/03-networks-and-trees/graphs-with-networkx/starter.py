import networkx as nx


def graph_summary(edges: list) -> dict:
    """n, m, degrees, components and odd-degree vertices of an undirected network."""
    G = nx.Graph()
    # TODO: add the edges and fill in the dictionary
    return {"n": 0, "m": 0, "degrees": {}, "components": 0, "odd": []}
