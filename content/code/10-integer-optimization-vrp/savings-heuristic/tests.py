from submission import savings

D1 = [[0, 22, 5, 36, 18, 17, 15], [22, 0, 24, 13, 9, 11, 21], [5, 24, 0, 37, 17, 21, 20], [36, 13, 37, 0, 20, 23, 32], [18, 9, 17, 20, 0, 15, 22], [17, 11, 21, 23, 15, 0, 9], [15, 21, 20, 32, 22, 9, 0]]
q1 = [0, 2, 2, 2, 3, 3, 4]
D2 = [[0, 4, 5, 6, 5], [4, 0, 3, 7, 8], [5, 3, 0, 4, 9], [6, 7, 4, 0, 3], [5, 8, 9, 3, 0]]
q2 = [0, 3, 2, 2, 3]


def test_small_instance():
    routes, length = savings(D2, q2, 6)
    assert routes == [[1, 2], [3, 4]]
    assert abs(length - 26) < 1e-9


def test_seven_vertices():
    routes, length = savings(D1, q1, 10)
    assert routes == [[2], [4, 3, 1, 5], [6]]
    assert abs(length - 119) < 1e-9


def test_large_capacity_gives_one_route():
    routes, length = savings(D2, q2, 100)
    assert routes == [[1, 2, 3, 4]]
    assert abs(length - 19) < 1e-9
