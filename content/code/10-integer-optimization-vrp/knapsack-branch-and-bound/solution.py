def knapsack_bb(values, weights, W) -> tuple:
    n = len(values)
    order = sorted(range(n), key=lambda i: (-values[i] / weights[i], i))
    vs = [values[i] for i in order]
    ws = [weights[i] for i in order]
    best_value = 0
    best_set = []
    visited = 0

    def frac_bound(k, cap):
        total = 0.0
        for j in range(k, n):
            if ws[j] <= cap:
                cap -= ws[j]
                total += vs[j]
            else:
                total += vs[j] * cap / ws[j]
                break
        return total

    def dfs(k, profit, weight, chosen):
        nonlocal best_value, best_set, visited
        visited += 1
        if profit > best_value:
            best_value = profit
            best_set = chosen[:]
        if k == n:
            return
        if profit + frac_bound(k, W - weight) <= best_value:
            return
        if weight + ws[k] <= W:
            dfs(k + 1, profit + vs[k], weight + ws[k], chosen + [order[k]])
        dfs(k + 1, profit, weight, chosen)

    dfs(0, 0, 0, [])
    return best_value, sorted(best_set), visited
