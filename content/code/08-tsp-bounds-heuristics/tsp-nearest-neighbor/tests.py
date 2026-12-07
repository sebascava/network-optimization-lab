from submission import nearest_neighbor

D = [[0, 8, 3, 11, 6], [8, 0, 7, 4, 12], [3, 7, 0, 9, 5], [11, 4, 9, 0, 10], [6, 12, 5, 10, 0]]


def test_tour_from_zero():
    tour, length = nearest_neighbor(D, 0)
    assert tour == [0, 2, 4, 3, 1, 0]
    assert abs(length - 30) < 1e-9


def test_other_start():
    tour, length = nearest_neighbor(D, 3)
    assert tour == [3, 1, 2, 0, 4, 3]
    assert abs(length - 30) < 1e-9
