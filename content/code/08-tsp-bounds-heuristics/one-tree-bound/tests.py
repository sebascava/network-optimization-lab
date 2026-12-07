import networkx as nx

from submission import best_one_tree


def graph(edges):
    G = nx.Graph()
    G.add_weighted_edges_from(edges)
    return G


def test_five_vertices():
    G = graph([(1, 2, 16), (1, 3, 9), (1, 4, 7), (1, 5, 15), (2, 3, 12), (2, 4, 6), (2, 5, 18), (3, 4, 13), (3, 5, 11), (4, 5, 3)])
    s, value = best_one_tree(G)
    assert s == 4 and abs(value - 41) < 1e-9


def test_triangle():
    s, value = best_one_tree(graph([(1, 2, 2), (2, 3, 3), (1, 3, 4)]))
    assert s == 1 and abs(value - 9) < 1e-9
