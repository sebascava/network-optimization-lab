from collections import Counter

from submission import euler_circuit


def assert_valid(edges, start, circuit):
    assert circuit[0] == start and circuit[-1] == start, "the circuit must start and end at start"
    walked = Counter(frozenset(p) if p[0] != p[1] else frozenset([p[0]]) for p in zip(circuit, circuit[1:]))
    given = Counter(frozenset(e) if e[0] != e[1] else frozenset([e[0]]) for e in edges)
    assert walked == given, "every edge must be traversed exactly once"


def test_road_marking():
    edges = [(1, 2), (1, 3), (2, 3), (2, 4), (2, 5), (3, 4), (3, 6), (4, 5), (4, 6)]
    assert_valid(edges, 1, euler_circuit(edges, 1))


def test_parallel_edges():
    edges = [(1, 2), (1, 2), (2, 3), (3, 2)]
    assert_valid(edges, 2, euler_circuit(edges, 2))


def test_odd_degree_raises():
    try:
        euler_circuit([(1, 2), (2, 3), (3, 4), (4, 1), (1, 3)], 1)
    except ValueError:
        return
    raise AssertionError("odd degrees must raise ValueError")


def test_disconnected_raises():
    try:
        euler_circuit([(1, 2), (2, 3), (3, 1), (4, 5), (5, 6), (6, 4)], 1)
    except ValueError:
        return
    raise AssertionError("two separate cycles must raise ValueError")
