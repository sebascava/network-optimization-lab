import random
import time

import networkx as nx

from submission import prim


def random_complete(n, seed):
    rng = random.Random(seed)
    G = nx.complete_graph(n)
    for u, v in G.edges:
        G[u][v]["weight"] = rng.randint(1, 1000)
    adj = {u: {v: d["weight"] for v, d in G[u].items()} for u in G}
    return G, adj


def test_irrigation_matrix():
    edges = [(1, 2, 6), (1, 3, 3), (1, 5, 9), (2, 3, 4), (2, 4, 11), (2, 6, 7), (3, 4, 12), (3, 5, 8), (4, 6, 5), (5, 6, 10)]
    adj = {v: {} for v in range(1, 7)}
    for u, v, w in edges:
        adj[u][v] = adj[v][u] = w
    assert prim(adj, 1) == 27


def test_start_vertex_does_not_matter():
    G, adj = random_complete(30, 5)
    assert prim(adj, 0) == prim(adj, 17)


def test_large_complete_network():
    G, adj = random_complete(200, 2026)
    t0 = time.perf_counter()
    total = prim(adj, 0)
    elapsed = time.perf_counter() - t0
    assert total == nx.minimum_spanning_tree(G).size(weight="weight"), "wrong MST weight"
    assert elapsed < 3, f"too slow: {elapsed:.2f} s (use a heap)"
