defmodule NetLab.Solvers do
  @moduledoc """
  Unified dispatcher for verifying static exercises (`exercise.verify`) against
  the pure Elixir solvers in `NetLab.Solvers.*`.

  Supports all solver IDs listed in `docs/PROBLEM_CATALOG.md`:
    * `"dijkstra"`
    * `"bidirectional_dijkstra"`
    * `"astar"`
    * `"set_cover_reduction"`
    * `"kruskal"`
    * `"prim"`
    * `"transport_increasing_costs"`
    * `"transport_vogel"`
    * `"ford_fulkerson"`
    * `"euler_circuit"`
    * `"chinese_postman"`
    * `"one_tree"`
    * `"nearest_neighbor"`
    * `"two_opt"` / `"two_opt_gain"`
    * `"savings"` / `"savings_routes"`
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

  @doc """
  Verifies all listed `verify.parts` of a static `%Exercise{}` against its declared
  solver, returning `{:ok, checked_part_ids}` or `{:error, mismatches}`.
  """
  @spec verify_exercise(Exercise.t()) ::
          {:ok, [String.t()]} | {:error, [map()]}
  def verify_exercise(%Exercise{verify: nil}), do: {:ok, []}

  def verify_exercise(%Exercise{verify: %{solver: solver_id, args: args, parts: part_ids}} = ex) do
    target_parts =
      if part_ids == [] do
        Enum.reject(ex.parts, &(&1.answer.kind == :self_check))
      else
        Enum.map(part_ids, fn pid ->
          Enum.find(ex.parts, &(&1.id == pid)) ||
            raise ArgumentError,
                  "exercise #{ex.id} verify references unknown part #{inspect(pid)}"
        end)
      end

    computed_by_part = compute_part_answers(solver_id, ex, args, target_parts)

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

  defp compute_part_answers("dijkstra", ex, args, parts) do
    g = Graph.from_content(ex.instance)
    source = Map.fetch!(args, "source")
    target = Map.get(args, "target")
    res = ShortestPath.dijkstra(g, source, target: target)

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :table ->
            res.table_rows

          :sequence ->
            res.path || res.fixed_order

          :set ->
            res.tree_tokens

          :number ->
            if target do
              res.length
            else
              Map.fetch!(res.dist, List.last(g.vertices))
            end
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("bidirectional_dijkstra", ex, args, parts) do
    res =
      ShortestPath.bidirectional(
        ex.instance,
        Map.fetch!(args, "source"),
        Map.fetch!(args, "target")
      )

    {pairs, _num_idx} =
      Enum.map_reduce(parts, 0, fn part, num_idx ->
        case part.answer.kind do
          :table ->
            {{part.id, res.table_rows}, num_idx}

          :sequence ->
            {{part.id, res.path}, num_idx}

          :number ->
            num_val = if num_idx == 0, do: res.length, else: res.meeting_length
            {{part.id, num_val}, num_idx + 1}
        end
      end)

    Map.new(pairs)
  end

  defp compute_part_answers("astar", ex, args, parts) do
    source = Map.fetch!(args, "source")
    target = Map.fetch!(args, "target")
    h = Map.fetch!(args, "h")
    astar_res = ShortestPath.astar(ex.instance, source, target, h)
    dijk_res = ShortestPath.dijkstra(ex.instance, source, target: target)

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :table ->
            astar_res.table_rows

          :sequence ->
            if String.contains?(part.prompt.en, "Dijkstra") do
              dijk_res.fixed_order
            else
              astar_res.path
            end

          :number ->
            astar_res.length
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("set_cover_reduction", ex, args, parts) do
    u_input = Map.get(args, "U") || ex.instance
    mat = SetCover.to_matrix(u_input)
    red = SetCover.reduce(u_input)
    sol = SetCover.solve(u_input)

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :matrix -> mat.cells
          :set -> red.fixed_one
          :number -> sol.optimum
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("kruskal", ex, _args, parts) do
    res = Mst.kruskal(ex.instance)

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :table -> res.table_rows
          :set -> res.edges
          :number -> res.weight
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("prim", ex, args, parts) do
    res = Mst.prim(ex.instance, Map.fetch!(args, "start"))

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :table -> res.table_rows
          :set -> res.edges
          :number -> res.weight
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("transport_increasing_costs", ex, args, parts) do
    res =
      Transportation.increasing_costs(
        Map.fetch!(args, "a"),
        Map.fetch!(args, "b"),
        ex.instance.cells,
        row_labels: ex.instance.rows,
        col_labels: ex.instance.cols
      )

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :sequence -> res.chosen_cells
          :matrix -> res.plan
          :number -> res.cost
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("transport_vogel", ex, args, parts) do
    res =
      Transportation.vogel(
        Map.fetch!(args, "a"),
        Map.fetch!(args, "b"),
        ex.instance.cells,
        row_labels: ex.instance.rows,
        col_labels: ex.instance.cols
      )

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :table -> res.table_rows
          :matrix -> res.plan
          :number -> res.cost
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("ford_fulkerson", ex, args, parts) do
    res =
      MaxFlow.ford_fulkerson(
        ex.instance,
        Map.fetch!(args, "source"),
        Map.fetch!(args, "sink"),
        order: Map.get(args, "order"),
        start_flow: Map.get(args, "start_flow") == true
      )

    {pairs, _num_idx} =
      Enum.map_reduce(parts, 0, fn part, num_idx ->
        case part.answer.kind do
          :table ->
            {{part.id, res.table_rows}, num_idx}

          :sequence ->
            {{part.id, hd(res.trace).semi_path_vertices}, num_idx}

          :set ->
            {{part.id, res.cut}, num_idx}

          :number ->
            num_val = if num_idx == 0, do: res.value, else: res.cut_capacity
            {{part.id, num_val}, num_idx + 1}
        end
      end)

    Map.new(pairs)
  end

  defp compute_part_answers("euler_circuit", ex, args, parts) do
    res = Euler.circuit(ex.instance, Map.fetch!(args, "start"))
    seq_count = Enum.count(parts, &(&1.answer.kind == :sequence))

    {pairs, _seq_idx} =
      Enum.map_reduce(parts, 0, fn part, seq_idx ->
        case part.answer.kind do
          :sequence ->
            seq_val =
              if seq_count > 1 and seq_idx == 0 do
                res.first_subcircuit
              else
                res.circuit
              end

            {{part.id, seq_val}, seq_idx + 1}
        end
      end)

    Map.new(pairs)
  end

  defp compute_part_answers("chinese_postman", ex, args, parts) do
    res = Postman.solve(ex.instance, start: Map.get(args, "start"))

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :set ->
            if part.answer.undirected_pairs == true do
              res.duplicated_edges
            else
              res.odd
            end

          :table ->
            res.matchings_table

          :number ->
            res.cost

          :sequence ->
            res.tour
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers("one_tree", ex, args, parts) do
    case Map.get(args, "s") do
      s when is_binary(s) ->
        res = Tsp.one_tree(ex.instance, s)

        Map.new(parts, fn part ->
          val =
            case part.answer.kind do
              :set -> res.edges
              :number -> res.bound
            end

          {part.id, val}
        end)

      nil ->
        best = Tsp.best_one_tree(ex.instance)

        Map.new(parts, fn part ->
          val =
            case part.answer.kind do
              :table -> best.table_rows
              :number -> best.best_bound
              :set -> best.best_edges
            end

          {part.id, val}
        end)
    end
  end

  defp compute_part_answers("nearest_neighbor", ex, args, parts) do
    res = Tsp.nearest_neighbor(ex.instance, Map.fetch!(args, "start"))

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :sequence -> res.tour
          :number -> res.length
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers(solver_id, ex, args, parts)
       when solver_id in ["two_opt", "two_opt_gain"] do
    tour = Map.fetch!(args, "tour")
    res = Tsp.two_opt(ex.instance, tour)
    after_res = if res.improved?, do: Tsp.two_opt(ex.instance, res.new_tour), else: res

    {pairs, _num_idx} =
      Enum.map_reduce(parts, 0, fn part, num_idx ->
        case part.answer.kind do
          :set ->
            {{part.id, res.removed_edges}, num_idx}

          :sequence ->
            {{part.id, res.new_tour}, num_idx}

          :number ->
            num_val =
              case num_idx do
                0 -> res.gain
                1 -> res.new_length
                _ -> after_res.best_raw_gain
              end

            {{part.id, num_val}, num_idx + 1}
        end
      end)

    Map.new(pairs)
  end

  defp compute_part_answers(solver_id, ex, args, parts)
       when solver_id in ["savings", "savings_routes"] do
    demands = Map.fetch!(args, "demands")
    capacity = Map.fetch!(args, "capacity")
    depot = Map.get(args, "depot", "0")
    res = Vrp.savings(ex.instance, demands, capacity, depot: depot)

    saving_pair_token =
      case Map.get(args, "saving_pair") do
        [u, v] -> Graph.format_undirected_pair(to_string(u), to_string(v))
        _ -> nil
      end

    Map.new(parts, fn part ->
      val =
        case part.answer.kind do
          :set ->
            if part.answer.undirected_pairs == true do
              res.merged_pairs
            else
              res.clusters
            end

          :number ->
            if saving_pair_token && String.contains?(part.prompt.en, "saving") do
              Map.fetch!(res.savings_map, saving_pair_token)
            else
              res.length
            end
        end

      {part.id, val}
    end)
  end

  defp compute_part_answers(unknown, _ex, _args, _parts) do
    raise ArgumentError, "unknown solver id #{inspect(unknown)}"
  end
end
