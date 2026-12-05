import copy
import math
import random

import networkx as nx

from submission import dijkstra


def undirected(edges):
    graph = {}
    for u, v, w in edges:
        graph.setdefault(u, {})[v] = w
        graph.setdefault(v, {})[u] = w
    return graph


def path_to(pred, target):
    path = [target]
    while pred[path[-1]] is not None:
        path.append(pred[path[-1]])
    return path[::-1]


def test_small_undirected_network():
    graph = undirected([("1", "2", 4), ("1", "3", 1), ("2", "3", 2), ("2", "4", 5),
                        ("3", "4", 8), ("3", "5", 10), ("4", "5", 2)])
    dist, pred = dijkstra(graph, "1")
    assert dist == {"1": 0, "2": 3, "3": 1, "4": 8, "5": 10}, f"wrong distances: {dist}"
    assert path_to(pred, "5") == ["1", "3", "2", "4", "5"], f"wrong path to 5: {path_to(pred, '5')}"


def test_labels_improve_and_ties_keep_predecessor():
    # vertex 4 is first labelled 7 (via 1), then improved to 5 (via 2);
    # vertex 3 is reached with the same length 6 via 2 and via 4: the predecessor stays 2
    graph = {"1": {"2": 2, "4": 7}, "2": {"3": 4, "4": 3}, "3": {"5": 2},
             "4": {"3": 1, "5": 6}, "5": {}}
    dist, pred = dijkstra(graph, "1")
    assert dist == {"1": 0, "2": 2, "3": 6, "4": 5, "5": 8}, f"wrong distances: {dist}"
    assert pred == {"1": None, "2": "1", "3": "2", "4": "2", "5": "3"}, (
        f"wrong predecessors (labels change only if strictly smaller): {pred}")


def test_unreachable_vertices():
    graph = {"a": {"b": 1}, "b": {}, "c": {"a": 2}}
    dist, pred = dijkstra(graph, "a")
    assert dist["c"] == math.inf, "c cannot be reached from a, its distance must be math.inf"
    assert pred["c"] is None, "an unreachable vertex has predecessor None"
    assert pred["a"] is None, "the source has predecessor None"
    assert set(dist) == set(graph) and set(pred) == set(graph), "one entry per vertex is required"


def test_not_bfs_fewest_edges():
    # the path with fewer arcs (s-t directly) is longer than the path with more arcs
    graph = {"s": {"t": 10, "a": 1}, "a": {"b": 1}, "b": {"t": 1}, "t": {}}
    dist, pred = dijkstra(graph, "s")
    assert dist["t"] == 3, "the shortest path minimises total weight, not the number of arcs"
    assert path_to(pred, "t") == ["s", "a", "b", "t"]


def test_input_not_modified():
    graph = undirected([(0, 1, 3), (1, 2, 4), (0, 2, 9)])
    original = copy.deepcopy(graph)
    dijkstra(graph, 0)
    assert graph == original, "dijkstra must not modify the input graph"


def test_matches_networkx_on_random_graphs():
    rng = random.Random(2026)
    for trial in range(20):
        n = rng.randint(5, 30)
        G = nx.gnp_random_graph(n, 0.25, seed=rng.randint(0, 10**6), directed=True)
        graph = {v: {} for v in G.nodes}
        for u, v in G.edges:
            graph[u][v] = rng.randint(0, 20)
        dist, pred = dijkstra(graph, 0)
        H = nx.DiGraph()
        H.add_nodes_from(graph)
        for u in graph:
            for v, w in graph[u].items():
                H.add_edge(u, v, weight=w)
        expected = nx.single_source_dijkstra_path_length(H, 0)
        for v in graph:
            assert dist[v] == expected.get(v, math.inf), f"trial {trial}: wrong distance for vertex {v}"
            if v in expected and v != 0:
                path = path_to(pred, v)
                length = sum(graph[a][b] for a, b in zip(path, path[1:]))
                assert path[0] == 0 and length == dist[v], f"trial {trial}: predecessors do not give a shortest path to {v}"
