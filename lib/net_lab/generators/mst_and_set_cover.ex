defmodule NetLab.Generators.MstAndSetCover do
  @moduledoc """
  Seeded problem generator builder for minimum spanning trees (`kruskal_trace`,
  `prim_trace`) and location set-covering reduction (`set_cover_reduction`).
  """

  @behaviour NetLab.Generators.Builder

  import NetLab.Generators.Helpers

  alias NetLab.Content.Instance
  alias NetLab.Solvers.{Mst, SetCover}

  @impl true
  def supported_generators, do: ["kruskal_trace", "prim_trace", "set_cover_reduction"]

  @impl true
  def build("kruskal_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {6, 7}, 4, 10)
    {ex_lo, ex_hi} = parse_int_pair!(params, "extra_edges", {3, 5}, 1, 15)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {1, 20}, 1, 200)
    distinct? = Map.get(params, "distinct_weights", true) == true

    search_valid(rng, default_max_attempts(), fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      {extra, r2} = rand_between(ex_lo, ex_hi, r1)
      total_m = n - 1 + extra

      if distinct? and w_hi - w_lo + 1 < total_m do
        raise ArgumentError, "weight range too narrow for #{total_m} distinct edges"
      end

      vertices = Enum.map(1..n, &Integer.to_string/1)
      {edges, r3} = build_undirected_connected_edges(vertices, extra, {w_lo, w_hi}, distinct?, r2)
      c_graph = build_layered_content_graph(false, vertices, edges)
      res = Mst.kruskal(c_graph)

      has_skip? = Enum.any?(res.trace, &(&1.choice == "skip"))

      if res.connected? and has_skip? do
        taken_str = Enum.join(res.edges, ", ")

        {:ok,
         %{
           instance: %Instance{kind: :graph, graph: c_graph},
           placeholders: %{},
           answers: %{
             "trace" => %{
               value: res.table_rows,
               columns: res.columns,
               column_types: res.column_types
             },
             "weight" => %{value: res.weight},
             "edges" => %{value: res.edges}
           },
           solutions: %{
             "trace" => %{
               key: %{
                 en: "Accepted edges: $#{taken_str}$ ($#{n - 1}$ edges).",
                 es: "Aristas aceptadas: $#{taken_str}$ ($#{n - 1}$ aristas)."
               },
               full: %{
                 en: format_kruskal_full(res.trace, :en),
                 es: format_kruskal_full(res.trace, :es)
               }
             },
             "weight" => %{
               key: %{
                 en: "Total MST weight $= #{res.weight}$.",
                 es: "Peso total del MST $= #{res.weight}$."
               },
               full: %{
                 en: "Sum of the $#{n - 1}$ accepted edge weights $= #{res.weight}$.",
                 es: "Suma de los pesos de las $#{n - 1}$ aristas aceptadas $= #{res.weight}$."
               }
             }
           },
           default_why: %{
             prompt: %{
               en:
                 "Why does Kruskal stop after accepting $n - 1$ edges, and why is this MST unique?",
               es:
                 "¿Por qué Kruskal se detiene tras aceptar $n - 1$ aristas, y por qué este MST es único?"
             },
             answer: %{
               en:
                 "An acyclic graph on $n$ vertices with $n - 1$ edges is connected and already forms a spanning tree. Because all edge weights are distinct, every greedy step is forced, making the MST unique.",
               es:
                 "Un grafo acíclico con $n$ vértices y $n - 1$ aristas es conexo y ya forma un árbol de expansión. Como todos los pesos son distintos, cada decisión voraz está forzada y el MST es único."
             }
           }
         }, r3}
      else
        {:retry, r3}
      end
    end)
  end

  def build("prim_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 6}, 4, 10)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {1, 20}, 1, 200)
    density = parse_density!(params, "density", 0.6)
    distinct? = Map.get(params, "distinct_weights", true) == true
    start = to_string(Map.get(params, "start", "1"))

    search_valid(rng, default_max_attempts(), fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      max_edges = div(n * (n - 1), 2)
      target_m = max(n, round(max_edges * density))
      extra = max(1, min(target_m - (n - 1), max_edges - (n - 1)))

      if distinct? and w_hi - w_lo + 1 < n - 1 + extra do
        raise ArgumentError, "weight range too narrow for distinct Prim weights"
      end

      vertices = Enum.map(1..n, &Integer.to_string/1)

      if start not in vertices do
        raise ArgumentError, "start vertex #{inspect(start)} outside generated vertex set"
      end

      {edges, r2} = build_undirected_connected_edges(vertices, extra, {w_lo, w_hi}, distinct?, r1)
      matrix_inst = edges_to_upper_cost_matrix(vertices, edges)
      res = Mst.prim(matrix_inst, start)

      if res.connected? do
        edges_str = Enum.join(res.edges, ", ")

        {:ok,
         %{
           instance: matrix_inst,
           placeholders: %{"start" => %{en: start, es: start}},
           answers: %{
             "trace" => %{
               value: res.table_rows,
               columns: res.columns,
               column_types: res.column_types
             },
             "weight" => %{value: res.weight}
           },
           solutions: %{
             "trace" => %{
               key: %{
                 en: "Chosen edges in order: $#{edges_str}$.",
                 es: "Aristas elegidas en orden: $#{edges_str}$."
               },
               full: %{
                 en: format_prim_full(res.trace, start, :en),
                 es: format_prim_full(res.trace, start, :es)
               }
             },
             "weight" => %{
               key: %{
                 en: "Total MST weight $= #{res.weight}$.",
                 es: "Peso total del MST $= #{res.weight}$."
               },
               full: %{
                 en: "Sum of the $#{n - 1}$ chosen edges $= #{res.weight}$.",
                 es: "Suma de las $#{n - 1}$ aristas elegidas $= #{res.weight}$."
               }
             }
           },
           default_why: %{
             prompt: %{
               en:
                 "Why must Prim compare all edges leaving the current tree $T$ instead of only edges at the last added vertex?",
               es:
                 "¿Por qué Prim debe comparar todas las aristas que salen del árbol actual $T$ en lugar de solo las del último vértice añadido?"
             },
             answer: %{
               en:
                 "By the cut property, the cheapest edge crossing the cut $(T, V \\setminus T)$ is guaranteed to belong to an MST; that crossing edge may originate at an earlier tree vertex rather than the newest one.",
               es:
                 "Por la propiedad del corte, la arista más barata que cruza el corte $(T, V \\setminus T)$ pertenece con seguridad a un MST; esa arista puede salir de un vértice incorporado antes y no necesariamente del último."
             }
           }
         }, r2}
      else
        {:retry, r2}
      end
    end)
  end

  def build("set_cover_reduction", params, rng) do
    {r_lo, r_hi} = parse_int_pair!(params, "rows", {6, 8}, 4, 12)
    {c_lo, c_hi} = parse_int_pair!(params, "cols", {5, 7}, 4, 10)
    density = parse_density!(params, "density", 0.35)
    must_reduce? = Map.get(params, "solvable_by_reduction", true) == true

    search_valid(rng, default_max_attempts() * 2, fn r0 ->
      {m, r1} = rand_between(r_lo, r_hi, r0)
      {n, r2} = rand_between(c_lo, c_hi, r1)
      rows = Enum.map(1..m, &Integer.to_string/1)
      cols = Enum.map(1..n, &Integer.to_string/1)

      {cells, r3} = random_zero_one_matrix(m, n, density, r2)

      inst = %Instance{
        kind: :matrix,
        rows: rows,
        cols: cols,
        cells: cells,
        caption: %{
          en: "0-1 covering matrix $A$ (rows: customers $1..#{m}$, columns: locations $1..#{n}$)",
          es:
            "Matriz de cubrimiento 0-1 $A$ (filas: clientes $1..#{m}$, columnas: ubicaciones $1..#{n}$)"
        }
      }

      case SetCover.reduce(inst) do
        {:infeasible, _} ->
          {:retry, r3}

        red ->
          ok? =
            (not must_reduce? or red.solved_by_reduction?) and
              length(red.fixed_one) >= 2 and
              length(red.fixed_one) < n and
              Enum.any?(red.trace, &(&1.rule in [:dominating_row, :dominated_column]))

          if ok? do
            sol = SetCover.solve(inst)
            ones_str = Enum.join(red.fixed_one, ", ")

            {:ok,
             %{
               instance: inst,
               placeholders: %{},
               answers: %{
                 "fixed_one" => %{value: red.fixed_one},
                 "optimum" => %{value: sol.optimum}
               },
               solutions: %{
                 "fixed_one" => %{
                   key: %{
                     en: "Locations fixed to 1: $\\{#{ones_str}\\}$.",
                     es: "Ubicaciones fijadas en 1: $\\{#{ones_str}\\}$."
                   },
                   full: %{
                     en: format_set_cover_trace(red.trace, :en),
                     es: format_set_cover_trace(red.trace, :es)
                   }
                 },
                 "optimum" => %{
                   key: %{
                     en: "Minimum number of locations $= #{sol.optimum}$.",
                     es: "Número mínimo de ubicaciones $= #{sol.optimum}$."
                   },
                   full: %{
                     en:
                       "The reduction eliminates the entire matrix after fixing $#{sol.optimum}$ essential locations.",
                     es:
                       "La reducción vacía toda la matriz tras fijar $#{sol.optimum}$ ubicaciones esenciales."
                   }
                 }
               },
               default_why: nil
             }, r3}
          else
            {:retry, r3}
          end
      end
    end)
  end

  defp random_zero_one_matrix(m, n, density, rng) do
    {rows_rev, rng} =
      Enum.reduce(1..m, {[], rng}, fn _, {acc, r0} ->
        {row, r1} =
          Enum.reduce(1..n, {[], r0}, fn _, {c_acc, rc} ->
            {p, rc2} = :rand.uniform_s(rc)
            {[if(p <= density, do: 1, else: 0) | c_acc], rc2}
          end)

        row = Enum.reverse(row)

        {non_empty_row, r2} =
          if Enum.all?(row, &(&1 == 0)) do
            {pick, rx} = :rand.uniform_s(n, r1)
            {List.replace_at(row, pick - 1, 1), rx}
          else
            {row, r1}
          end

        {[non_empty_row | acc], r2}
      end)

    {Enum.reverse(rows_rev), rng}
  end

  defp format_kruskal_full(trace, locale) do
    trace
    |> Enum.map(fn r ->
      action =
        case {locale, r.choice} do
          {:en, "take"} -> "take"
          {:en, _} -> "skip (closes cycle)"
          {:es, "take"} -> "take (une componentes)"
          {:es, _} -> "skip (cierra ciclo)"
        end

      "- $#{r.edge}$ (weight $#{r.weight}$): **#{action}**"
    end)
    |> Enum.join("\n")
  end

  defp format_prim_full(trace, start, :en) do
    steps =
      Enum.map(trace, fn r -> "#{r.step}. Add $#{r.edge}$ with weight $#{r.weight}$." end)
      |> Enum.join("\n")

    "Start with $T = \\{#{start}\\}$.\n" <> steps
  end

  defp format_prim_full(trace, start, :es) do
    steps =
      Enum.map(trace, fn r -> "#{r.step}. Añadir $#{r.edge}$ con peso $#{r.weight}$." end)
      |> Enum.join("\n")

    "Iniciar con $T = \\{#{start}\\}$.\n" <> steps
  end

  defp format_set_cover_trace(trace, locale) do
    trace
    |> Enum.with_index(1)
    |> Enum.map(fn {entry, idx} ->
      case {locale, entry.rule} do
        {:en, :essential} ->
          "#{idx}. Row $#{entry.row}$ has a single 1 at column $#{entry.column}$: set $x_{#{entry.column}} = 1$, delete covered rows $#{Enum.join(entry.covered_rows, ", ")}$."

        {:es, :essential} ->
          "#{idx}. La fila $#{entry.row}$ tiene un único 1 en la columna $#{entry.column}$: fijar $x_{#{entry.column}} = 1$ y eliminar las filas cubiertas $#{Enum.join(entry.covered_rows, ", ")}$."

        {:en, :dominating_row} ->
          "#{idx}. $U_{#{entry.dominator}} \\subseteq U_{#{entry.deleted_row}}$: delete dominated row $#{entry.deleted_row}$."

        {:es, :dominating_row} ->
          "#{idx}. $U_{#{entry.dominator}} \\subseteq U_{#{entry.deleted_row}}$: eliminar la fila redundante $#{entry.deleted_row}$."

        {:en, :dominated_column} ->
          "#{idx}. $L_{#{entry.deleted_col}} \\subseteq L_{#{entry.dominator}}$: set $x_{#{entry.deleted_col}} = 0$ and delete column $#{entry.deleted_col}$."

        {:es, :dominated_column} ->
          "#{idx}. $L_{#{entry.deleted_col}} \\subseteq L_{#{entry.dominator}}$: fijar $x_{#{entry.deleted_col}} = 0$ y eliminar la columna $#{entry.deleted_col}$."
      end
    end)
    |> Enum.join("\n")
  end
end
