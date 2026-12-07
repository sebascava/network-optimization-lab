from submission import route_length

DIST = {"depot": {"a": 4, "b": 7}, "a": {"b": 2, "c": 5}, "b": {"c": 3}}


def test_simple_route():
    assert route_length(["depot", "a", "b", "depot"], DIST) == 4 + 2 + 7


def test_reverse_direction_lookup():
    assert route_length(["c", "b", "a"], DIST) == 3 + 2, "distances must be found in both directions"


def test_short_routes():
    assert route_length([], DIST) == 0
    assert route_length(["a"], DIST) == 0


def test_missing_leg():
    assert route_length(["depot", "c"], DIST) is None, "no distance between depot and c: return None"


def test_repeated_stops():
    assert route_length(["a", "b", "a", "b"], DIST) == 6
