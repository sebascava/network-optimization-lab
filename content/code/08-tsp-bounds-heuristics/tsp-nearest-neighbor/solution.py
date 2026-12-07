import numpy as np


def nearest_neighbor(D, start: int) -> tuple:
    D = np.asarray(D, dtype=float)
    unvisited = np.ones(len(D), dtype=bool)
    unvisited[start] = False
    tour, length = [start], 0.0
    while unvisited.any():
        v = int(np.argmin(np.where(unvisited, D[tour[-1]], np.inf)))
        length += D[tour[-1], v]
        unvisited[v] = False
        tour.append(v)
    length += D[tour[-1], start]
    tour.append(start)
    return tour, float(length)
