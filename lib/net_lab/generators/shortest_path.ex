defmodule NetLab.Generators.ShortestPath do
  @moduledoc """
  Seeded problem generator builder for shortest-path exercises (`dijkstra_trace`).
  """

  @behaviour NetLab.Generators.Builder

  import NetLab.Generators.Helpers

  alias NetLab.Content.Instance
  alias NetLab.Solvers.Graph, as: SGraph
  alias NetLab.Solvers.ShortestPath

  @impl true
  def supported_generators, do: ["dijkstra_trace"]

  @impl true
  def build("dijkstra_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 6}, 3, 10)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {1, 9}, 1, 100)
    {ex_lo, ex_hi} = parse_int_pair!(params, "extra_edges", {2, 4}, 1, 15)
    stop_mode = Map.get(params, "stop", "target")
    unique_ties? = Map.get(params, "unique_ties", true) == true
    dir_param = Map.get(params, "directed", "random")

    if stop_mode not in ["target", "all"] do
      raise ArgumentError, "invalid dijkstra_trace stop param: #{inspect(stop_mode)}"
    end

    search_valid(rng, default_max_attempts(), fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)

      {directed, r2} =
        case dir_param do
          b when is_boolean(b) ->
            {b, r1}

          "random" ->
            {pick, rx} = :rand.uniform_s(2, r1)
            {pick == 1, rx}

          other ->
            raise ArgumentError, "invalid directed param: #{inspect(other)}"
        end

      {extra_count, r3} = rand_between(ex_lo, ex_hi, r2)
      vertices = Enum.map(1..n, &Integer.to_string/1)
      source = "1"
      target = if stop_mode == "target", do: Integer.to_string(n), else: nil

      {edges, r4} = build_reachable_network(vertices, directed, extra_count, {w_lo, w_hi}, r3)
      c_graph = build_layered_content_graph(directed, vertices, edges)
      res = ShortestPath.dijkstra(c_graph, source, target: target)

      all_reachable? =
        if stop_mode == "all" do
          Enum.all?(vertices, &(Map.get(res.dist, &1, :inf) != :inf))
        else
          not is_nil(res.path) and length(res.path) >= 3
        end

      ties_ok? =
        if unique_ties? do
          dijkstra_unique_choices?(c_graph, source, target) and
            target_stop_unambiguous?(c_graph, res, target)
        else
          true
        end

      if all_reachable? and ties_ok? do
        {:ok, dijkstra_payload(c_graph, res, source, target, directed), r4}
      else
        {:retry, r4}
      end
    end)
  end

  defp dijkstra_payload(c_graph, res, source, target, directed) do
    dir_word =
      if directed do
        %{en: "directed", es: "dirigida"}
      else
        %{en: "undirected", es: "no dirigida"}
      end

    placeholders =
      %{
        "source" => %{en: source, es: source},
        "directed_word" => dir_word
      }
      |> then(fn m ->
        if target, do: Map.put(m, "target", %{en: target, es: target}), else: m
      end)

    order_str = Enum.join(res.fixed_order, ", ")
    path_str = if res.path, do: Enum.join(res.path, " - "), else: ""

    base_solutions = %{
      "trace" => %{
        key: %{
          en: "Vertices fixed in order: $#{order_str}$.",
          es: "Vértices fijados en orden: $#{order_str}$."
        },
        full: %{
          en: format_dijkstra_full(res.trace, :en),
          es: format_dijkstra_full(res.trace, :es)
        }
      },
      "tree" => %{
        key: %{
          en: "Shortest-path tree arcs: $#{format_latex_set(res.tree_tokens)}$.",
          es: "Arcos del árbol de caminos más cortos: $#{format_latex_set(res.tree_tokens)}$."
        },
        full: %{
          en: "Collect $(p(k), k)$ for every vertex $k \\ne #{source}$ using final predecessors.",
          es:
            "Tomar $(p(k), k)$ para cada vértice $k \\ne #{source}$ con los predecesores definitivos."
        }
      }
    }

    solutions =
      if target do
        Map.merge(base_solutions, %{
          "path" => %{
            key: %{
              en: "Shortest path: $#{path_str}$ (length $#{res.length}$).",
              es: "Camino más corto: $#{path_str}$ (longitud $#{res.length}$)."
            },
            full: %{
              en: "Read predecessors backwards from $#{target}$ to $#{source}$: $#{path_str}$.",
              es: "Leer los predecesores hacia atrás de $#{target}$ a $#{source}$: $#{path_str}$."
            }
          },
          "length" => %{
            key: %{
              en: "$d(#{target}) = #{res.length}$.",
              es: "$d(#{target}) = #{res.length}$."
            },
            full: %{
              en:
                "Final distance label of destination $#{target}$ when fixed is $#{res.length}$.",
              es: "La etiqueta definitiva del destino $#{target}$ al fijarse es $#{res.length}$."
            }
          }
        })
      else
        base_solutions
      end

    %{
      instance: %Instance{kind: :graph, graph: c_graph},
      placeholders: placeholders,
      answers: %{
        "trace" => %{
          value: res.table_rows,
          columns: res.columns,
          column_types: res.column_types
        },
        "path" => %{value: res.path || []},
        "length" => %{value: res.length || 0},
        "tree" => %{value: res.tree_tokens}
      },
      solutions: solutions,
      default_why: nil
    }
  end

  defp dijkstra_unique_choices?(c_graph, source, target) do
    sg = SGraph.from_content(c_graph)
    res_order = ShortestPath.dijkstra(sg, source, target: target, tie_break: :vertex_order)

    Enum.all?(res_order.trace, fn row ->
      case row.r do
        [] ->
          true

        r_vs ->
          labels = Enum.map(r_vs, &Map.fetch!(row.d, &1))
          min_l = Enum.min(labels)
          Enum.count(labels, &(&1 == min_l)) == 1
      end
    end) and no_equal_relaxation_ties?(sg, res_order)
  end

  defp no_equal_relaxation_ties?(sg, res) do
    Enum.all?(sg.vertices, fn v ->
      d_v = Map.get(res.dist, v, :inf)

      if v == hd(res.fixed_order) or d_v == :inf do
        true
      else
        incoming_matches =
          SGraph.incoming(sg, v)
          |> Enum.count(fn {u, w} ->
            d_u = Map.get(res.dist, u, :inf)
            is_number(d_u) and d_u + w == d_v
          end)

        incoming_matches <= 1
      end
    end)
  end

  defp target_stop_unambiguous?(_c_graph, _res, nil), do: true

  defp target_stop_unambiguous?(c_graph, res_no_relax, target) do
    res_relax =
      ShortestPath.dijkstra(c_graph, hd(res_no_relax.fixed_order),
        target: target,
        relax_target: true
      )

    res_no_relax.table_rows == res_relax.table_rows
  end

  defp format_dijkstra_full(trace, :en) do
    trace
    |> Enum.map(fn r ->
      "#{r.iteration}. Fix $#{r.chosen}$ ($d = #{Map.fetch!(r.d, r.chosen)}$): $R = #{format_latex_set(r.r)}$, $S = #{format_latex_set(r.s)}$."
    end)
    |> Enum.join("\n")
  end

  defp format_dijkstra_full(trace, :es) do
    trace
    |> Enum.map(fn r ->
      "#{r.iteration}. Fijar $#{r.chosen}$ ($d = #{Map.fetch!(r.d, r.chosen)}$): $R = #{format_latex_set(r.r)}$, $S = #{format_latex_set(r.s)}$."
    end)
    |> Enum.join("\n")
  end
end
