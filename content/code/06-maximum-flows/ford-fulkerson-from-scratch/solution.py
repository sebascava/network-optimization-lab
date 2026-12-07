from collections import deque


def ford_fulkerson(arcs: dict, q, s):
    """Maximum flow from the zero flow with the labelling algorithm. Returns (value, flow)."""
    flow = {arc: 0 for arc in arcs}
    out, inc = {}, {}
    for (u, v) in arcs:
        out.setdefault(u, []).append((u, v))
        inc.setdefault(v, []).append((u, v))

    while True:
        label = {q: (None, None, 0, float("inf"))}
        queue = deque([q])
        while queue and s not in label:
            i = queue.popleft()
            eps_i = label[i][3]
            for arc in out.get(i, []):            # forward arcs [i, j]
                j = arc[1]
                if j not in label and flow[arc] < arcs[arc]:
                    label[j] = (i, arc, +1, min(eps_i, arcs[arc] - flow[arc]))
                    queue.append(j)
            for arc in inc.get(i, []):            # backward arcs [j, i]
                j = arc[0]
                if j not in label and flow[arc] > 0:
                    label[j] = (i, arc, -1, min(eps_i, flow[arc]))
                    queue.append(j)
        if s not in label:
            break
        eps = label[s][3]
        v = s
        while v != q:
            pred, arc, sign, _ = label[v]
            flow[arc] += sign * eps
            v = pred

    value = sum(f for (u, v), f in flow.items() if u == q) - sum(f for (u, v), f in flow.items() if v == q)
    return value, flow
