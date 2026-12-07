import numpy as np


def nearest_neighbor(D, start: int) -> tuple:
    D = np.asarray(D, dtype=float)
    unvisited = np.ones(len(D), dtype=bool)
    unvisited[start] = False
    tour, length = [start], 0.0
    # TODO: visit the closest unvisited vertex until none is left, then return to start
    return tour, length
