import random

import networkx as nx

from submission import kruskal

CAMPUS = [(1, 2, 8), (1, 3, 6), (1, 4, 14), (2, 3, 7), (2, 4, 9), (2, 7, 13), (3, 4, 10),
          (3, 5, 12), (4, 5, 4), (4, 6, 5), (5, 6, 3), (5, 7, 11), (6, 7, 2)]


def test_campus_order_and_weight():
    tree, total = kruskal(list(range(1, 8)), CAMPUS)
    assert [(u, v) for u, v, _ in tree] == [(6, 7), (5, 6), (4, 5), (1, 3), (2, 3), (2, 4)], tree
    assert total == 31


def test_is_spanning_tree():
    tree, _ = kruskal(list(range(1, 8)), CAMPUS)
    T = nx.Graph()
    T.add_nodes_from(range(1, 8))
    T.add_weighted_edges_from(tree)
    assert nx.is_tree(T), "the result must be a spanning tree"


def test_disconnected_raises():
    try:
        kruskal([1, 2, 3, 4], [(1, 2, 1), (3, 4, 1)])
    except ValueError:
        return
    raise AssertionError("a disconnected network must raise ValueError")


def test_matches_networkx():
    rng = random.Random(3)
    for _ in range(15):
        n = rng.randint(5, 25)
        G = nx.gnp_random_graph(n, 0.4, seed=rng.randint(0, 10**6))
        if not nx.is_connected(G):
            continue
        edges = [(u, v, rng.randint(1, 50)) for u, v in G.edges]
        H = nx.Graph()
        H.add_weighted_edges_from(edges)
        _, total = kruskal(list(G.nodes), edges)
        assert total == nx.minimum_spanning_tree(H).size(weight="weight")
