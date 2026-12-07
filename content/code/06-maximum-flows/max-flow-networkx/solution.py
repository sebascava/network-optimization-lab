import networkx as nx


def max_flow_and_cut(arcs: dict, q, s):
    """Maximum flow value and the source side S of a minimum cut."""
    G = nx.DiGraph()
    for (u, v), cap in arcs.items():
        G.add_edge(u, v, capacity=cap)
    value, (S, _) = nx.minimum_cut(G, q, s)
    return value, sorted(S)
