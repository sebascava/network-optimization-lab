from submission import two_opt

D = [[0, 24, 20, 39, 9, 15], [24, 0, 10, 25, 15, 29], [20, 10, 0, 19, 19, 19], [39, 25, 19, 0, 38, 24], [9, 15, 19, 38, 0, 14], [15, 29, 19, 24, 14, 0]]


def test_improves_given_tour():
    tour, length = two_opt(D, [0, 5, 3, 2, 4, 1, 0])
    assert tour == [0, 5, 3, 2, 1, 4, 0]
    assert abs(length - 92) < 1e-9


def test_other_start_tour():
    tour, length = two_opt(D, [0, 1, 2, 3, 4, 5, 0])
    assert abs(length - 92) < 1e-9
    assert tour[0] == tour[-1] == 0 and sorted(tour[:-1]) == list(range(6))


def test_local_optimum_unchanged():
    tour, length = two_opt(D, [0, 5, 3, 2, 1, 4, 0])
    assert tour == [0, 5, 3, 2, 1, 4, 0]
    assert abs(length - 92) < 1e-9
