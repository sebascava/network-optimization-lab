from submission import graph_summary

TRAILS = [(1, 2), (1, 3), (2, 3), (3, 4), (5, 6), (5, 7), (6, 7)]


def test_trail_network():
    s = graph_summary(TRAILS)
    assert s["n"] == 7 and s["m"] == 7
    assert s["degrees"] == {1: 2, 2: 2, 3: 3, 4: 1, 5: 2, 6: 2, 7: 2}
    assert s["components"] == 2
    assert s["odd"] == [3, 4]


def test_complete_graph():
    edges = [(i, j) for i in range(5) for j in range(i + 1, 5)]
    s = graph_summary(edges)
    assert s["m"] == 10 and s["components"] == 1 and s["odd"] == []


def test_handshake():
    s = graph_summary([("a", "b"), ("b", "c"), ("c", "d"), ("d", "b")])
    assert sum(s["degrees"].values()) == 2 * s["m"]
    assert len(s["odd"]) % 2 == 0 and s["odd"] == ["a", "b"]
