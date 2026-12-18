defmodule NetLab.Solvers do
  @moduledoc """
  Unified dispatcher for verifying static exercises (`exercise.verify`) against
  the pure Elixir solvers in `NetLab.Solvers.*`.

  Each solver exposes a normalised named-field output map via `outputs/3`.
  `verify_exercise/1` accepts either:
    * an explicit part-to-field map (`parts: %{"a" => "saving", "b" => "merged_pairs"}`),
      which eliminates any coupling to prompt wording, or
    * the legacy list of part IDs (`parts: ["a", "b"]`), which resolves each part
      by answer kind and solver conventions.
  """

  alias NetLab.Checking
  alias NetLab.Content.{Exercise, Part}

  alias NetLab.Solvers.{
    Euler,
    Graph,
    MaxFlow,
    Mst,
    Postman,
    SetCover,
    ShortestPath,
    Transportation,
    Tsp,
    Vrp
  }

  @supported_solvers [
    "dijkstra",
    "bidirectional_dijkstra",
    "astar",
    "set_cover_reduction",
    "kruskal",
    "prim",
    "transport_increasing_costs",
    "transport_vogel",
    "ford_fulkerson",
    "euler_circuit",
    "chinese_postman",
    "one_tree",
    "nearest_neighbor",
    "two_opt",
    "two_opt_gain",
    "savings",
    "savings_routes"
  ]

  @doc """
  Returns all supported solver IDs for `verify` blocks.
  """
  @spec supported_solvers() :: [String.t()]
  def supported_solvers, do: @supported_solvers

  @doc """
  Verifies all listed `verify.parts` of a static `%Exercise{}` against its declared
  solver, returning `{:ok, checked_part_ids}` or `{:error, mismatches}`.
  """
  @spec verify_exercise(Exercise.t()) ::
          {:ok, [String.t()]} | {:error, [map()]}
  def verify_exercise(%Exercise{verify: nil}), do: {:ok, []}

  def verify_exercise(%Exercise{verify: %{solver: solver_id, args: args, parts: part_spec}} = ex) do
    {target_parts, computed_by_part} = resolve_parts(solver_id, ex, args || %{}, part_spec)

    mismatches =
      Enum.flat_map(target_parts, fn %Part{} = part ->
        solver_val = Map.fetch!(computed_by_part, part.id)

        case Checking.check(part.answer, solver_val) do
          {:ok, _details} ->
            []

          {status, details} ->
            [
              %{
                exercise_id: ex.id,
                part_id: part.id,
                solver: solver_id,
                status: status,
                stored: part.answer.value,
                computed: solver_val,
                details: details
              }
            ]
        end
      end)

    if mismatches == [] do
      {:ok, Enum.map(target_parts, & &1.id)}
    else
      {:error, mismatches}
    end
  end

  @doc """
  Runs `solver_id` on `ex.instance` with `args` and returns a normalised map of
  named solver outputs (string keys) matching `docs/PROBLEM_CATALOG.md`.
  """
  @spec outputs(String.t(), Exercise.t(), map()) :: %{String.t() => term()}
  def outputs("dijkstra", ex, args) do
    g = Graph.from_content(ex.instance)
    source = Map.fetch!(args, "source")
    target = Map.get(args, "target")
    res = ShortestPath.dijkstra(g, source, target: target)
    length_val = if target, do: res.length, else: Map.fetch!(res.dist, List.last(g.vertices))

    %{
      "trace" => res.table_rows,
      "path" => res.path || res.fixed_order,
      "fixed_order" => res.fixed_order,
      "tree" => res.tree_tokens,
      "length" => length_val
    }
  end

  def outputs("bidirectional_dijkstra", ex, args) do
    res =
      ShortestPath.bidirectional(
        ex.instance,
        Map.fetch!(args, "source"),
        Map.fetch!(args, "target")
      )

    %{
      "trace" => res.table_rows,
      "path" => res.path,
      "length" => res.length,
      "meeting_length" => res.meeting_length
    }
  end

  def outputs("astar", ex, args) do
    source = Map.fetch!(args, "source")
    target = Map.fetch!(args, "target")
    h = Map.fetch!(args, "h")
    astar_res = ShortestPath.astar(ex.instance, source, target, h)
    dijk_res = ShortestPath.dijkstra(ex.instance, source, target: target)

    %{
      "trace" => astar_res.table_rows,
      "path" => astar_res.path,
      "length" => astar_res.length,
      "dijkstra_fixed_order" => dijk_res.fixed_order
    }
  end

  def outputs("set_cover_reduction", ex, args) do
    u_input = Map.get(args, "U") || ex.instance
    mat = SetCover.to_matrix(u_input)
    red = SetCover.reduce(u_input)
    sol = SetCover.solve(u_input)

    %{
      "matrix" => mat.cells,
      "fixed_one" => red.fixed_one,
      "optimum" => sol.optimum
    }
  end

  def outputs("kruskal", ex, _args) do
    res = Mst.kruskal(ex.instance)

    %{
      "trace" => res.table_rows,
      "edges" => res.edges,
      "weight" => res.weight
    }
  end

  def outputs("prim", ex, args) do
    res = Mst.prim(ex.instance, Map.fetch!(args, "start"))

    %{
      "trace" => res.table_rows,
      "edges" => res.edges,
      "weight" => res.weight
    }
  end

  def outputs("transport_increasing_costs", ex, args) do
    res =
      Transportation.increasing_costs(
        Map.fetch!(args, "a"),
        Map.fetch!(args, "b"),
        ex.instance.cells,
        row_labels: ex.instance.rows,
        col_labels: ex.instance.cols
      )

    %{
      "chosen_cells" => res.chosen_cells,
      "plan" => res.plan,
      "cost" => res.cost
    }
  end

  def outputs("transport_vogel", ex, args) do
    res =
      Transportation.vogel(
        Map.fetch!(args, "a"),
        Map.fetch!(args, "b"),
        ex.instance.cells,
        row_labels: ex.instance.rows,
        col_labels: ex.instance.cols
      )

    %{
      "trace" => res.table_rows,
      "plan" => res.plan,
      "cost" => res.cost
    }
  end

  def outputs("ford_fulkerson", ex, args) do
    res =
      MaxFlow.ford_fulkerson(
        ex.instance,
        Map.fetch!(args, "source"),
        Map.fetch!(args, "sink"),
        order: Map.get(args, "order"),
        start_flow: Map.get(args, "start_flow") == true
      )

    %{
      "trace" => res.table_rows,
      "first_semi_path" => hd(res.trace).semi_path_vertices,
      "cut" => res.cut,
      "value" => res.value,
      "cut_capacity" => res.cut_capacity
    }
  end

  def outputs("euler_circuit", ex, args) do
    res = Euler.circuit(ex.instance, Map.fetch!(args, "start"))

    %{
      "first_subcircuit" => res.first_subcircuit,
      "circuit" => res.circuit
    }
  end

  def outputs("chinese_postman", ex, args) do
    res = Postman.solve(ex.instance, start: Map.get(args, "start"))

    %{
      "odd" => res.odd,
      "duplicated_edges" => res.duplicated_edges,
      "matchings_table" => res.matchings_table,
      "cost" => res.cost,
      "tour" => res.tour
    }
  end

  def outputs("one_tree", ex, args) do
    case Map.get(args, "s") do
      s when is_binary(s) ->
        res = Tsp.one_tree(ex.instance, s)
        %{"edges" => res.edges, "bound" => res.bound}

      nil ->
        best = Tsp.best_one_tree(ex.instance)

        %{
          "table" => best.table_rows,
          "bound" => best.best_bound,
          "edges" => best.best_edges
        }
    end
  end

  def outputs("nearest_neighbor", ex, args) do
    res = Tsp.nearest_neighbor(ex.instance, Map.fetch!(args, "start"))
    %{"tour" => res.tour, "length" => res.length}
  end

  def outputs(solver_id, ex, args) when solver_id in ["two_opt", "two_opt_gain"] do
    res = Tsp.two_opt(ex.instance, Map.fetch!(args, "tour"))
    after_res = if res.improved?, do: Tsp.two_opt(ex.instance, res.new_tour), else: res

    %{
      "removed_edges" => res.removed_edges,
      "added_edges" => res.added_edges,
      "gain" => res.gain,
      "tour" => res.new_tour,
      "new_length" => res.new_length,
      "after_best_raw_gain" => after_res.best_raw_gain
    }
  end

  def outputs(solver_id, ex, args) when solver_id in ["savings", "savings_routes"] do
    res =
      Vrp.savings(
        ex.instance,
        Map.fetch!(args, "demands"),
        Map.fetch!(args, "capacity"),
        depot: Map.get(args, "depot", "0")
      )

    base = %{
      "merged_pairs" => res.merged_pairs,
      "clusters" => res.clusters,
      "length" => res.length
    }

    case Map.get(args, "saving_pair") do
      [u, v] ->
        token = Graph.format_undirected_pair(to_string(u), to_string(v))
        Map.put(base, "saving", Map.fetch!(res.savings_map, token))

      _ ->
        base
    end
  end

  def outputs(unknown, _ex, _args) do
    raise ArgumentError, "unknown solver id #{inspect(unknown)}"
  end

  # ---------- Part Resolution (Explicit Field Map vs Legacy List) ----------

  defp resolve_parts(solver_id, ex, args, part_map) when is_map(part_map) do
    out = outputs(solver_id, ex, args)

    entries =
      Enum.map(part_map, fn {pid, field_name} ->
        pid_str = to_string(pid)
        part = fetch_part!(ex, pid_str)
        val = Map.fetch!(out, to_string(field_name))
        {part, {part.id, val}}
      end)

    {Enum.map(entries, &elem(&1, 0)), Map.new(entries, &elem(&1, 1))}
  end

  defp resolve_parts(solver_id, ex, args, part_ids) when is_list(part_ids) do
    target_parts =
      if part_ids == [] do
        Enum.reject(ex.parts, &(&1.answer.kind == :self_check))
      else
        Enum.map(part_ids, &fetch_part!(ex, &1))
      end

    out = outputs(solver_id, ex, args)
    computed = infer_part_answers(solver_id, out, target_parts)
    {target_parts, computed}
  end

  defp fetch_part!(ex, pid) do
    Enum.find(ex.parts, &(&1.id == pid)) ||
      raise ArgumentError, "exercise #{ex.id} verify references unknown part #{inspect(pid)}"
  end

  defp infer_part_answers("dijkstra", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :table -> out["trace"]
          :sequence -> out["path"]
          :set -> out["tree"]
          :number -> out["length"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers("bidirectional_dijkstra", out, parts) do
    {pairs, _} =
      Enum.map_reduce(parts, 0, fn p, num_idx ->
        case p.answer.kind do
          :table ->
            {{p.id, out["trace"]}, num_idx}

          :sequence ->
            {{p.id, out["path"]}, num_idx}

          :number ->
            {{p.id, if(num_idx == 0, do: out["length"], else: out["meeting_length"])},
             num_idx + 1}
        end
      end)

    Map.new(pairs)
  end

  defp infer_part_answers("astar", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :table ->
            out["trace"]

          :sequence ->
            if String.contains?(p.prompt.en, "Dijkstra"),
              do: out["dijkstra_fixed_order"],
              else: out["path"]

          :number ->
            out["length"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers("set_cover_reduction", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :matrix -> out["matrix"]
          :set -> out["fixed_one"]
          :number -> out["optimum"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers(solver_id, out, parts) when solver_id in ["kruskal", "prim"] do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :table -> out["trace"]
          :set -> out["edges"]
          :number -> out["weight"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers("transport_increasing_costs", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :sequence -> out["chosen_cells"]
          :matrix -> out["plan"]
          :number -> out["cost"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers("transport_vogel", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :table -> out["trace"]
          :matrix -> out["plan"]
          :number -> out["cost"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers("ford_fulkerson", out, parts) do
    {pairs, _} =
      Enum.map_reduce(parts, 0, fn p, num_idx ->
        case p.answer.kind do
          :table ->
            {{p.id, out["trace"]}, num_idx}

          :sequence ->
            {{p.id, out["first_semi_path"]}, num_idx}

          :set ->
            {{p.id, out["cut"]}, num_idx}

          :number ->
            {{p.id, if(num_idx == 0, do: out["value"], else: out["cut_capacity"])}, num_idx + 1}
        end
      end)

    Map.new(pairs)
  end

  defp infer_part_answers("euler_circuit", out, parts) do
    seq_count = Enum.count(parts, &(&1.answer.kind == :sequence))

    {pairs, _} =
      Enum.map_reduce(parts, 0, fn p, seq_idx ->
        val =
          if seq_count > 1 and seq_idx == 0,
            do: out["first_subcircuit"],
            else: out["circuit"]

        {{p.id, val}, seq_idx + 1}
      end)

    Map.new(pairs)
  end

  defp infer_part_answers("chinese_postman", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :set ->
            if p.answer.undirected_pairs == true, do: out["duplicated_edges"], else: out["odd"]

          :table ->
            out["matchings_table"]

          :number ->
            out["cost"]

          :sequence ->
            out["tour"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers("one_tree", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :table -> out["table"]
          :set -> out["edges"]
          :number -> out["bound"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers("nearest_neighbor", out, parts) do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :sequence -> out["tour"]
          :number -> out["length"]
        end

      {p.id, val}
    end)
  end

  defp infer_part_answers(solver_id, out, parts) when solver_id in ["two_opt", "two_opt_gain"] do
    {pairs, _} =
      Enum.map_reduce(parts, 0, fn p, num_idx ->
        case p.answer.kind do
          :set ->
            {{p.id, out["removed_edges"]}, num_idx}

          :sequence ->
            {{p.id, out["tour"]}, num_idx}

          :number ->
            val =
              case num_idx do
                0 -> out["gain"]
                1 -> out["new_length"]
                _ -> out["after_best_raw_gain"]
              end

            {{p.id, val}, num_idx + 1}
        end
      end)

    Map.new(pairs)
  end

  defp infer_part_answers(solver_id, out, parts)
       when solver_id in ["savings", "savings_routes"] do
    Map.new(parts, fn p ->
      val =
        case p.answer.kind do
          :set ->
            if p.answer.undirected_pairs == true, do: out["merged_pairs"], else: out["clusters"]

          :number ->
            if Map.has_key?(out, "saving") and String.contains?(p.prompt.en, "saving") do
              out["saving"]
            else
              out["length"]
            end
        end

      {p.id, val}
    end)
  end
end
