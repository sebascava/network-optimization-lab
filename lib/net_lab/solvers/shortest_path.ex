defmodule NetLab.Solvers.ShortestPath do
  @moduledoc """
  Pure Elixir shortest-path solvers with full iteration traces:

    * `dijkstra/3` — single-source to all vertices or early-stopping when `target` enters `S`
    * `bidirectional/4` — alternating forward/backward Dijkstra with final `S_F × S_B` evaluation
    * `astar/4` — heuristic-guided search choosing minimum `d(i) + h(i)` in `R`
    * `brute_force_shortest/3` — all-simple-paths oracle for small-graph property testing
  """

  alias NetLab.Solvers.Graph

  @type trace_row :: %{
          iteration: pos_integer(),
          chosen: String.t(),
          d: %{String.t() => number() | :inf},
          p: %{String.t() => String.t() | nil},
          r: [String.t()],
          s: [String.t()]
        }

  @doc """
  Runs Dijkstra's label-setting algorithm from `source`.

  ## Options
    * `:target` — optional destination vertex `z`; stops as soon as `z` is fixed (`z in S`)
    * `:tie_break` — `:vertex_order` (default, order in `graph.vertices`) or `:natural`
    * `:relax_target` — boolean (default `false`); whether to relax outgoing arcs of `target`
      in the stopping iteration
  """
  @spec dijkstra(Graph.t() | term(), String.t(), keyword()) :: map()
  def dijkstra(graph_like, source, opts \\ []) do
    g = Graph.from_content(graph_like)
    s = to_string(source)

    target =
      case Keyword.get(opts, :target) do
        nil -> nil
        t -> to_string(t)
      end

    tie_break = Keyword.get(opts, :tie_break, :vertex_order)
    relax_target? = Keyword.get(opts, :relax_target, false)

    if s not in g.vertices do
      raise ArgumentError, "source vertex #{inspect(s)} is not in graph"
    end

    if Enum.any?(g.edges, &(&1.w < 0)) do
      raise ArgumentError, "Dijkstra requires non-negative edge weights"
    end

    init_dist =
      Map.new(g.vertices, fn v ->
        {v, if(v == s, do: 0, else: :inf)}
      end)

    init_pred = Map.new(g.vertices, &{&1, nil})

    state = %{
      dist: init_dist,
      pred: init_pred,
      r: MapSet.new([s]),
      s_list: [],
      s_set: MapSet.new(),
      trace_rev: []
    }

    final = do_dijkstra_loop(g, state, 1, target, tie_break, relax_target?)
    trace = Enum.reverse(final.trace_rev)

    {path, length} =
      if target do
        case Map.get(final.dist, target, :inf) do
          :inf -> {nil, nil}
          len -> {reconstruct_forward_path(final.pred, s, target), len}
        end
      else
        {nil, nil}
      end

    tree =
      for v <- g.vertices,
          v != s,
          p_v = Map.get(final.pred, v),
          not is_nil(p_v) do
        {p_v, v}
      end

    other_vs = Enum.reject(g.vertices, &(&1 == s))

    columns =
      ["i"] ++
        Enum.map(other_vs, &"d(#{&1})") ++
        Enum.map(other_vs, &"p(#{&1})") ++
        ["R", "S"]

    column_types =
      [:token] ++
        List.duplicate(:number, length(other_vs)) ++
        List.duplicate(:token, length(other_vs)) ++
        [:set, :set]

    table_rows = format_dijkstra_rows(trace, other_vs)

    %{
      dist: final.dist,
      pred: final.pred,
      path: path,
      length: length,
      fixed_order: final.s_list,
      tree: tree,
      tree_tokens: Enum.map(tree, fn {u, v} -> "(#{u},#{v})" end),
      trace: trace,
      columns: columns,
      column_types: column_types,
      table_rows: table_rows
    }
  end

  defp do_dijkstra_loop(g, state, iter, target, tie_break, relax_target?) do
    if MapSet.size(state.r) == 0 do
      state
    else
      u =
        Enum.min_by(state.r, fn v ->
          {Map.fetch!(state.dist, v), tie_key(g, v, tie_break)}
        end)

      r_after_pick = MapSet.delete(state.r, u)
      s_list = state.s_list ++ [u]
      s_set = MapSet.put(state.s_set, u)
      stop_now? = not is_nil(target) and u == target

      {dist_next, pred_next, r_next} =
        if stop_now? and not relax_target? do
          {state.dist, state.pred, r_after_pick}
        else
          relax_outgoing(g, u, state.dist, state.pred, r_after_pick, s_set)
        end

      r_sorted = sort_vertices(g, r_next, tie_break)

      row = %{
        iteration: iter,
        chosen: u,
        d: dist_next,
        p: pred_next,
        r: r_sorted,
        s: s_list
      }

      next_state = %{
        dist: dist_next,
        pred: pred_next,
        r: r_next,
        s_list: s_list,
        s_set: s_set,
        trace_rev: [row | state.trace_rev]
      }

      if stop_now? do
        next_state
      else
        do_dijkstra_loop(g, next_state, iter + 1, target, tie_break, relax_target?)
      end
    end
  end

  defp relax_outgoing(g, u, dist, pred, r_set, s_set) do
    d_u = Map.fetch!(dist, u)

    Enum.reduce(Graph.outgoing(g, u), {dist, pred, r_set}, fn {v, w}, {d_acc, p_acc, r_acc} ->
      if MapSet.member?(s_set, v) do
        {d_acc, p_acc, r_acc}
      else
        cand = d_u + w

        if strictly_smaller?(cand, Map.fetch!(d_acc, v)) do
          {
            Map.put(d_acc, v, cand),
            Map.put(p_acc, v, u),
            MapSet.put(r_acc, v)
          }
        else
          {d_acc, p_acc, r_acc}
        end
      end
    end)
  end

  @doc """
  Formats Dijkstra trace rows for a specific list of `other_vertices` (`V \\ {source}`).
  """
  @spec format_dijkstra_rows([trace_row()], [String.t()]) :: [[term()]]
  def format_dijkstra_rows(trace, other_vertices) do
    Enum.map(trace, fn row ->
      d_cells =
        Enum.map(other_vertices, fn v ->
          case Map.get(row.d, v, :inf) do
            :inf -> "inf"
            num -> num
          end
        end)

      p_cells =
        Enum.map(other_vertices, fn v ->
          case Map.get(row.p, v) do
            nil -> "-"
            p -> p
          end
        end)

      [row.chosen] ++ d_cells ++ p_cells ++ [Graph.format_set(row.r), Graph.format_set(row.s)]
    end)
  end

  # ---------- Bidirectional Dijkstra ----------

  @doc """
  Runs alternating forward/backward Dijkstra between `source` and `target`.
  Starts forward (`"F"`), alternates `"F"` and `"B"`, stops as soon as the newly fixed
  vertex is already in the other search's final set (without relaxing from that vertex),
  and evaluates `min { d(i) + d_{ij} + d'(j) : i in S_F, j in S_B }`.
  """
  @spec bidirectional(Graph.t() | term(), String.t(), String.t(), keyword()) :: map()
  def bidirectional(graph_like, source, target, opts \\ []) do
    g = Graph.from_content(graph_like)
    s = to_string(source)
    z = to_string(target)
    tie_break = Keyword.get(opts, :tie_break, :vertex_order)

    if s not in g.vertices or z not in g.vertices do
      raise ArgumentError, "source and target must belong to graph"
    end

    if Enum.any?(g.edges, &(&1.w < 0)) do
      raise ArgumentError, "Bidirectional Dijkstra requires non-negative edge weights"
    end

    init_df = Map.new(g.vertices, &{&1, if(&1 == s, do: 0, else: :inf)})
    init_db = Map.new(g.vertices, &{&1, if(&1 == z, do: 0, else: :inf)})
    init_pf = Map.new(g.vertices, &{&1, nil})
    init_sb_succ = Map.new(g.vertices, &{&1, nil})

    state = %{
      df: init_df,
      pf: init_pf,
      rf: MapSet.new([s]),
      sf_list: [],
      sf_set: MapSet.new(),
      db: init_db,
      sb_succ: init_sb_succ,
      rb: MapSet.new([z]),
      sb_list: [],
      sb_set: MapSet.new(),
      meeting_vertex: nil,
      trace_rev: []
    }

    final = do_bidir_loop(g, state, 1, :forward, tie_break)
    trace = Enum.reverse(final.trace_rev)

    {best_len, best_pair, path} = evaluate_bidirectional_bridge(g, final, s, z)

    meeting_len =
      case final.meeting_vertex do
        nil ->
          nil

        m ->
          case {Map.get(final.df, m, :inf), Map.get(final.db, m, :inf)} do
            {a, b} when is_number(a) and is_number(b) -> a + b
            _ -> nil
          end
      end

    table_rows =
      Enum.map(trace, fn r ->
        [r.step, r.dir, r.vertex, Graph.format_set(r.s_f), Graph.format_set(r.s_b)]
      end)

    %{
      length: best_len,
      path: path,
      best_pair: best_pair,
      meeting_vertex: final.meeting_vertex,
      meeting_length: meeting_len,
      d_forward: final.df,
      d_backward: final.db,
      s_f: final.sf_list,
      s_b: final.sb_list,
      trace: trace,
      columns: ["step", "dir", "vertex", "S_F", "S_B"],
      column_types: [:number, :token, :token, :set, :set],
      table_rows: table_rows
    }
  end

  defp do_bidir_loop(g, state, step, :forward, tie_break) do
    if MapSet.size(state.rf) == 0 do
      state
    else
      u =
        Enum.min_by(state.rf, fn v ->
          {Map.fetch!(state.df, v), tie_key(g, v, tie_break)}
        end)

      rf_after = MapSet.delete(state.rf, u)
      sf_list = state.sf_list ++ [u]
      sf_set = MapSet.put(state.sf_set, u)
      met? = MapSet.member?(state.sb_set, u)

      {df_next, pf_next, rf_next} =
        if met? do
          {state.df, state.pf, rf_after}
        else
          relax_outgoing(g, u, state.df, state.pf, rf_after, sf_set)
        end

      row = %{
        step: step,
        dir: "F",
        vertex: u,
        s_f: sf_list,
        s_b: state.sb_list
      }

      next_state = %{
        state
        | df: df_next,
          pf: pf_next,
          rf: rf_next,
          sf_list: sf_list,
          sf_set: sf_set,
          meeting_vertex: if(met?, do: u, else: state.meeting_vertex),
          trace_rev: [row | state.trace_rev]
      }

      if met? do
        next_state
      else
        do_bidir_loop(g, next_state, step + 1, :backward, tie_break)
      end
    end
  end

  defp do_bidir_loop(g, state, step, :backward, tie_break) do
    if MapSet.size(state.rb) == 0 do
      state
    else
      u =
        Enum.min_by(state.rb, fn v ->
          {Map.fetch!(state.db, v), tie_key(g, v, tie_break)}
        end)

      rb_after = MapSet.delete(state.rb, u)
      sb_list = state.sb_list ++ [u]
      sb_set = MapSet.put(state.sb_set, u)
      met? = MapSet.member?(state.sf_set, u)

      {db_next, sb_succ_next, rb_next} =
        if met? do
          {state.db, state.sb_succ, rb_after}
        else
          relax_incoming(g, u, state.db, state.sb_succ, rb_after, sb_set)
        end

      row = %{
        step: step,
        dir: "B",
        vertex: u,
        s_f: state.sf_list,
        s_b: sb_list
      }

      next_state = %{
        state
        | db: db_next,
          sb_succ: sb_succ_next,
          rb: rb_next,
          sb_list: sb_list,
          sb_set: sb_set,
          meeting_vertex: if(met?, do: u, else: state.meeting_vertex),
          trace_rev: [row | state.trace_rev]
      }

      if met? do
        next_state
      else
        do_bidir_loop(g, next_state, step + 1, :forward, tie_break)
      end
    end
  end

  defp relax_incoming(g, u, db, sb_succ, rb_set, sb_set) do
    d_u = Map.fetch!(db, u)

    Enum.reduce(Graph.incoming(g, u), {db, sb_succ, rb_set}, fn {k, w}, {d_acc, s_acc, r_acc} ->
      if MapSet.member?(sb_set, k) do
        {d_acc, s_acc, r_acc}
      else
        cand = d_u + w

        if strictly_smaller?(cand, Map.fetch!(d_acc, k)) do
          {
            Map.put(d_acc, k, cand),
            Map.put(s_acc, k, u),
            MapSet.put(r_acc, k)
          }
        else
          {d_acc, s_acc, r_acc}
        end
      end
    end)
  end

  defp evaluate_bidirectional_bridge(g, state, source, target) do
    candidates =
      for i <- state.sf_list,
          j <- state.sb_list,
          d_i = Map.get(state.df, i, :inf),
          d_j = Map.get(state.db, j, :inf),
          is_number(d_i) and is_number(d_j),
          w_ij = if(i == j, do: 0, else: Graph.edge_weight(g, i, j)),
          is_number(w_ij) do
        {d_i + w_ij + d_j, i, j}
      end

    case candidates do
      [] ->
        {nil, nil, nil}

      list ->
        {best_len, best_i, best_j} =
          Enum.min_by(list, fn {len, i, j} ->
            {len, Graph.rank(g, i), Graph.rank(g, j)}
          end)

        fwd_part = reconstruct_forward_path(state.pf, source, best_i)
        bwd_part = reconstruct_backward_path(state.sb_succ, best_j, target)

        full_path =
          if best_i == best_j do
            fwd_part ++ tl(bwd_part)
          else
            fwd_part ++ bwd_part
          end

        {best_len, {best_i, best_j}, full_path}
    end
  end

  # ---------- A* Search ----------

  @doc """
  Runs A* search from `source` to `target` with estimate map `h` (`%{vertex_id => number()}`).
  Stores true path lengths in `d(i)` and selects `i in R` minimising `d(i) + h(i)`.
  """
  @spec astar(Graph.t() | term(), String.t(), String.t(), map(), keyword()) :: map()
  def astar(graph_like, source, target, h_map, opts \\ []) when is_map(h_map) do
    do_astar_normalized(graph_like, source, target, h_map, opts)
  end

  defp do_astar_normalized(graph_like, source, target, h_map, opts) do
    g = Graph.from_content(graph_like)
    s = to_string(source)
    z = to_string(target)
    tie_break = Keyword.get(opts, :tie_break, :vertex_order)

    if s not in g.vertices or z not in g.vertices do
      raise ArgumentError, "source and target must belong to graph"
    end

    if Enum.any?(g.edges, &(&1.w < 0)) do
      raise ArgumentError, "A* requires non-negative edge weights"
    end

    h_string_map = Map.new(h_map, fn {k, v} -> {to_string(k), v} end)
    h = Map.new(g.vertices, fn v -> {v, Map.get(h_string_map, v, 0)} end)

    init_dist = Map.new(g.vertices, &{&1, if(&1 == s, do: 0, else: :inf)})
    init_pred = Map.new(g.vertices, &{&1, nil})

    state = %{
      dist: init_dist,
      pred: init_pred,
      r: MapSet.new([s]),
      s_list: [],
      s_set: MapSet.new(),
      trace_rev: []
    }

    final = do_astar_loop(g, state, h, 1, z, tie_break)
    trace = Enum.reverse(final.trace_rev)

    {path, length} =
      case Map.get(final.dist, z, :inf) do
        :inf -> {nil, nil}
        len -> {reconstruct_forward_path(final.pred, s, z), len}
      end

    table_rows =
      Enum.map(trace, fn r ->
        [r.chosen, r.d_u, r.h_u, r.f_u]
      end)

    %{
      dist: final.dist,
      pred: final.pred,
      path: path,
      length: length,
      fixed_order: final.s_list,
      trace: trace,
      columns: ["i", "d(i)", "h(i)", "d(i)+h(i)"],
      column_types: [:token, :number, :number, :number],
      table_rows: table_rows
    }
  end

  defp do_astar_loop(g, state, h, iter, target, tie_break) do
    if MapSet.size(state.r) == 0 do
      state
    else
      u =
        Enum.min_by(state.r, fn v ->
          d_v = Map.fetch!(state.dist, v)
          h_v = Map.fetch!(h, v)
          {d_v + h_v, tie_key(g, v, tie_break)}
        end)

      d_u = Map.fetch!(state.dist, u)
      h_u = Map.fetch!(h, u)
      r_after = MapSet.delete(state.r, u)
      s_list = state.s_list ++ [u]
      s_set = MapSet.put(state.s_set, u)
      stop_now? = u == target

      {dist_next, pred_next, r_next} =
        if stop_now? do
          {state.dist, state.pred, r_after}
        else
          relax_outgoing(g, u, state.dist, state.pred, r_after, s_set)
        end

      row = %{
        iteration: iter,
        chosen: u,
        d_u: d_u,
        h_u: h_u,
        f_u: d_u + h_u,
        d: dist_next,
        p: pred_next,
        r: sort_vertices(g, r_next, tie_break),
        s: s_list
      }

      next_state = %{
        dist: dist_next,
        pred: pred_next,
        r: r_next,
        s_list: s_list,
        s_set: s_set,
        trace_rev: [row | state.trace_rev]
      }

      if stop_now? do
        next_state
      else
        do_astar_loop(g, next_state, h, iter + 1, target, tie_break)
      end
    end
  end

  # ---------- Brute-Force All-Simple-Paths Oracle ----------

  @doc """
  Enumerates all simple paths from `source` to `target` and returns `{min_length, best_path}`
  or `{nil, nil}` if unreachable. Intended for small-graph ExUnit property tests.
  """
  @spec brute_force_shortest(Graph.t() | term(), String.t(), String.t()) ::
          {number() | nil, [String.t()] | nil}
  def brute_force_shortest(graph_like, source, target) do
    g = Graph.from_content(graph_like)
    s = to_string(source)
    z = to_string(target)

    paths = dfs_simple_paths(g, s, z, MapSet.new([s]), [s], 0)

    case paths do
      [] ->
        {nil, nil}

      list ->
        {len, rev_path} = Enum.min_by(list, &elem(&1, 0))
        {len, Enum.reverse(rev_path)}
    end
  end

  defp dfs_simple_paths(_g, curr, target, _visited, path_rev, cost) when curr == target do
    [{cost, path_rev}]
  end

  defp dfs_simple_paths(g, curr, target, visited, path_rev, cost) do
    Graph.outgoing(g, curr)
    |> Enum.flat_map(fn {nbr, w} ->
      if MapSet.member?(visited, nbr) do
        []
      else
        dfs_simple_paths(g, nbr, target, MapSet.put(visited, nbr), [nbr | path_rev], cost + w)
      end
    end)
  end

  # ---------- Internal Helpers ----------

  defp reconstruct_forward_path(_pred, source, source), do: [source]

  defp reconstruct_forward_path(pred, source, curr) do
    do_reconstruct_fwd(pred, source, curr, [curr])
  end

  defp do_reconstruct_fwd(_pred, source, source, acc), do: acc

  defp do_reconstruct_fwd(pred, source, curr, acc) do
    case Map.get(pred, curr) do
      nil -> nil
      p -> do_reconstruct_fwd(pred, source, p, [p | acc])
    end
  end

  defp reconstruct_backward_path(_succ, target, target), do: [target]

  defp reconstruct_backward_path(succ, curr, target) do
    do_reconstruct_bwd(succ, curr, target, [curr])
  end

  defp do_reconstruct_bwd(_succ, target, target, acc_rev), do: Enum.reverse(acc_rev)

  defp do_reconstruct_bwd(succ, curr, target, acc_rev) do
    case Map.get(succ, curr) do
      nil -> nil
      nxt -> do_reconstruct_bwd(succ, nxt, target, [nxt | acc_rev])
    end
  end

  defp strictly_smaller?(a, :inf) when is_number(a), do: true
  defp strictly_smaller?(a, b) when is_number(a) and is_number(b), do: a < b
  defp strictly_smaller?(_, _), do: false

  defp tie_key(g, v, :vertex_order), do: Graph.rank(g, v)
  defp tie_key(_g, v, :natural), do: Graph.natural_key(v)

  defp sort_vertices(g, set, tie_break) do
    Enum.sort_by(set, &tie_key(g, &1, tie_break))
  end
end
