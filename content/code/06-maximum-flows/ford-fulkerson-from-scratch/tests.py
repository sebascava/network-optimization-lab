import random

import networkx as nx

from submission import ford_fulkerson

EVAC = {("q", "1"): 3, ("q", "2"): 9, ("1", "2"): 7, ("1", "3"): 8, ("1", "4"): 3,
        ("2", "3"): 8, ("3", "s"): 2, ("4", "s"): 7}


def check_flow(arcs, q, s, flow):
    for arc, cap in arcs.items():
        assert 0 <= flow[arc] <= cap, f"bounds violated on {arc}"
    nodes = {u for a in arcs for u in a}
    for v in nodes - {q, s}:
        inflow = sum(f for (a, b), f in flow.items() if b == v)
        outflow = sum(f for (a, b), f in flow.items() if a == v)
        assert inflow == outflow, f"conservation violated at {v}"


def test_evacuation_needs_backward_arc():
    value, flow = ford_fulkerson(EVAC, "q", "s")
    check_flow(EVAC, "q", "s", flow)
    assert value == 5, f"value {value}: did you include backward arcs?"


def test_matches_networkx():
    rng = random.Random(8)
    for _ in range(20):
        n = rng.randint(5, 12)
        arcs = {}
        for u in range(n):
            for v in range(n):
                if u != v and rng.random() < 0.3:
                    arcs[(u, v)] = rng.randint(1, 10)
        G = nx.DiGraph()
        G.add_nodes_from(range(n))
        for (u, v), c in arcs.items():
            G.add_edge(u, v, capacity=c)
        value, flow = ford_fulkerson(arcs, 0, n - 1)
        check_flow(arcs, 0, n - 1, flow)
        assert value == nx.maximum_flow_value(G, 0, n - 1)
