defmodule NetLab.Generators.FlowAndTransport do
  @moduledoc """
  Seeded problem generator builder for transportation heuristics (`transport_increasing`,
  `transport_vogel`) and maximum flow (`ford_fulkerson_trace`).
  """

  @behaviour NetLab.Generators.Builder

  import NetLab.Generators.Helpers

  alias NetLab.Content.Instance
  alias NetLab.Solvers.{MaxFlow, ShortestPath, Transportation}
  alias NetLab.Solvers.Graph, as: SGraph

  @impl true
  def supported_generators,
    do: ["transport_increasing", "transport_vogel", "ford_fulkerson_trace"]

  @impl true
  def build("transport_increasing", params, rng) do
    build_transportation(:increasing, params, rng)
  end

  def build("transport_vogel", params, rng) do
    build_transportation(:vogel, params, rng)
  end

  def build("ford_fulkerson_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 6}, 4, 9)
    {a_lo, a_hi} = parse_int_pair!(params, "arcs", {7, 10}, 5, 18)
    {c_lo, c_hi} = parse_int_pair!(params, "capacities", {1, 9}, 1, 50)
    {it_lo, it_hi} = parse_int_pair!(params, "iterations", {2, 4}, 1, 8)

    search_valid(rng, default_max_attempts() * 2, fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      {m_arcs, r2} = rand_between(a_lo, a_hi, r1)
      k_mid = n - 2
      mid_vs = Enum.map(1..k_mid, &Integer.to_string/1)
      vertices = ["q"] ++ mid_vs ++ ["s"]

      {edges, r3} = random_flow_arcs(vertices, m_arcs, {c_lo, c_hi}, r2)
      c_graph = build_flow_content_graph(vertices, edges)
      sg = SGraph.from_content(c_graph)
      res = MaxFlow.ford_fulkerson(sg, "q", "s", order: vertices)
      iters = length(res.trace)

      if SGraph.connected?(sg) and all_on_qs_walk?(sg, "q", "s") and res.value > 0 and
           iters >= it_lo and iters <= it_hi do
        cut_str = Enum.join(res.cut, ", ")
        order_str = Enum.join(vertices, ", ")

        {:ok,
         %{
           instance: %Instance{
             kind: :graph,
             graph: c_graph,
             caption: %{
               en:
                 "Arc capacities $u_{ij}$ (all lower bounds $l_{ij} = 0$; vertex order: $#{order_str}$)",
               es:
                 "Capacidades $u_{ij}$ (todas las cotas inferiores $l_{ij} = 0$; orden de vértices: $#{order_str}$)"
             }
           },
           placeholders: %{},
           answers: %{
             "trace" => %{
               value: res.table_rows,
               columns: res.columns,
               column_types: res.column_types
             },
             "cut" => %{value: res.cut},
             "value" => %{value: res.value}
           },
           solutions: %{
             "trace" => %{
               key: %{
                 en: "#{iters} augmentations reach maximum flow $#{res.value}$.",
                 es: "#{iters} aumentos alcanzan el flujo máximo $#{res.value}$."
               },
               full: %{
                 en: format_ff_trace(res.trace, :en),
                 es: format_ff_trace(res.trace, :es)
               }
             },
             "cut" => %{
               key: %{
                 en: "Minimum cut $S = \\{#{cut_str}\\}$ with capacity $#{res.cut_capacity}$.",
                 es: "Corte mínimo $S = \\{#{cut_str}\\}$ con capacidad $#{res.cut_capacity}$."
               },
               full: %{
                 en:
                   "When no further vertex can be labelled, the labelled set $S$ has capacity $c(S, \\bar S) = #{res.cut_capacity} = #{res.value}$.",
                 es:
                   "Cuando no se puede etiquetar ningún vértice más, el conjunto etiquetado $S$ tiene capacidad $c(S, \\bar S) = #{res.cut_capacity} = #{res.value}$."
               }
             },
             "value" => %{
               key: %{en: "Maximum flow $= #{res.value}$.", es: "Flujo máximo $= #{res.value}$."},
               full: %{
                 en:
                   "Matches the minimum cut capacity $#{res.cut_capacity}$ by the max-flow min-cut theorem.",
                 es:
                   "Coincide con la capacidad del corte mínimo $#{res.cut_capacity}$ por el teorema de flujo máximo y corte mínimo."
               }
             }
           },
           default_why: %{
             prompt: %{
               en:
                 "Why does the set of labelled vertices $S$ at termination certify that the flow is maximal?",
               es:
                 "¿Por qué el conjunto de vértices etiquetados $S$ al terminar certifica que el flujo es máximo?"
             },
             answer: %{
               en:
                 "Every forward arc leaving $S$ is saturated ($x_{ij} = u_{ij}$) and every backward arc entering $S$ is at its lower bound ($x_{ji} = 0$), so the flow value equals the cut capacity $c(S, \\bar S)$, which no feasible flow can exceed.",
               es:
                 "Todo arco hacia adelante que sale de $S$ está saturado ($x_{ij} = u_{ij}$) y todo arco hacia atrás que entra en $S$ está en su cota inferior ($x_{ji} = 0$), así que el valor del flujo iguala la capacidad del corte $c(S, \\bar S)$, que ningún flujo factible puede superar."
             }
           }
         }, r3}
      else
        {:retry, r3}
      end
    end)
  end

  defp build_transportation(mode, params, rng) do
    {s_lo, s_hi} = parse_int_pair!(params, "suppliers", {3, 3}, 2, 5)
    {d_lo, d_hi} = parse_int_pair!(params, "demanders", {3, 4}, 2, 5)
    {c_lo, c_hi} = parse_int_pair!(params, "costs", {2, 30}, 1, 200)
    {q_lo, q_hi} = parse_int_pair!(params, "quantities", {10, 60}, 5, 500)
    distinct_costs? = Map.get(params, "distinct_costs", true) == true
    no_regret_ties? = Map.get(params, "no_regret_ties", false) == true

    search_valid(rng, default_max_attempts() * 3, fn r0 ->
      {m, r1} = rand_between(s_lo, s_hi, r0)
      {n, r2} = rand_between(d_lo, d_hi, r1)

      if distinct_costs? and c_hi - c_lo + 1 < m * n do
        raise ArgumentError, "cost range too narrow for #{m * n} distinct transport costs"
      end

      {a, b, r3} = random_balanced_supplies_demands(m, n, {q_lo, q_hi}, r2)
      {costs, r4} = random_cost_grid(m, n, {c_lo, c_hi}, distinct_costs?, r3)

      rows = Enum.map(1..m, &Integer.to_string/1)
      cols = Enum.map((m + 1)..(m + n), &Integer.to_string/1)

      ties_ok? =
        if mode == :vogel and no_regret_ties? do
          vogel_regrets_strictly_unique?(a, b, costs)
        else
          true
        end

      if ties_ok? do
        a_tex =
          rows
          |> Enum.zip(a)
          |> Enum.map(fn {r, val} -> "a_{#{r}} = #{val}" end)
          |> Enum.join(", ")

        b_tex =
          cols
          |> Enum.zip(b)
          |> Enum.map(fn {c, val} -> "b_{#{c}} = #{val}" end)
          |> Enum.join(", ")

        inst = %Instance{
          kind: :matrix,
          rows: rows,
          cols: cols,
          cells: costs,
          caption: %{
            en: "Unit costs $c_{ki}$ — Supplies: $#{a_tex}$; Demands: $#{b_tex}$",
            es: "Costos unitarios $c_{ki}$ — Ofertas: $#{a_tex}$; Demandas: $#{b_tex}$"
          }
        }

        extra_stmt = %{
          en: "Supplies: $#{a_tex}$. Demands: $#{b_tex}$.",
          es: "Ofertas: $#{a_tex}$. Demandas: $#{b_tex}$."
        }

        case mode do
          :increasing ->
            res = Transportation.increasing_costs(a, b, costs, row_labels: rows, col_labels: cols)
            cells_str = Enum.join(res.chosen_cells, ", ")

            {:ok,
             %{
               instance: inst,
               statement_suffix: extra_stmt,
               placeholders: %{},
               answers: %{
                 "plan" => %{value: res.plan},
                 "cost" => %{value: res.cost},
                 "cells" => %{value: res.chosen_cells}
               },
               solutions: %{
                 "plan" => %{
                   key: %{
                     en: "Allocation order: $#{cells_str}$.",
                     es: "Orden de asignación: $#{cells_str}$."
                   },
                   full: %{
                     en: format_transport_steps(res.trace, :en),
                     es: format_transport_steps(res.trace, :es)
                   }
                 },
                 "cost" => %{
                   key: %{
                     en: "Total transport cost $= #{res.cost}$.",
                     es: "Costo total de transporte $= #{res.cost}$."
                   },
                   full: %{
                     en: format_transport_cost_sum(res.trace, res.cost),
                     es: format_transport_cost_sum(res.trace, res.cost)
                   }
                 }
               },
               default_why: %{
                 prompt: %{
                   en:
                     "What does the cost $#{res.cost}$ tell you about the optimal transportation cost $z^*$?",
                   es:
                     "¿Qué indica el costo $#{res.cost}$ sobre el costo óptimo de transporte $z^*$?"
                 },
                 answer: %{
                   en:
                     "Because the heuristic constructs a feasible transport plan satisfying all supplies and demands, $#{res.cost}$ is an upper bound ($z^* \\le #{res.cost}$); proving optimality requires a dual/stepping-stone test.",
                   es:
                     "Como la heurística construye un plan factible que cumple todas las ofertas y demandas, $#{res.cost}$ es una cota superior ($z^* \\le #{res.cost}$); demostrar optimalidad requiere una prueba adicional."
                 }
               }
             }, r4}

          :vogel ->
            res = Transportation.vogel(a, b, costs, row_labels: rows, col_labels: cols)
            cols_desc = Enum.join(res.columns, ", ")

            {:ok,
             %{
               instance: inst,
               statement_suffix: extra_stmt,
               placeholders: %{},
               answers: %{
                 "trace" => %{
                   value: res.table_rows,
                   columns: res.columns,
                   column_types: res.column_types
                 },
                 "plan" => %{value: res.plan},
                 "cost" => %{value: res.cost}
               },
               solutions: %{
                 "trace" => %{
                   key: %{
                     en: "#{length(res.table_rows)} regret steps (columns: #{cols_desc}).",
                     es:
                       "#{length(res.table_rows)} pasos con arrepentimiento (columnas: #{cols_desc})."
                   },
                   full: %{
                     en: format_transport_steps(res.all_steps, :en),
                     es: format_transport_steps(res.all_steps, :es)
                   }
                 },
                 "cost" => %{
                   key: %{
                     en: "Vogel plan cost $= #{res.cost}$.",
                     es: "Costo del plan de Vogel $= #{res.cost}$."
                   },
                   full: %{
                     en: format_transport_cost_sum(res.all_steps, res.cost),
                     es: format_transport_cost_sum(res.all_steps, res.cost)
                   }
                 }
               },
               default_why: %{
                 prompt: %{
                   en:
                     "Why must all row and column regrets be recomputed after blocking a row or column in Vogel's method?",
                   es:
                     "¿Por qué deben recalcularse todos los arrepentimientos tras bloquear una fila o columna en el método de Vogel?"
                 },
                 answer: %{
                   en:
                     "Blocking a row or column removes its cells from consideration; if one of those cells was the smallest or second smallest in another open line, that line's penalty for missing its best remaining cell changes immediately.",
                   es:
                     "Bloquear una fila o columna elimina sus celdas; si alguna era el menor o segundo menor costo de otra línea abierta, la penalización por perder la mejor celda restante de esa línea cambia de inmediato."
                 }
               }
             }, r4}
        end
      else
        {:retry, r4}
      end
    end)
  end

  defp all_on_qs_walk?(sg, q, s) do
    fwd = ShortestPath.dijkstra(sg, q)

    Enum.all?(sg.vertices, fn v ->
      Map.get(fwd.dist, v, :inf) != :inf and
        (v == s or ShortestPath.dijkstra(sg, v, target: s).length != nil)
    end)
  end

  defp vogel_regrets_strictly_unique?(a, b, costs) do
    res = Transportation.vogel(a, b, costs)

    Enum.all?(res.trace, fn step ->
      nums =
        (step.row_regrets ++ step.col_regrets)
        |> Enum.filter(&is_number/1)

      max_r = Enum.max(nums)
      Enum.count(nums, &(&1 == max_r)) == 1
    end)
  end

  defp random_flow_arcs(vertices, m_arcs, {c_lo, c_hi}, rng) do
    indexed = Enum.with_index(vertices)

    candidates =
      for {u, i} <- indexed,
          {v, j} <- indexed,
          u != v,
          u != "s",
          v != "q",
          not (u == "q" and v == "s"),
          j >= i - 1 do
        {u, v}
      end

    {shuffled, rng} = shuffle_s(candidates, rng)

    {chosen_pairs, _seen_undir} =
      Enum.reduce_while(shuffled, {[], MapSet.new()}, fn {u, v}, {acc, seen} ->
        undir = SGraph.format_undirected_pair(u, v)

        cond do
          length(acc) >= m_arcs ->
            {:halt, {acc, seen}}

          MapSet.member?(seen, undir) ->
            {:cont, {acc, seen}}

          true ->
            {:cont, {[{u, v} | acc], MapSet.put(seen, undir)}}
        end
      end)

    {edges, rng} =
      chosen_pairs
      |> Enum.reverse()
      |> Enum.reduce({[], rng}, fn {u, v}, {acc, r0} ->
        {cap, r1} = rand_between(c_lo, c_hi, r0)
        {[%{u: u, v: v, l: 0, c: cap, x: 0} | acc], r1}
      end)

    {edges, rng}
  end

  defp random_balanced_supplies_demands(m, n, {q_lo, q_hi}, rng) do
    step = 5
    lo_u = max(1, div(q_lo, step))
    hi_u = max(lo_u + 1, div(q_hi, step))

    cell_lo = max(1, div(lo_u, 2))
    cell_hi = max(cell_lo + 2, div(hi_u, max(m, n)) + 2)

    {grid_rev, rng} =
      Enum.reduce(1..m, {[], rng}, fn _, {acc, r0} ->
        {row, r1} =
          Enum.reduce(1..n, {[], r0}, fn _, {c_acc, rc} ->
            {u, rc2} = rand_between(cell_lo, cell_hi, rc)
            {[u * step | c_acc], rc2}
          end)

        {[Enum.reverse(row) | acc], r1}
      end)

    grid = Enum.reverse(grid_rev)
    a = Enum.map(grid, &Enum.sum/1)

    b =
      for c <- 0..(n - 1) do
        Enum.reduce(grid, 0, fn row, acc -> acc + Enum.at(row, c) end)
      end

    {a, b, rng}
  end

  defp random_cost_grid(m, n, {c_lo, c_hi}, distinct?, rng) do
    total = m * n

    {pool, rng} =
      if distinct? do
        {ws, rx} = Enum.to_list(c_lo..c_hi) |> shuffle_s(rng)
        {Enum.take(ws, total), rx}
      else
        Enum.reduce(1..total, {[], rng}, fn _, {acc, r0} ->
          {w, r1} = rand_between(c_lo, c_hi, r0)
          {[w | acc], r1}
        end)
      end

    {Enum.chunk_every(pool, n), rng}
  end

  defp format_transport_steps(steps, :en) do
    steps
    |> Enum.with_index(1)
    |> Enum.map(fn {s, idx} ->
      "#{idx}. Cell $#{s.cell}$ (unit cost $#{s.unit_cost}$): allocate $#{s.amount}$."
    end)
    |> Enum.join("\n")
  end

  defp format_transport_steps(steps, :es) do
    steps
    |> Enum.with_index(1)
    |> Enum.map(fn {s, idx} ->
      "#{idx}. Celda $#{s.cell}$ (costo unitario $#{s.unit_cost}$): asignar $#{s.amount}$."
    end)
    |> Enum.join("\n")
  end

  defp format_transport_cost_sum(steps, total) do
    terms =
      steps
      |> Enum.filter(&(&1.amount > 0))
      |> Enum.map(&"#{&1.unit_cost} \\cdot #{&1.amount}")
      |> Enum.join(" + ")

    "$#{terms} = #{total}$."
  end

  defp format_ff_trace(trace, :en) do
    trace
    |> Enum.map(fn r ->
      "#{r.iteration}. Semi-path `#{r.semi_path}`: augment by $\\varepsilon = #{r.epsilon}$ (flow value $= #{r.value}$)."
    end)
    |> Enum.join("\n")
  end

  defp format_ff_trace(trace, :es) do
    trace
    |> Enum.map(fn r ->
      "#{r.iteration}. Semicamino `#{r.semi_path}`: aumentar en $\\varepsilon = #{r.epsilon}$ (valor del flujo $= #{r.value}$)."
    end)
    |> Enum.join("\n")
  end
end
