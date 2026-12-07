from submission import max_flow_and_cut

EVAC = {("q", "1"): 3, ("q", "2"): 9, ("1", "2"): 7, ("1", "3"): 8, ("1", "4"): 3,
        ("2", "3"): 8, ("3", "s"): 2, ("4", "s"): 7}


def cut_capacity(arcs, S):
    return sum(cap for (u, v), cap in arcs.items() if u in S and v not in S)


def test_evacuation():
    value, S = max_flow_and_cut(EVAC, "q", "s")
    assert value == 5
    assert "q" in S and "s" not in S, "S must contain q and not s"
    assert cut_capacity(EVAC, set(S)) == 5, "S is not a minimum cut"


def test_streaming():
    arcs = {("q", "1"): 5, ("q", "2"): 4, ("1", "2"): 2, ("1", "s"): 3, ("2", "s"): 6}
    value, S = max_flow_and_cut(arcs, "q", "s")
    assert value == 9 and cut_capacity(arcs, set(S)) == 9


def test_sorted_output():
    value, S = max_flow_and_cut({("q", "b"): 1, ("b", "a"): 5, ("a", "s"): 5}, "q", "s")
    assert value == 1 and S == sorted(S)
