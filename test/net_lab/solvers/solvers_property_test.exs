defmodule NetLab.Solvers.SolversPropertyTest do
  use ExUnit.Case, async: true

  alias NetLab.Content

  alias NetLab.Solvers.{
    Euler,
    Graph,
    MaxFlow,
    Mst,
    Postman,
    SetCover,
    Transportation,
    Tsp,
    Vrp
  }

  describe "Mst vs brute-force all_spanning_trees" do
    test "kruskal and prim match minimum spanning tree weight on 35 random connected graphs" do
      for seed <- 1..35 do
        rng = :rand.seed_s(:exsss, {seed, 203, 17})
        {n, rng} = rand_between(4, 6, rng)
        vertices = Enum.map(1..n, &Integer.to_string/1)
        {g, _rng} = random_connected_undirected_graph(vertices, 2, {1, 15}, rng)

        kr = Mst.kruskal(g)
        pr = Mst.prim(g, "1")
        all_trees = Mst.all_spanning_trees(g)

        assert all_trees != []
        min_weight = hd(all_trees).weight

        assert kr.connected?
        assert pr.connected?
        assert kr.weight == min_weight
        assert pr.weight == min_weight
        assert length(kr.edges) == n - 1
        assert length(pr.edges) == n - 1
      end
    end
  end

  describe "Transportation heuristics vs exact MODI optimum" do
    test "increasing_costs and vogel produce feasible plans bounded below by optimal/3" do
      for seed <- 1..35 do
        rng = :rand.seed_s(:exsss, {seed, 305, 41})
        {m, rng} = rand_between(2, 4, rng)
        {n, rng} = rand_between(2, 4, rng)
        {a, b, costs, _rng} = random_balanced_transport(m, n, rng)

        inc = Transportation.increasing_costs(a, b, costs)
        vog = Transportation.vogel(a, b, costs)
        opt = Transportation.optimal(a, b, costs)

        assert feasible_transport_plan?(inc.plan, a, b)
        assert feasible_transport_plan?(vog.plan, a, b)
        assert feasible_transport_plan?(opt.plan, a, b)

        assert opt.cost <= inc.cost
        assert opt.cost <= vog.cost
      end
    end

    test "balance/3 adds a 0-cost dummy supplier or demander when unbalanced" do
      bal1 = Transportation.balance([60, 50], [30, 45, 25], [[4, 6, 9], [5, 3, 7]])
      assert bal1.status == :excess_supply
      assert bal1.b == [30, 45, 25, 10]
      assert Enum.all?(bal1.costs, &(List.last(&1) == 0))

      bal2 = Transportation.balance([40, 40], [30, 45, 25], [[4, 6, 9], [5, 3, 7]])
      assert bal2.status == :excess_demand
      assert bal2.a == [40, 40, 20]
      assert List.last(bal2.costs) == [0, 0, 0]
    end
  end

  describe "MaxFlow Ford-Fulkerson vs brute-force min-cut" do
    test "max flow value equals brute-force min-cut capacity on 35 random networks" do
      for seed <- 1..35 do
        rng = :rand.seed_s(:exsss, {seed, 406, 89})
        {n, rng} = rand_between(4, 6, rng)
        middle = if n > 2, do: Enum.map(1..(n - 2), &Integer.to_string/1), else: []
        vertices = ["q"] ++ middle ++ ["s"]

        {edges, _rng} =
          Enum.reduce(
            for(u <- vertices, v <- vertices, u != v, u != "s", v != "q", do: {u, v}),
            {[], rng},
            fn {u, v}, {acc, r0} ->
              {p, r1} = :rand.uniform_s(r0)

              if p <= 0.45 and not Enum.any?(acc, &(&1.u == v and &1.v == u)) do
                {cap, r2} = rand_between(1, 10, r1)
                {[%{u: u, v: v, l: 0, c: cap, x: 0} | acc], r2}
              else
                {acc, r1}
              end
            end
          )

        g = Graph.build(true, vertices, edges)
        ff = MaxFlow.ford_fulkerson(g, "q", "s")
        bf = MaxFlow.brute_force_min_cut(g, "q", "s")

        assert ff.value == ff.cut_capacity
        assert ff.value == bf.capacity
      end
    end
  end

  describe "Euler and Chinese Postman" do
    test "classify matches topic 07 static concept cases and postman matches brute-force edge duplication" do
      g1 =
        Graph.build(false, ["1", "2", "3", "4"], [
          {"1", "2"},
          {"2", "3"},
          {"3", "4"},
          {"4", "1"},
          {"1", "3"}
        ])

      assert Euler.classify(g1).kind == :euler_path

      g2 =
        Graph.build(false, ["1", "2", "3", "4", "5"], [
          {"1", "2"},
          {"2", "3"},
          {"3", "1"},
          {"3", "4"},
          {"4", "5"},
          {"5", "3"}
        ])

      assert Euler.classify(g2).kind == :euler_circuit

      g3 = Graph.build(false, ["1", "2", "3", "4"], [{"1", "2"}, {"1", "3"}, {"1", "4"}])
      assert Euler.classify(g3).kind == :neither

      for seed <- 1..25 do
        rng = :rand.seed_s(:exsss, {seed, 707, 53})
        {n, rng} = rand_between(4, 5, rng)
        vertices = Enum.map(1..n, &Integer.to_string/1)
        {g, _rng} = random_connected_undirected_graph(vertices, 2, {1, 9}, rng)

        res = Postman.solve(g)
        assert hd(res.tour) == List.last(res.tour)
        assert length(res.tour) - 1 == length(g.edges) + div(length(res.duplicated_edges) * 2, 2)

        bf_extra = brute_force_even_duplication_cost(g)
        assert res.matching_cost <= bf_extra
      end
    end
  end

  describe "SetCover reduction vs brute-force subset enumeration" do
    test "reduction preserves optimal cover cardinality on 40 random 0-1 matrices" do
      for seed <- 1..40 do
        rng = :rand.seed_s(:exsss, {seed, 202, 71})
        {m, rng} = rand_between(4, 6, rng)
        {n, rng} = rand_between(4, 6, rng)
        {cells, _rng} = random_coverable_matrix(m, n, rng)

        bf_opt = brute_force_set_cover(cells)
        sol = SetCover.solve(cells)

        assert sol.optimum == bf_opt
      end
    end
  end

  describe "TSP 1-tree bounds and nearest-neighbour vs optimal Hamiltonian cycle" do
    test "matches topic 08 static exercises and satisfies MST <= best_1tree <= OPT <= NN on 30 complete graphs" do
      ex1 = Content.exercise!("tsp-bounds-heuristics", "ex-onetree-sensors")
      assert Mst.kruskal(ex1.instance).weight == 24
      ot1 = Tsp.one_tree(ex1.instance, "1")
      assert ot1.edges == ["(1,2)", "(1,3)", "(2,4)", "(2,5)", "(3,5)"]
      assert ot1.bound == 34

      ex2 = Content.exercise!("tsp-bounds-heuristics", "ex-bounds-bakery")
      best2 = Tsp.best_one_tree(ex2.instance)
      assert best2.table_rows == [["1", 36], ["2", 37], ["3", 36], ["4", 41], ["5", 36]]
      assert best2.best_bound == 41
      nn2 = Tsp.nearest_neighbor(ex2.instance, "1")
      assert nn2.tour == ["1", "4", "5", "3", "2", "1"]
      assert nn2.length == 49

      for seed <- 1..30 do
        rng = :rand.seed_s(:exsss, {seed, 808, 37})
        {n, rng} = rand_between(4, 6, rng)
        vertices = Enum.map(1..n, &Integer.to_string/1)
        {g, _rng} = random_complete_graph(vertices, {2, 30}, rng)

        mst_w = Mst.kruskal(g).weight
        best_ot = Tsp.best_one_tree(g).best_bound
        opt = Tsp.optimal_tour(g).length
        nn = Tsp.nearest_neighbor(g, "1")

        assert mst_w <= best_ot
        assert best_ot <= opt
        assert opt <= nn.length
        assert length(nn.tour) == n + 1
      end
    end
  end

  describe "TSP 2-opt vs brute-force 2-edge-swap enumeration" do
    test "matches topic 09 static exercise and brute-force 2-opt neighborhood on 40 random graphs" do
      ex = Content.exercise!("tsp-advanced", "ex-two-opt-pickup")
      init_tour = ["1", "6", "4", "3", "5", "2", "1"]

      step1 = Tsp.two_opt(ex.instance, init_tour)
      assert step1.old_length == 116
      assert step1.removed_edges == ["(1,2)", "(3,5)"]
      assert step1.gain == 24
      assert step1.new_tour == ["1", "6", "4", "3", "2", "5", "1"]
      assert step1.new_length == 92
      assert step1.unique_best?

      step2 = Tsp.two_opt(ex.instance, step1.new_tour)
      assert step2.gain == 0
      assert step2.local_optimum?
      assert step2.best_raw_gain == -8
      assert Tsp.optimal_tour(ex.instance).length == 92

      for seed <- 1..40 do
        rng = :rand.seed_s(:exsss, {seed, 909, 61})
        {n, rng} = rand_between(4, 7, rng)
        vertices = Enum.map(1..n, &Integer.to_string/1)
        {g, rng} = random_complete_graph(vertices, {2, 40}, rng)
        {perm, _rng} = shuffle_s(tl(vertices), rng)
        tour = [hd(vertices) | perm] ++ [hd(vertices)]

        res = Tsp.two_opt(g, tour)
        old_len = tour_length_direct(g, tour)
        assert res.old_length == old_len

        # Brute-force enumerate every Hamiltonian cycle differing from `tour` by exactly 2 undirected edges
        orig_edge_set = tour_edge_set(tour)

        two_opt_neighbors =
          tl(vertices)
          |> permutations()
          |> Enum.map(fn p -> [hd(vertices) | p] ++ [hd(vertices)] end)
          |> Enum.filter(fn cand ->
            cand_edges = tour_edge_set(cand)
            MapSet.size(MapSet.difference(orig_edge_set, cand_edges)) == 2
          end)
          |> Enum.uniq_by(&tour_edge_set/1)

        assert two_opt_neighbors != []
        min_nbr_len = two_opt_neighbors |> Enum.map(&tour_length_direct(g, &1)) |> Enum.min()

        assert res.best_raw_gain == old_len - min_nbr_len
        assert res.new_length == min(old_len, min_nbr_len)
        assert res.gain == old_len - res.new_length
        assert tour_length_direct(g, res.new_tour) == res.new_length

        search = Tsp.two_opt_search(g, tour)
        opt = Tsp.optimal_tour(g)
        assert opt.length <= search.length
        assert search.length <= old_len
        assert Tsp.two_opt(g, search.tour).local_optimum?

        if n == 4 do
          assert search.length == opt.length
        end
      end
    end
  end

  describe "VRP Clarke-Wright savings vs brute-force exact CVRP" do
    test "matches topic 10 static exercise and worked example, and satisfies exact CVRP lower bound on 35 random instances" do
      topic10 = Content.topic!("integer-optimization-vrp")
      we = hd(topic10.worked_examples)
      we_res = Vrp.savings(we.instance, [0, 3, 2, 2, 3], 6)
      assert we_res.clusters == ["{1,2}", "{3,4}"]
      assert we_res.length == 26

      ex = Content.exercise!("integer-optimization-vrp", "ex-savings-bakery")
      ex_res = Vrp.savings(ex.instance, [0, 2, 2, 2, 3, 3, 4], 10)
      assert ex_res.savings_map["(3,5)"] == 30
      assert ex_res.merged_pairs == ["(1,3)", "(3,4)", "(1,5)"]
      assert ex_res.clusters == ["{1,3,4,5}", "{2}", "{6}"]
      assert ex_res.length == 119
      assert ex_res.unique_positive_savings?

      # Exact brute-force CVRP optimum on ex-savings-bakery matches statement (118)
      assert brute_force_cvrp_opt(
               Graph.from_content(ex.instance),
               "0",
               %{"1" => 2, "2" => 2, "3" => 2, "4" => 3, "5" => 3, "6" => 4},
               10
             ) == 118

      for seed <- 1..35 do
        rng = :rand.seed_s(:exsss, {seed, 1010, 79})
        {n, rng} = rand_between(4, 5, rng)
        customers = Enum.map(1..n, &Integer.to_string/1)
        vertices = ["0" | customers]
        {g, rng} = random_metric_graph(vertices, rng)
        capacity = 10

        {demands_list, _rng} =
          Enum.reduce(customers, {[], rng}, fn _c, {acc, r0} ->
            {q, r1} = rand_between(1, 6, r0)
            {[q | acc], r1}
          end)

        demands_map = Enum.zip(customers, Enum.reverse(demands_list)) |> Map.new()
        res = Vrp.savings(g, demands_map, capacity)

        # Every customer visited exactly once and every route respects capacity
        visited = Enum.flat_map(res.routes, & &1) |> Enum.sort_by(&Graph.natural_key/1)
        assert visited == customers

        Enum.each(res.route_details, fn rd ->
          load = Enum.reduce(rd.customers, 0, &(Map.fetch!(demands_map, &1) + &2))
          assert load == rd.load
          assert load <= capacity
          assert tour_length_direct(g, rd.path) == rd.length
        end)

        # Exact algebraic invariant: length = sum of round-trips - sum of merged savings
        round_trips = Enum.reduce(customers, 0, &(2 * Graph.edge_weight(g, "0", &1) + &2))
        saved = Enum.reduce(res.merges, 0, &(&1.saving + &2))
        assert res.length == round_trips - saved

        # Brute-force exact CVRP optimum <= savings heuristic <= unmerged round-trips
        exact_opt = brute_force_cvrp_opt(g, "0", demands_map, capacity)
        assert exact_opt <= res.length
        assert res.length <= round_trips
      end
    end
  end

  # ---------- Random Instance Helpers ----------

  defp rand_between(lo, hi, rng) do
    {k, rng} = :rand.uniform_s(hi - lo + 1, rng)
    {lo + k - 1, rng}
  end

  defp random_connected_undirected_graph(vertices, extra_edges, {w_lo, w_hi}, rng) do
    # Build random spanning tree first, then add extra edges
    {[first | rest], rng} = shuffle_s(vertices, rng)

    {tree_edges, _visited, rng} =
      Enum.reduce(rest, {[], [first], rng}, fn v, {es, vis, r0} ->
        {idx, r1} = :rand.uniform_s(length(vis), r0)
        u = Enum.at(vis, idx - 1)
        {w, r2} = rand_between(w_lo, w_hi, r1)
        {[{u, v, w} | es], [v | vis], r2}
      end)

    existing =
      MapSet.new(tree_edges, fn {u, v, _w} -> Graph.format_undirected_pair(u, v) end)

    all_pairs =
      for {u, i} <- Enum.with_index(vertices),
          {v, j} <- Enum.with_index(vertices),
          i < j,
          not MapSet.member?(existing, Graph.format_undirected_pair(u, v)),
          do: {u, v}

    {shuffled_pairs, rng} = shuffle_s(all_pairs, rng)

    {added, rng} =
      shuffled_pairs
      |> Enum.take(extra_edges)
      |> Enum.reduce({[], rng}, fn {u, v}, {acc, r0} ->
        {w, r1} = rand_between(w_lo, w_hi, r0)
        {[{u, v, w} | acc], r1}
      end)

    {Graph.build(false, vertices, Enum.reverse(tree_edges) ++ added), rng}
  end

  defp random_complete_graph(vertices, {w_lo, w_hi}, rng) do
    pairs =
      for {u, i} <- Enum.with_index(vertices),
          {v, j} <- Enum.with_index(vertices),
          i < j,
          do: {u, v}

    {edges, rng} =
      Enum.reduce(pairs, {[], rng}, fn {u, v}, {acc, r0} ->
        {w, r1} = rand_between(w_lo, w_hi, r0)
        {[{u, v, w} | acc], r1}
      end)

    {Graph.build(false, vertices, Enum.reverse(edges)), rng}
  end

  defp random_balanced_transport(m, n, rng) do
    {raw_plan, rng} =
      Enum.reduce(1..m, {[], rng}, fn _, {rows_acc, r0} ->
        {row, r_next} =
          Enum.reduce(1..n, {[], r0}, fn _, {c_acc, rc} ->
            {q, rc2} = rand_between(1, 20, rc)
            {[q | c_acc], rc2}
          end)

        {[Enum.reverse(row) | rows_acc], r_next}
      end)

    plan = Enum.reverse(raw_plan)
    a = Enum.map(plan, &Enum.sum/1)

    b =
      for c <- 0..(n - 1) do
        Enum.reduce(plan, 0, fn row, acc -> acc + Enum.at(row, c) end)
      end

    {costs_rev, rng} =
      Enum.reduce(1..m, {[], rng}, fn _, {rows_acc, r0} ->
        {row, r_next} =
          Enum.reduce(1..n, {[], r0}, fn _, {c_acc, rc} ->
            {cost, rc2} = rand_between(2, 25, rc)
            {[cost | c_acc], rc2}
          end)

        {[Enum.reverse(row) | rows_acc], r_next}
      end)

    {a, b, Enum.reverse(costs_rev), rng}
  end

  defp feasible_transport_plan?(plan, a, b) do
    row_sums = Enum.map(plan, &Enum.sum/1)
    n = length(b)

    col_sums =
      for c <- 0..(n - 1) do
        Enum.reduce(plan, 0, fn row, acc -> acc + Enum.at(row, c) end)
      end

    non_neg? = Enum.all?(plan, fn row -> Enum.all?(row, &(&1 >= 0)) end)
    non_neg? and row_sums == a and col_sums == b
  end

  defp random_coverable_matrix(m, n, rng) do
    {rows_rev, rng} =
      Enum.reduce(1..m, {[], rng}, fn _, {acc, r0} ->
        {row, r1} =
          Enum.reduce(1..n, {[], r0}, fn _, {c_acc, rc} ->
            {p, rc2} = :rand.uniform_s(rc)
            {[if(p <= 0.4, do: 1, else: 0) | c_acc], rc2}
          end)

        row = Enum.reverse(row)

        {fixed_row, r2} =
          if Enum.all?(row, &(&1 == 0)) do
            {col, r_pick} = :rand.uniform_s(n, r1)
            {List.replace_at(row, col - 1, 1), r_pick}
          else
            {row, r1}
          end

        {[fixed_row | acc], r2}
      end)

    {Enum.reverse(rows_rev), rng}
  end

  defp brute_force_set_cover(cells) do
    n = length(hd(cells))
    cols = Enum.to_list(0..(n - 1))

    Enum.find_value(0..n, fn k ->
      cols
      |> combinations(k)
      |> Enum.find(fn subset ->
        Enum.all?(cells, fn row ->
          Enum.any?(subset, &(Enum.at(row, &1) == 1))
        end)
      end)
      |> case do
        nil -> nil
        _found -> k
      end
    end)
  end

  defp brute_force_even_duplication_cost(%Graph{} = g) do
    # Minimum cost subset of single edge duplications making all degrees even
    # (an upper bound on multigraph duplication, equal when shortest paths are edge-disjoint)
    base_degs = Graph.degrees(g)
    edges = g.edges
    m = length(edges)

    valid_costs =
      for k <- 0..m,
          subset <- combinations(edges, k),
          degs =
            Enum.reduce(subset, base_degs, fn e, acc ->
              acc |> Map.update!(e.u, &(&1 + 1)) |> Map.update!(e.v, &(&1 + 1))
            end),
          Enum.all?(degs, fn {_v, d} -> rem(d, 2) == 0 end) do
        Enum.reduce(subset, 0, &(&1.w + &2))
      end

    case valid_costs do
      [] -> :infinity
      list -> Enum.min(list)
    end
  end

  defp combinations(_list, 0), do: [[]]
  defp combinations([], _k), do: []

  defp combinations([h | t], k) when k > 0 do
    for(rest <- combinations(t, k - 1), do: [h | rest]) ++ combinations(t, k)
  end

  defp shuffle_s(list, rng) do
    {tagged, rng_out} =
      Enum.reduce(list, {[], rng}, fn item, {acc, r0} ->
        {x, r1} = :rand.uniform_s(r0)
        {[{x, item} | acc], r1}
      end)

    sorted = tagged |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))
    {sorted, rng_out}
  end

  defp tour_length_direct(_g, [_last]), do: 0

  defp tour_length_direct(g, [u, v | rest]) do
    Graph.edge_weight(g, u, v) + tour_length_direct(g, [v | rest])
  end

  defp tour_edge_set(tour) do
    tour
    |> Enum.chunk_every(2, 1, :discard)
    |> MapSet.new(fn [u, v] -> Graph.format_undirected_pair(u, v) end)
  end

  defp permutations([]), do: [[]]

  defp permutations(list) do
    for x <- list, rest <- permutations(List.delete(list, x)), do: [x | rest]
  end

  defp random_metric_graph(vertices, rng) do
    {coords_rev, rng} =
      Enum.reduce(vertices, {[], rng}, fn v, {acc, r0} ->
        {x, r1} = rand_between(0, 20, r0)
        {y, r2} = rand_between(0, 20, r1)
        {[{v, x, y} | acc], r2}
      end)

    coords = Enum.reverse(coords_rev)

    edges =
      for {{u, ux, uy}, i} <- Enum.with_index(coords),
          {{v, vx, vy}, j} <- Enum.with_index(coords),
          i < j do
        w = max(1, abs(ux - vx) + abs(uy - vy))
        {u, v, w}
      end

    {Graph.build(false, vertices, edges), rng}
  end

  defp brute_force_cvrp_opt(%Graph{} = g, depot, demands_map, capacity) do
    customers = Enum.reject(g.vertices, &(&1 == depot))

    # Precompute exact shortest TSP route cost through depot + subset for every feasible subset
    sub_costs =
      for k <- 1..length(customers),
          sub <- combinations(customers, k),
          Enum.reduce(sub, 0, &(Map.fetch!(demands_map, &1) + &2)) <= capacity,
          into: %{} do
        cost =
          sub
          |> permutations()
          |> Enum.map(fn perm -> tour_length_direct(g, [depot | perm] ++ [depot]) end)
          |> Enum.min()

        {sub, cost}
      end

    customers
    |> set_partitions()
    |> Enum.flat_map(fn partition ->
      if Enum.all?(partition, &Map.has_key?(sub_costs, &1)) do
        [Enum.reduce(partition, 0, &(Map.fetch!(sub_costs, &1) + &2))]
      else
        []
      end
    end)
    |> Enum.min()
  end

  defp set_partitions([]), do: [[]]

  defp set_partitions([x | rest]) do
    for part <- set_partitions(rest),
        result <-
          [[[x] | part]] ++
            for(idx <- 0..(length(part) - 1)//1, do: List.update_at(part, idx, &[x | &1])) do
      result
    end
  end
end
