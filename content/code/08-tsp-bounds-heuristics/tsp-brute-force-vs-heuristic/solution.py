from itertools import permutations


def tour_length(D, order):
    return sum(D[a][b] for a, b in zip(order, order[1:] + order[:1]))


def nn_order(D, start):
    order, left = [start], set(range(len(D))) - {start}
    while left:
        v = min(left, key=lambda j: (D[order[-1]][j], j))
        order.append(v)
        left.remove(v)
    return order


def heuristic_gap(D) -> tuple:
    n = len(D)
    best = min(tour_length(D, nn_order(D, s)) for s in range(n))
    optimum = min(tour_length(D, [0, *p]) for p in permutations(range(1, n)))
    return best, optimum, (best - optimum) / optimum
