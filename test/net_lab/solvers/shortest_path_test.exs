defmodule NetLab.Solvers.ShortestPathTest do
  use ExUnit.Case, async: true

  alias NetLab.Content
  alias NetLab.Solvers.{Graph, ShortestPath}

  describe "pilot static cases and tie-breaking" do
    test "dijkstra matches pilot undirected and directed exercises" do
      ex1 = Content.exercise!("shortest-paths", "ex-courier-dijkstra")
      res1 = ShortestPath.dijkstra(ex1.instance, "1", target: "5")
      assert res1.path == ["1", "3", "2", "4", "5"]
      assert res1.length == 10
      assert length(res1.table_rows) == 5

      ex2 = Content.exercise!("shortest-paths", "ex-parcel-all-distances")
      res2 = ShortestPath.dijkstra(ex2.instance, "1")
      assert res2.dist["6"] == 11
      assert res2.tree_tokens == ["(1,2)", "(2,3)", "(3,4)", "(4,5)", "(4,6)"]
    end

    test "strict < update keeps first predecessor on equal-distance tie and respects tie_break option" do
      g =
        Graph.build(true, ["s", "b", "a", "t"], [
          {"s", "b", 3},
          {"s", "a", 3},
          {"b", "t", 4},
          {"a", "t", 4}
        ])

      by_order = ShortestPath.dijkstra(g, "s")
      assert by_order.fixed_order == ["s", "b", "a", "t"]
      assert by_order.pred["t"] == "b"

      by_natural = ShortestPath.dijkstra(g, "s", tie_break: :natural)
      assert by_natural.fixed_order == ["s", "a", "b", "t"]
      assert by_natural.pred["t"] == "a"
    end

    test "bidirectional dijkstra finds optimal bridge edge even when meeting vertex is suboptimal" do
      ex = Content.exercise!("shortest-paths", "ex-bidirectional-warehouse")
      res = ShortestPath.bidirectional(ex.instance, "s", "z")
      assert res.meeting_vertex == "1"
      assert res.meeting_length == 19
      assert res.length == 16
      assert res.path == ["s", "3", "2", "z"]
    end

    test "astar finds optimal path with admissible h and reproduces overestimation pitfall" do
      ex = Content.exercise!("shortest-paths", "ex-astar-estimates")
      good_h = %{"1" => 13, "2" => 4, "3" => 6, "4" => 13, "5" => 7, "6" => 0}
      good = ShortestPath.astar(ex.instance, "1", "6", good_h)
      assert good.fixed_order == ["1", "5", "3", "6"]
      assert good.path == ["1", "5", "3", "6"]
      assert good.length == 13

      bad_h = Map.put(good_h, "5", 13)
      bad = ShortestPath.astar(ex.instance, "1", "6", bad_h)
      assert bad.path == ["1", "4", "2", "6"]
      assert bad.length == 18
    end
  end

  describe "property tests against brute-force all-simple-paths" do
    test "dijkstra, bidirectional, and admissible astar match brute force on 60 random graphs" do
      for seed <- 1..60 do
        rng = :rand.seed_s(:exsss, {seed, 104, 991})
        {directed?, rng} = :rand.uniform_s(2, rng)
        directed = directed? == 1
        {n, rng} = rand_between(5, 6, rng)
        vertices = Enum.map(1..n, &Integer.to_string/1)

        {edges, _rng} = random_weighted_edges(vertices, directed, 0.5, {0, 12}, rng)
        g = Graph.build(directed, vertices, edges)
        source = "1"
        target = Integer.to_string(n)

        {bf_len, _bf_path} = ShortestPath.brute_force_shortest(g, source, target)

        d_all = ShortestPath.dijkstra(g, source)
        d_target = ShortestPath.dijkstra(g, source, target: target)
        bi = ShortestPath.bidirectional(g, source, target)

        expected_dist = if is_nil(bf_len), do: :inf, else: bf_len
        assert d_all.dist[target] == expected_dist
        assert d_target.length == bf_len
        assert bi.length == bf_len

        if not is_nil(bf_len) do
          assert path_weight(g, d_target.path) == bf_len
          assert path_weight(g, bi.path) == bf_len

          # Build an admissible heuristic h(v) = floor(0.5 * true_dist_to_target(v))
          h =
            Map.new(vertices, fn v ->
              case ShortestPath.brute_force_shortest(g, v, target) do
                {nil, _} -> {v, 0}
                {d_vz, _} -> {v, div(d_vz, 2)}
              end
            end)

          ast = ShortestPath.astar(g, source, target, h)
          assert ast.length == bf_len
          assert path_weight(g, ast.path) == bf_len
        end
      end
    end
  end

  defp rand_between(lo, hi, rng) do
    {k, rng} = :rand.uniform_s(hi - lo + 1, rng)
    {lo + k - 1, rng}
  end

  defp random_weighted_edges(vertices, directed, density, {w_lo, w_hi}, rng) do
    pairs =
      if directed do
        for u <- vertices, v <- vertices, u != v, do: {u, v}
      else
        for {u, i} <- Enum.with_index(vertices),
            {v, j} <- Enum.with_index(vertices),
            i < j,
            do: {u, v}
      end

    Enum.reduce(pairs, {[], rng}, fn {u, v}, {acc, r0} ->
      {p, r1} = :rand.uniform_s(r0)

      if p <= density do
        {w, r2} = rand_between(w_lo, w_hi, r1)
        {[{u, v, w} | acc], r2}
      else
        {acc, r1}
      end
    end)
  end

  defp path_weight(_g, [_last]), do: 0

  defp path_weight(g, [u, v | rest]) do
    Graph.edge_weight(g, u, v) + path_weight(g, [v | rest])
  end
end
