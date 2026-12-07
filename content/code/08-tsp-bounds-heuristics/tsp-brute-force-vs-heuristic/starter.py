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
    # TODO: best heuristic tour, optimum by enumeration, relative gap
    return 0, 0, 0.0
