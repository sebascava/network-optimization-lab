import networkx as nx


def one_tree_value(G, s):
    tree = nx.minimum_spanning_tree(G.subgraph([v for v in G if v != s]))
    # TODO: add the two cheapest edges at s
    return tree.size(weight="weight")


def best_one_tree(G) -> tuple:
    # TODO: return the vertex with the largest value and that value
    s = min(G)
    return s, one_tree_value(G, s)
