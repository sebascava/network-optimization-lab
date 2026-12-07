import networkx as nx


def one_tree_value(G, s):
    tree = nx.minimum_spanning_tree(G.subgraph([v for v in G if v != s]))
    two = sorted(d["weight"] for _, _, d in G.edges(s, data=True))[:2]
    return tree.size(weight="weight") + sum(two)


def best_one_tree(G) -> tuple:
    values = {s: one_tree_value(G, s) for s in sorted(G)}
    s = max(values, key=values.get)
    return s, values[s]
