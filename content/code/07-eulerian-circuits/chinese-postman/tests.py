from submission import postman

METER = [(1, 2, 6), (1, 3, 8), (1, 4, 6), (2, 3, 3), (2, 4, 4), (3, 5, 2), (3, 6, 3), (4, 6, 9), (5, 6, 8)]


def normalise(matching):
    return {frozenset(p) for p in matching}


def test_meter_reader():
    length, matching = postman(METER)
    assert length == 61, f"length {length}"
    assert normalise(matching) == {frozenset({1, 4}), frozenset({2, 6})}, matching


def test_square_with_diagonal():
    length, matching = postman([(1, 2, 2), (2, 3, 3), (3, 4, 2), (4, 1, 3), (1, 3, 4)])
    assert length == 18 and normalise(matching) == {frozenset({1, 3})}


def test_already_eulerian():
    length, matching = postman([("a", "b", 1), ("b", "c", 2), ("c", "a", 3)])
    assert length == 6 and matching == []


def test_shortest_path_not_direct_edge():
    # odd vertices 1 and 2: the direct edge (cost 10) is longer than the path 1-3-2 (cost 4)
    length, matching = postman([(1, 2, 10), (1, 3, 2), (3, 2, 2), (1, 4, 1), (4, 3, 1), (3, 5, 1), (5, 2, 1)])
    assert length == sum([10, 2, 2, 1, 1, 1, 1]) + 4, f"length {length}: use shortest-path distances"
