defmodule NetLab.Generators.Impl do
  @moduledoc """
  Pure seeded instance builders for all problem generator types in `docs/PROBLEM_CATALOG.md`.
  Every function uses explicit `:rand.state()` (`:exsss`), validates parameters, and
  guarantees connected, feasible, well-posed instances.
  """

  alias NetLab.Content.{Graph, Instance}

  alias NetLab.Solvers.{
    Euler,
    MaxFlow,
    Mst,
    Postman,
    SetCover,
    ShortestPath,
    Transportation,
    Tsp,
    Vrp
  }

  alias NetLab.Solvers.Graph, as: SGraph

  @max_attempts 120

  # ---------- 1. Dijkstra Trace ----------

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

    search_valid(rng, @max_attempts, fn r0 ->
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

  # ---------- 2. Kruskal Trace ----------

  def build("kruskal_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {6, 7}, 4, 10)
    {ex_lo, ex_hi} = parse_int_pair!(params, "extra_edges", {3, 5}, 1, 15)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {1, 20}, 1, 200)
    distinct? = Map.get(params, "distinct_weights", true) == true

    search_valid(rng, @max_attempts, fn r0 ->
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

  # ---------- 3. Prim Trace (Cost Matrix) ----------

  def build("prim_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 6}, 4, 10)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {1, 20}, 1, 200)
    density = parse_density!(params, "density", 0.6)
    distinct? = Map.get(params, "distinct_weights", true) == true
    start = to_string(Map.get(params, "start", "1"))

    search_valid(rng, @max_attempts, fn r0 ->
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

  # ---------- 4. Set Cover Reduction ----------

  def build("set_cover_reduction", params, rng) do
    {r_lo, r_hi} = parse_int_pair!(params, "rows", {6, 8}, 4, 12)
    {c_lo, c_hi} = parse_int_pair!(params, "cols", {5, 7}, 4, 10)
    density = parse_density!(params, "density", 0.35)
    must_reduce? = Map.get(params, "solvable_by_reduction", true) == true

    search_valid(rng, @max_attempts * 2, fn r0 ->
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

  # ---------- 5. Transportation (Increasing Costs & Vogel) ----------

  def build("transport_increasing", params, rng) do
    build_transportation(:increasing, params, rng)
  end

  def build("transport_vogel", params, rng) do
    build_transportation(:vogel, params, rng)
  end

  # ---------- 6. Ford-Fulkerson Trace ----------

  def build("ford_fulkerson_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 6}, 4, 9)
    {a_lo, a_hi} = parse_int_pair!(params, "arcs", {7, 10}, 5, 18)
    {c_lo, c_hi} = parse_int_pair!(params, "capacities", {1, 9}, 1, 50)
    {it_lo, it_hi} = parse_int_pair!(params, "iterations", {2, 4}, 1, 8)

    search_valid(rng, @max_attempts * 2, fn r0 ->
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

  # ---------- 7. Euler Circuit Trace ----------

  def build("euler_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 7}, 4, 9)
    {e_lo, e_hi} = parse_int_pair!(params, "edges", {8, 11}, 6, 18)
    min_sub = Map.get(params, "min_subcircuits", 2)

    search_valid(rng, @max_attempts * 3, fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      vertices = Enum.map(1..n, &Integer.to_string/1)
      {edges, r2} = random_eulerian_simple_edges(vertices, {e_lo, e_hi}, r1)

      if edges == [] do
        {:retry, r2}
      else
        c_graph = build_polygon_content_graph(false, vertices, edges)
        info = Euler.classify(c_graph)

        if info.kind == :euler_circuit and length(edges) >= e_lo and length(edges) <= e_hi do
          res = Euler.circuit(c_graph, "1")

          if length(res.subcircuits) >= min_sub do
            z_str = Enum.join(res.circuit, " - ")

            {:ok,
             %{
               instance: %Instance{kind: :graph, graph: c_graph},
               placeholders: %{},
               answers: %{
                 "circuit" => %{value: res.circuit}
               },
               solutions: %{
                 "circuit" => %{
                   key: %{en: "$Z = #{z_str}$.", es: "$Z = #{z_str}$."},
                   full: %{
                     en: format_euler_subcircuits(res.subcircuits, :en),
                     es: format_euler_subcircuits(res.subcircuits, :es)
                   }
                 }
               },
               default_why: %{
                 prompt: %{
                   en:
                     "Why does the first sub-circuit always return to vertex 1, and why can another sub-circuit always be spliced in when unvisited edges remain?",
                   es:
                     "¿Por qué el primer subcircuito siempre regresa al vértice 1, y por qué siempre se puede insertar otro subcircuito cuando quedan aristas sin visitar?"
                 },
                 answer: %{
                   en:
                     "Every vertex has even degree, so entering any vertex $v \\ne 1$ leaves an odd number of unused edges at $v$, guaranteeing an exit; the walk can only stop at 1. Removing a closed sub-circuit subtracts an even number from each degree, and connectivity ensures some vertex of $Z$ touches the remaining edges.",
                   es:
                     "Todo vértice tiene grado par, así que al entrar en cualquier $v \\ne 1$ queda un número impar de aristas libres para salir; el recorrido solo puede detenerse en 1. Quitar un subcircuito cerrado resta un número par a cada grado, y la conexidad garantiza que algún vértice de $Z$ toque las aristas restantes."
                 }
               }
             }, r2}
          else
            {:retry, r2}
          end
        else
          {:retry, r2}
        end
      end
    end)
  end

  # ---------- 8. Chinese Postman ----------

  def build("postman_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 7}, 4, 9)
    {e_lo, e_hi} = parse_int_pair!(params, "edges", {7, 10}, 5, 16)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {2, 9}, 1, 50)
    target_odd = Map.get(params, "odd_vertices", 4)
    unique_m? = Map.get(params, "unique_matching", true) == true

    search_valid(rng, @max_attempts * 3, fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      max_m = div(n * (n - 1), 2)
      hi_m = min(e_hi, max_m)
      lo_m = min(max(e_lo, n - 1), hi_m)
      {m_edges, r2} = rand_between(lo_m, hi_m, r1)
      extra = m_edges - (n - 1)
      vertices = Enum.map(1..n, &Integer.to_string/1)

      {edges, r3} = build_undirected_connected_edges(vertices, extra, {w_lo, w_hi}, false, r2)
      c_graph = build_polygon_content_graph(false, vertices, edges)
      info = Euler.classify(c_graph)

      if info.connected? and length(info.odd_vertices) == target_odd do
        res = Postman.solve(c_graph)
        min_cost = res.matching_cost
        min_count = Enum.count(res.matchings, &(&1.cost == min_cost))

        if not unique_m? or min_count == 1 do
          odd_str = Enum.join(res.odd, ", ")

          matchings_desc =
            res.matchings
            |> Enum.map(&"#{&1.token}: #{&1.cost}")
            |> Enum.join("; ")

          {:ok,
           %{
             instance: %Instance{kind: :graph, graph: c_graph},
             placeholders: %{},
             answers: %{
               "odd" => %{value: res.odd},
               "cost" => %{value: res.cost},
               "duplicated" => %{value: res.duplicated_edges}
             },
             solutions: %{
               "odd" => %{
                 key: %{
                   en: "$V_u = \\{#{odd_str}\\}$.",
                   es: "$V_u = \\{#{odd_str}\\}$."
                 },
                 full: %{
                   en: "Vertices with odd degree in the network: $\\{#{odd_str}\\}$.",
                   es: "Vértices de grado impar en la red: $\\{#{odd_str}\\}$."
                 }
               },
               "cost" => %{
                 key: %{
                   en:
                     "Optimal tour length $= #{res.base_cost} + #{res.matching_cost} = #{res.cost}$.",
                   es:
                     "Longitud óptima del recorrido $= #{res.base_cost} + #{res.matching_cost} = #{res.cost}$."
                 },
                 full: %{
                   en:
                     "Base edge sum $= #{res.base_cost}$. Perfect matchings on $V_u$: #{matchings_desc}. Minimum matching $= #{res.matching_cost}$, duplicated edges: $#{Enum.join(res.duplicated_edges, ", ")}$.",
                   es:
                     "Suma base de aristas $= #{res.base_cost}$. Emparejamientos perfectos en $V_u$: #{matchings_desc}. Emparejamiento mínimo $= #{res.matching_cost}$, aristas duplicadas: $#{Enum.join(res.duplicated_edges, ", ")}$."
                 }
               }
             },
             default_why: %{
               prompt: %{
                 en:
                   "Why must matched odd vertices be joined by shortest paths in the network rather than only by direct edges?",
                 es:
                   "¿Por qué los vértices impares emparejados deben unirse mediante caminos más cortos en la red y no solo por aristas directas?"
               },
               answer: %{
                 en:
                   "Duplicating any walk between two odd vertices flips their parity while adding 2 (an even number) to intermediate degrees. A shortest path achieves that parity change at minimum extra distance, even when no direct edge exists or a detour is cheaper.",
                 es:
                   "Duplicar cualquier camino entre dos vértices impares cambia su paridad y suma 2 (par) al grado de los vértices intermedios. El camino más corto logra ese ajuste de paridad con la mínima distancia adicional, incluso si no existe arista directa o un desvío es más barato."
               }
             }
           }, r3}
        else
          {:retry, r3}
        end
      else
        {:retry, r3}
      end
    end)
  end

  # ---------- 9. Minimum 1-Tree ----------

  def build("one_tree", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 6}, 4, 8)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {2, 30}, 1, 200)
    unique? = Map.get(params, "unique", true) == true

    search_valid(rng, @max_attempts, fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      m_total = div(n * (n - 1), 2)

      if unique? and w_hi - w_lo + 1 < m_total do
        raise ArgumentError, "weight range too narrow for unique complete-graph weights"
      end

      vertices = Enum.map(1..n, &Integer.to_string/1)
      {s_idx, r2} = :rand.uniform_s(n, r1)
      s = Enum.at(vertices, s_idx - 1)

      {edges, r3} = build_complete_graph_edges(vertices, {w_lo, w_hi}, unique?, r2)
      c_graph = build_polygon_content_graph(false, vertices, edges)
      res = Tsp.one_tree(c_graph, s)

      edges_str = Enum.join(res.edges, ", ")
      mst_str = Enum.join(res.mst_edges, ", ")
      inc_str = Enum.join(res.incident_edges, ", ")

      {:ok,
       %{
         instance: %Instance{kind: :graph, graph: c_graph},
         placeholders: %{"s" => %{en: s, es: s}},
         answers: %{
           "edges" => %{value: res.edges},
           "bound" => %{value: res.bound}
         },
         solutions: %{
           "edges" => %{
             key: %{
               en: "1-tree edges: $#{edges_str}$.",
               es: "Aristas del 1-árbol: $#{edges_str}$."
             },
             full: %{
               en:
                 "MST on $V \\setminus \\{#{s}\\}$: $#{mst_str}$ (weight $#{res.mst_weight}$); two cheapest edges at $#{s}$: $#{inc_str}$ (weight $#{res.incident_weight}$).",
               es:
                 "MST en $V \\setminus \\{#{s}\\}$: $#{mst_str}$ (peso $#{res.mst_weight}$); dos aristas más baratas en $#{s}$: $#{inc_str}$ (peso $#{res.incident_weight}$)."
             }
           },
           "bound" => %{
             key: %{
               en:
                 "1-tree lower bound $= #{res.mst_weight} + #{res.incident_weight} = #{res.bound}$.",
               es:
                 "Cota inferior del 1-árbol $= #{res.mst_weight} + #{res.incident_weight} = #{res.bound}$."
             },
             full: %{
               en:
                 "Every Hamiltonian tour consists of two edges incident to $#{s}$ plus a spanning tree (a path) on $V \\setminus \\{#{s}\\}$, so $z^* \\ge #{res.bound}$.",
               es:
                 "Todo recorrido hamiltoniano consta de dos aristas incidentes en $#{s}$ más un árbol de expansión (un camino) en $V \\setminus \\{#{s}\\}$, por lo que $z^* \\ge #{res.bound}$."
             }
           }
         },
         default_why: %{
           prompt: %{
             en: "When is a minimum 1-tree already an optimal TSP tour?",
             es: "¿Cuándo es un 1-árbol mínimo ya un recorrido óptimo del TSP?"
           },
           answer: %{
             en:
               "When every vertex in the 1-tree has degree 2: the 1-tree is then a single Hamiltonian tour, and since its cost is a lower bound on all tours, no shorter tour can exist.",
             es:
               "Cuando todos los vértices tienen grado 2 en el 1-árbol: entonces el 1-árbol es un recorrido hamiltoniano, y como su costo es cota inferior de todos los recorridos, no puede existir uno más corto."
           }
         }
       }, r3}
    end)
  end

  # ---------- 10. Nearest-Neighbour Tour ----------

  def build("nearest_neighbor", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {6, 7}, 4, 9)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {2, 40}, 1, 300)
    no_ties? = Map.get(params, "no_ties", true) == true

    search_valid(rng, @max_attempts, fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      m_total = div(n * (n - 1), 2)

      if no_ties? and w_hi - w_lo + 1 < m_total do
        raise ArgumentError, "weight range too narrow for distinct complete-graph weights"
      end

      vertices = Enum.map(1..n, &Integer.to_string/1)
      {s_idx, r2} = :rand.uniform_s(n, r1)
      start = Enum.at(vertices, s_idx - 1)

      {edges, r3} = build_complete_graph_edges(vertices, {w_lo, w_hi}, no_ties?, r2)
      c_graph = build_polygon_content_graph(false, vertices, edges)
      res = Tsp.nearest_neighbor(c_graph, start)
      sg = SGraph.from_content(c_graph)

      leg_weights =
        res.tour
        |> Enum.chunk_every(2, 1, :discard)
        |> Enum.map(fn [u, v] -> SGraph.edge_weight(sg, u, v) end)

      tour_str = Enum.join(res.tour, " - ")
      legs_sum_str = Enum.join(leg_weights, " + ")

      {:ok,
       %{
         instance: %Instance{kind: :graph, graph: c_graph},
         placeholders: %{"start" => %{en: start, es: start}},
         answers: %{
           "tour" => %{value: res.tour},
           "length" => %{value: res.length}
         },
         solutions: %{
           "tour" => %{
             key: %{en: "Tour: $#{tour_str}$.", es: "Recorrido: $#{tour_str}$."},
             full: %{
               en:
                 "At each step move to the closest unvisited vertex, then return to $#{start}$: $#{tour_str}$.",
               es:
                 "En cada paso ir al vértice no visitado más cercano y al final regresar a $#{start}$: $#{tour_str}$."
             }
           },
           "length" => %{
             key: %{
               en: "Tour length $= #{res.length}$.",
               es: "Longitud del recorrido $= #{res.length}$."
             },
             full: %{
               en: "$#{legs_sum_str} = #{res.length}$.",
               es: "$#{legs_sum_str} = #{res.length}$."
             }
           }
         },
         default_why: %{
           prompt: %{
             en:
               "What bound on the optimal TSP length $z^*$ does a nearest-neighbour tour provide, and why can it miss the optimum?",
             es:
               "¿Qué tipo de cota sobre la longitud óptima $z^*$ del TSP aporta el vecino más cercano, y por qué puede no alcanzar el óptimo?"
           },
           answer: %{
             en:
               "It builds one feasible tour, so its length is an upper bound ($z^* \\le L$). Myopic greedy choices early on can force expensive closing edges near the end of the tour.",
             es:
               "Construye un recorrido factible, así que su longitud es una cota superior ($z^* \\le L$). Las decisiones voraces locales al inicio pueden obligar a usar aristas muy caras al cerrar el recorrido."
           }
         }
       }, r3}
    end)
  end

  # ---------- 11. 2-opt Gain ----------

  def build("two_opt_gain", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {6, 7}, 4, 9)
    metric = Map.get(params, "metric", "manhattan")
    unique? = Map.get(params, "unique", true) == true

    if metric not in ["manhattan", "euclidean"] do
      raise ArgumentError, "invalid metric parameter: #{inspect(metric)}"
    end

    search_valid(rng, @max_attempts * 3, fn r0 ->
      {n, r1} = rand_between(v_lo, v_hi, r0)
      vertices = Enum.map(1..n, &Integer.to_string/1)
      {coords, r2} = random_distinct_points(n, 0, 18, r1)
      cells = build_metric_distance_matrix(coords, metric)

      inst = %Instance{
        kind: :matrix,
        rows: vertices,
        cols: vertices,
        cells: cells,
        caption: %{
          en: "Symmetric distances $d_{ij}$",
          es: "Distancias simétricas $d_{ij}$"
        }
      }

      {perm, r3} = shuffle_s(tl(vertices), r2)
      init_tour = [hd(vertices) | perm] ++ [hd(vertices)]
      res = Tsp.two_opt(inst, init_tour)

      if res.improved? and (not unique? or res.unique_best?) do
        best = res.best_move
        init_tour_tex = format_tour_tex(init_tour)
        new_tour_tex = format_tour_tex(res.new_tour)
        rev_seg_tex = Enum.join(best.reversed_segment, ", ")

        {:ok,
         %{
           instance: inst,
           placeholders: %{
             "tour" => %{en: "$#{init_tour_tex}$", es: "$#{init_tour_tex}$"}
           },
           answers: %{
             "gain" => %{value: res.gain},
             "tour" => %{value: res.new_tour, accept_reversed: true}
           },
           solutions: %{
             "gain" => %{
               key: %{
                 en:
                   "Gain $= #{res.gain}$ by removing $(#{best.a},#{best.b})$ and $(#{best.c},#{best.d})$.",
                 es:
                   "Ganancia $= #{res.gain}$ al quitar $(#{best.a},#{best.b})$ y $(#{best.c},#{best.d})$."
               },
               full: %{
                 en:
                   "Remove $(#{best.a},#{best.b})$ ($#{best.dab}$) and $(#{best.c},#{best.d})$ ($#{best.dcd}$), add $(#{best.a},#{best.c})$ ($#{best.dac}$) and $(#{best.b},#{best.d})$ ($#{best.dbd}$): gain $= #{best.dab} + #{best.dcd} - #{best.dac} - #{best.dbd} = #{res.gain}$.",
                 es:
                   "Quitar $(#{best.a},#{best.b})$ ($#{best.dab}$) y $(#{best.c},#{best.d})$ ($#{best.dcd}$), añadir $(#{best.a},#{best.c})$ ($#{best.dac}$) y $(#{best.b},#{best.d})$ ($#{best.dbd}$): ganancia $= #{best.dab} + #{best.dcd} - #{best.dac} - #{best.dbd} = #{res.gain}$."
               }
             },
             "tour" => %{
               key: %{
                 en: "$#{new_tour_tex}$ (length $#{res.new_length}$).",
                 es: "$#{new_tour_tex}$ (longitud $#{res.new_length}$)."
               },
               full: %{
                 en:
                   "Reverse the path $#{rev_seg_tex}$ between the removed edges to obtain $#{new_tour_tex}$ with length $#{res.old_length} - #{res.gain} = #{res.new_length}$.",
                 es:
                   "Invertir el tramo $#{rev_seg_tex}$ entre las aristas quitadas para obtener $#{new_tour_tex}$ con longitud $#{res.old_length} - #{res.gain} = #{res.new_length}$."
               }
             }
           },
           default_why: %{
             prompt: %{
               en: "Why does a local optimum not prove optimality?",
               es: "¿Por qué un óptimo local no prueba optimalidad?"
             },
             answer: %{
               en:
                 "Because only the tours reachable by one 2-opt move are compared; a shorter tour can require several simultaneous edge changes.",
               es:
                 "Porque solo se comparan los recorridos alcanzables con un movimiento 2-opt; un recorrido más corto puede requerir varios cambios de aristas a la vez."
             }
           }
         }, r3}
      else
        {:retry, r3}
      end
    end)
  end

  # ---------- 12. Clarke-Wright Savings Routes ----------

  def build("savings_routes", params, rng) do
    {c_lo, c_hi} = parse_int_pair!(params, "customers", {5, 7}, 3, 8)
    capacity = Map.get(params, "capacity", 10)
    unique? = Map.get(params, "unique", true) == true

    if not is_integer(capacity) or capacity < 2 or capacity > 100 do
      raise ArgumentError, "invalid capacity parameter: #{inspect(capacity)}"
    end

    max_demand = max(2, min(capacity - 2, div(capacity, 2)))

    search_valid(rng, @max_attempts * 4, fn r0 ->
      {n, r1} = rand_between(c_lo, c_hi, r0)
      customers = Enum.map(1..n, &Integer.to_string/1)
      vertices = ["0" | customers]

      {depot_x, r2} = rand_between(8, 14, r1)
      {depot_y, r3} = rand_between(8, 14, r2)
      {cust_coords, r4} = random_distinct_points_excluding(n, 0, 24, {depot_x, depot_y}, r3)
      coords = [{depot_x, depot_y} | cust_coords]
      cells = build_metric_distance_matrix(coords, "euclidean")

      {demands_rev, r5} =
        Enum.reduce(customers, {[], r4}, fn _c, {acc, rx} ->
          {q, ry} = rand_between(2, max_demand, rx)
          {[q | acc], ry}
        end)

      demands_list = Enum.reverse(demands_rev)
      demands_map = Enum.zip(customers, demands_list) |> Map.new()

      q_tex =
        customers
        |> Enum.zip(demands_list)
        |> Enum.map(fn {c, q} -> "q_{#{c}} = #{q}" end)
        |> Enum.join(", ")

      inst = %Instance{
        kind: :matrix,
        rows: vertices,
        cols: vertices,
        cells: cells,
        caption: %{
          en: "Depot $0$, capacity $Q = #{capacity}$, demands $#{q_tex}$",
          es: "Depósito $0$, capacidad $Q = #{capacity}$, demandas $#{q_tex}$"
        }
      }

      res = Vrp.savings(inst, demands_map, capacity)

      if (not unique? or res.unique_positive_savings?) and
           length(res.merges) >= 2 and
           length(res.routes) >= 2 do
        clusters_tex =
          res.route_details
          |> Enum.map(fn rd -> "\\{" <> Enum.join(rd.cluster_members, ",") <> "\\}" end)
          |> Enum.join(", ")

        merges_str =
          res.merges
          |> Enum.map(fn m -> "$(#{elem(m.pair, 0)},#{elem(m.pair, 1)})$ ($s=#{m.saving}$)" end)
          |> Enum.join(", ")

        routes_en =
          res.route_details
          |> Enum.map(fn rd ->
            "$#{format_tour_tex(rd.path)}$ (load $#{rd.load}$, distance $#{rd.length}$)"
          end)
          |> Enum.join("; ")

        routes_es =
          res.route_details
          |> Enum.map(fn rd ->
            "$#{format_tour_tex(rd.path)}$ (carga $#{rd.load}$, distancia $#{rd.length}$)"
          end)
          |> Enum.join("; ")

        sum_terms =
          res.route_details
          |> Enum.map(&Integer.to_string(&1.length))
          |> Enum.join(" + ")

        {:ok,
         %{
           instance: inst,
           statement_suffix: %{
             en: "Depot $0$, capacity $Q = #{capacity}$. Demands: $#{q_tex}$.",
             es: "Depósito $0$, capacidad $Q = #{capacity}$. Demandas: $#{q_tex}$."
           },
           placeholders: %{},
           answers: %{
             "clusters" => %{value: res.clusters},
             "length" => %{value: res.length}
           },
           solutions: %{
             "clusters" => %{
               key: %{
                 en: "$#{clusters_tex}$.",
                 es: "$#{clusters_tex}$."
               },
               full: %{
                 en:
                   "Accepted merges in decreasing saving order: #{merges_str}. Final routes: #{routes_en}.",
                 es:
                   "Uniones aceptadas por ahorro decreciente: #{merges_str}. Rutas finales: #{routes_es}."
               }
             },
             "length" => %{
               key: %{
                 en: "Total distance $= #{res.length}$.",
                 es: "Distancia total $= #{res.length}$."
               },
               full: %{
                 en: "Route distances: #{routes_en}. Total $= #{sum_terms} = #{res.length}$.",
                 es: "Distancias por ruta: #{routes_es}. Total $= #{sum_terms} = #{res.length}$."
               }
             }
           },
           default_why: %{
             prompt: %{
               en: "Why is a merge never undone in the savings algorithm?",
               es: "¿Por qué una unión nunca se deshace en el algoritmo de ahorros?"
             },
             answer: %{
               en:
                 "The savings heuristic builds routes greedily from the largest saving downwards and has no split or exchange step; improving the clustering requires a separate local search.",
               es:
                 "La heurística de ahorros construye rutas de forma voraz desde el mayor ahorro hacia abajo y no tiene un paso que las separe o intercambie; mejorar la agrupación exige una búsqueda local aparte."
             }
           }
         }, r5}
      else
        {:retry, r5}
      end
    end)
  end

  def build(unknown, _params, _rng) do
    raise ArgumentError, "unknown generator module id: #{inspect(unknown)}"
  end

  # ---------- Transportation Builder ----------

  defp build_transportation(mode, params, rng) do
    {s_lo, s_hi} = parse_int_pair!(params, "suppliers", {3, 3}, 2, 5)
    {d_lo, d_hi} = parse_int_pair!(params, "demanders", {3, 4}, 2, 5)
    {c_lo, c_hi} = parse_int_pair!(params, "costs", {2, 30}, 1, 200)
    {q_lo, q_hi} = parse_int_pair!(params, "quantities", {10, 60}, 5, 500)
    distinct_costs? = Map.get(params, "distinct_costs", true) == true
    no_regret_ties? = Map.get(params, "no_regret_ties", false) == true

    search_valid(rng, @max_attempts * 3, fn r0 ->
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

  # ---------- Dijkstra Payload & Tie Checkers ----------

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

    # Verify at each step before choosing the next vertex, the minimum label in R was unique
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
    # Ensure no vertex has two distinct shortest paths of the exact same length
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

  # ---------- Graph & Matrix Random Construction ----------

  defp build_reachable_network(vertices, directed, extra_count, {w_lo, w_hi}, rng) do
    # Build an out-arborescence rooted at hd(vertices) so all vertices are reachable
    [root | rest] = vertices

    {tree_edges, _reached, rng} =
      Enum.reduce(rest, {[], [root], rng}, fn v, {es, vis, r0} ->
        {idx, r1} = :rand.uniform_s(length(vis), r0)
        u = Enum.at(vis, idx - 1)
        {w, r2} = rand_between(w_lo, w_hi, r1)
        {[%{u: u, v: v, w: w} | es], vis ++ [v], r2}
      end)

    existing =
      MapSet.new(tree_edges, fn e ->
        if directed, do: {e.u, e.v}, else: SGraph.format_undirected_pair(e.u, e.v)
      end)

    candidates =
      if directed do
        for u <- vertices,
            v <- vertices,
            u != v,
            not MapSet.member?(existing, {u, v}),
            not MapSet.member?(existing, {v, u}),
            do: {u, v}
      else
        for {u, i} <- Enum.with_index(vertices),
            {v, j} <- Enum.with_index(vertices),
            i < j,
            not MapSet.member?(existing, SGraph.format_undirected_pair(u, v)),
            do: {u, v}
      end

    {shuffled, rng} = shuffle_s(candidates, rng)

    {extras, rng} =
      shuffled
      |> Enum.take(extra_count)
      |> Enum.reduce({[], rng}, fn {u, v}, {acc, r0} ->
        {w, r1} = rand_between(w_lo, w_hi, r0)
        {[%{u: u, v: v, w: w} | acc], r1}
      end)

    {Enum.reverse(tree_edges) ++ Enum.reverse(extras), rng}
  end

  defp build_undirected_connected_edges(vertices, extra, {w_lo, w_hi}, distinct?, rng) do
    n = length(vertices)
    total_m = n - 1 + extra

    {weight_pool, rng} =
      if distinct? do
        {shuffled_ws, rx} = Enum.to_list(w_lo..w_hi) |> shuffle_s(rng)
        {Enum.take(shuffled_ws, total_m), rx}
      else
        Enum.reduce(1..total_m, {[], rng}, fn _, {acc, r0} ->
          {w, r1} = rand_between(w_lo, w_hi, r0)
          {[w | acc], r1}
        end)
      end

    {[first | rest], rng} = shuffle_s(vertices, rng)

    {tree_pairs, _vis, rng} =
      Enum.reduce(rest, {[], [first], rng}, fn v, {ps, vis, r0} ->
        {idx, r1} = :rand.uniform_s(length(vis), r0)
        u = Enum.at(vis, idx - 1)
        {a, b} = if SGraph.natural_lte?(u, v), do: {u, v}, else: {v, u}
        {[{a, b} | ps], [v | vis], r1}
      end)

    existing = MapSet.new(tree_pairs)

    rem_pairs =
      for {u, i} <- Enum.with_index(vertices),
          {v, j} <- Enum.with_index(vertices),
          i < j,
          not MapSet.member?(existing, {u, v}),
          do: {u, v}

    {shuffled_rem, rng} = shuffle_s(rem_pairs, rng)
    chosen_pairs = Enum.reverse(tree_pairs) ++ Enum.take(shuffled_rem, extra)
    {shuffled_weights, rng} = shuffle_s(weight_pool, rng)

    edges =
      Enum.zip(chosen_pairs, shuffled_weights)
      |> Enum.map(fn {{u, v}, w} -> %{u: u, v: v, w: w} end)
      |> Enum.sort_by(fn e -> {SGraph.natural_key(e.u), SGraph.natural_key(e.v)} end)

    {edges, rng}
  end

  defp build_complete_graph_edges(vertices, {w_lo, w_hi}, distinct?, rng) do
    pairs =
      for {u, i} <- Enum.with_index(vertices),
          {v, j} <- Enum.with_index(vertices),
          i < j,
          do: {u, v}

    m = length(pairs)

    {weights, rng} =
      if distinct? do
        {ws, rx} = Enum.to_list(w_lo..w_hi) |> shuffle_s(rng)
        {Enum.take(ws, m), rx}
      else
        Enum.reduce(1..m, {[], rng}, fn _, {acc, r0} ->
          {w, r1} = rand_between(w_lo, w_hi, r0)
          {[w | acc], r1}
        end)
      end

    edges =
      Enum.zip(pairs, weights)
      |> Enum.map(fn {{u, v}, w} -> %{u: u, v: v, w: w} end)

    {edges, rng}
  end

  defp random_flow_arcs(vertices, m_arcs, {c_lo, c_hi}, rng) do
    # Layered ordering: q (rank 0) -> 1..k -> s (rank n-1), allowing cross-layer arcs without antiparallel pairs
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

  defp random_eulerian_simple_edges(vertices, {e_lo, e_hi}, rng) do
    # Combine two edge-disjoint simple cycles sharing >= 1 vertex to form a simple Eulerian graph
    n = length(vertices)
    {perm1, r1} = shuffle_s(vertices, rng)
    {c1_len, r2} = rand_between(3, max(3, n - 1), r1)
    c1_vs = Enum.take(perm1, c1_len)
    c1_edges = cycle_pairs(c1_vs)

    used = MapSet.new(c1_edges)

    # Pick remaining vertices plus 1 or 2 anchor vertices from c1_vs for a second cycle
    unused_vs = vertices -- c1_vs
    {anchors, r3} = shuffle_s(c1_vs, r2)
    need_from_c1 = max(1, 3 - length(unused_vs))
    {extra_anchor, r4} = rand_between(need_from_c1, min(length(c1_vs), need_from_c1 + 2), r3)
    c2_pool = unused_vs ++ Enum.take(anchors, extra_anchor)
    {c2_vs, r5} = shuffle_s(c2_pool, r4)
    c2_edges = cycle_pairs(c2_vs)

    if Enum.any?(c2_edges, &MapSet.member?(used, &1)) do
      {[], r5}
    else
      all_pairs = c1_edges ++ c2_edges
      used2 = MapSet.union(used, MapSet.new(c2_edges))

      # Optionally add a triangle if total edges < e_lo
      {final_pairs, r6} =
        if length(all_pairs) < e_lo do
          {tri_cand, rx} = shuffle_s(vertices, r5)
          tri_vs = Enum.take(tri_cand, 3)
          tri_edges = cycle_pairs(tri_vs)

          if not Enum.any?(tri_edges, &MapSet.member?(used2, &1)) and
               length(all_pairs) + 3 <= e_hi do
            {all_pairs ++ tri_edges, rx}
          else
            {all_pairs, rx}
          end
        else
          {all_pairs, r5}
        end

      edges =
        final_pairs
        |> Enum.sort_by(fn {u, v} -> {SGraph.natural_key(u), SGraph.natural_key(v)} end)
        |> Enum.map(fn {u, v} -> %{u: u, v: v, w: nil} end)

      {edges, r6}
    end
  end

  defp cycle_pairs(vs) when length(vs) >= 3 do
    (vs ++ [hd(vs)])
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [u, v] ->
      if SGraph.natural_lte?(u, v), do: {u, v}, else: {v, u}
    end)
  end

  defp cycle_pairs(_), do: []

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

  defp random_balanced_supplies_demands(m, n, {q_lo, q_hi}, rng) do
    step = 5
    lo_u = max(1, div(q_lo, step))
    hi_u = max(lo_u + 1, div(q_hi, step))

    # Build a hidden positive integer flow table scaled by 5 so supplies and demands balance cleanly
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

  defp edges_to_upper_cost_matrix(vertices, edges) do
    weight_map =
      Map.new(edges, fn e ->
        {SGraph.format_undirected_pair(e.u, e.v), e.w}
      end)

    cells =
      for {u, i} <- Enum.with_index(vertices) do
        for {v, j} <- Enum.with_index(vertices) do
          if j <= i do
            nil
          else
            Map.get(weight_map, SGraph.format_undirected_pair(u, v), "inf")
          end
        end
      end

    %Instance{
      kind: :matrix,
      rows: vertices,
      cols: vertices,
      cells: cells,
      caption: %{
        en: "Symmetric cost matrix (upper triangle; $\\infty$ = no direct link)",
        es: "Matriz de costos simétrica (triángulo superior; $\\infty$ = sin enlace directo)"
      }
    }
  end

  # ---------- Coordinate Layouts ----------

  defp build_layered_content_graph(directed, vertices, edges) do
    coords = layered_coords(length(vertices))

    v_structs =
      Enum.zip(vertices, coords)
      |> Enum.map(fn {id, {x, y}} -> %{id: id, label: nil, x: x, y: y} end)

    e_structs =
      Enum.map(edges, fn e ->
        %{
          u: e.u,
          v: e.v,
          w: Map.get(e, :w),
          l: Map.get(e, :l),
          c: Map.get(e, :c),
          x: Map.get(e, :x)
        }
      end)

    %Graph{directed: directed, vertices: v_structs, edges: e_structs}
  end

  defp build_flow_content_graph(vertices, edges) do
    coords = layered_coords(length(vertices))

    v_structs =
      Enum.zip(vertices, coords)
      |> Enum.map(fn {id, {x, y}} -> %{id: id, label: nil, x: x, y: y} end)

    e_structs =
      Enum.map(edges, fn e ->
        %{u: e.u, v: e.v, w: nil, l: e.l, c: e.c, x: nil}
      end)

    %Graph{directed: true, vertices: v_structs, edges: e_structs}
  end

  defp build_polygon_content_graph(directed, vertices, edges) do
    n = length(vertices)

    v_structs =
      vertices
      |> Enum.with_index()
      |> Enum.map(fn {id, idx} ->
        angle = :math.pi() - 2.0 * :math.pi() * idx / max(n, 1)
        x = Float.round(3.0 + 2.6 * :math.cos(angle), 3)
        y = Float.round(2.6 + 2.4 * :math.sin(angle), 3)
        %{id: id, label: nil, x: x, y: y}
      end)

    e_structs =
      Enum.map(edges, fn e ->
        %{
          u: e.u,
          v: e.v,
          w: Map.get(e, :w),
          l: nil,
          c: nil,
          x: nil
        }
      end)

    %Graph{directed: directed, vertices: v_structs, edges: e_structs}
  end

  defp layered_coords(5), do: [{0, 1.2}, {2.2, 2.4}, {2.2, 0.0}, {4.4, 2.1}, {6.2, 1.0}]

  defp layered_coords(6),
    do: [{0, 1.2}, {2.1, 2.4}, {2.1, 0.0}, {4.3, 2.4}, {4.3, 0.0}, {6.4, 1.2}]

  defp layered_coords(7),
    do: [{0, 1.2}, {2.0, 2.5}, {2.0, -0.1}, {4.0, 1.2}, {6.0, 2.5}, {6.0, -0.1}, {8.0, 1.2}]

  defp layered_coords(n) do
    Enum.map(0..(n - 1), fn idx ->
      angle = :math.pi() - 2.0 * :math.pi() * idx / max(n, 1)
      {Float.round(3.0 + 2.8 * :math.cos(angle), 3), Float.round(2.5 + 2.2 * :math.sin(angle), 3)}
    end)
  end

  # ---------- Solution Text Formatters ----------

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

  defp format_latex_set([]), do: "\\emptyset"
  defp format_latex_set(list), do: "\\{" <> Enum.join(list, ", ") <> "\\}"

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

  defp format_euler_subcircuits(subs, :en) do
    subs
    |> Enum.with_index(1)
    |> Enum.map(fn {k, idx} ->
      "#{idx}. Sub-circuit from $#{hd(k)}$: $#{Enum.join(k, " - ")}$."
    end)
    |> Enum.join("\n")
  end

  defp format_euler_subcircuits(subs, :es) do
    subs
    |> Enum.with_index(1)
    |> Enum.map(fn {k, idx} ->
      "#{idx}. Subcircuito desde $#{hd(k)}$: $#{Enum.join(k, " - ")}$."
    end)
    |> Enum.join("\n")
  end

  # ---------- Parameter Validation & PRNG Helpers ----------

  defp search_valid(_rng, 0, _fun) do
    raise RuntimeError, "generator failed to find a valid instance within retry budget"
  end

  defp search_valid(rng, attempts_left, fun) do
    case fun.(rng) do
      {:ok, payload, _rng_next} -> payload
      {:retry, rng_next} -> search_valid(rng_next, attempts_left - 1, fun)
    end
  end

  defp parse_int_pair!(params, key, {def_lo, def_hi}, min_allowed, max_allowed) do
    case Map.get(params, key) do
      nil ->
        {def_lo, def_hi}

      [lo, hi]
      when is_integer(lo) and is_integer(hi) and lo <= hi and lo >= min_allowed and
             hi <= max_allowed ->
        {lo, hi}

      n when is_integer(n) and n >= min_allowed and n <= max_allowed ->
        {n, n}

      other ->
        raise ArgumentError, "invalid generator parameter #{inspect(key)}: #{inspect(other)}"
    end
  end

  defp parse_density!(params, key, default) do
    case Map.get(params, key, default) do
      d when is_number(d) and d > 0 and d <= 1.0 -> d * 1.0
      other -> raise ArgumentError, "invalid density parameter #{inspect(key)}: #{inspect(other)}"
    end
  end

  defp rand_between(lo, lo, rng), do: {lo, rng}

  defp rand_between(lo, hi, rng) when lo < hi do
    {k, rng_next} = :rand.uniform_s(hi - lo + 1, rng)
    {lo + k - 1, rng_next}
  end

  defp shuffle_s([], rng), do: {[], rng}

  defp shuffle_s(list, rng) do
    {tagged, rng_out} =
      Enum.reduce(list, {[], rng}, fn item, {acc, r0} ->
        {x, r1} = :rand.uniform_s(r0)
        {[{x, item} | acc], r1}
      end)

    sorted = tagged |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))
    {sorted, rng_out}
  end

  defp random_distinct_points(count, lo, hi, rng) do
    do_random_points(count, lo, hi, MapSet.new(), [], rng)
  end

  defp random_distinct_points_excluding(count, lo, hi, excluded_pt, rng) do
    do_random_points(count, lo, hi, MapSet.new([excluded_pt]), [], rng)
  end

  defp do_random_points(0, _lo, _hi, _seen, acc, rng), do: {Enum.reverse(acc), rng}

  defp do_random_points(left, lo, hi, seen, acc, rng) do
    {x, r1} = rand_between(lo, hi, rng)
    {y, r2} = rand_between(lo, hi, r1)
    pt = {x, y}

    if MapSet.member?(seen, pt) do
      do_random_points(left, lo, hi, seen, acc, r2)
    else
      do_random_points(left - 1, lo, hi, MapSet.put(seen, pt), [pt | acc], r2)
    end
  end

  defp build_metric_distance_matrix(coords, metric) do
    indexed = Enum.with_index(coords)

    for {{x1, y1}, i} <- indexed do
      for {{x2, y2}, j} <- indexed do
        if i == j do
          nil
        else
          dx = abs(x1 - x2)
          dy = abs(y1 - y2)

          case metric do
            "manhattan" -> max(1, dx + dy)
            "euclidean" -> max(1, round(:math.sqrt(dx * dx + dy * dy)))
          end
        end
      end
    end
  end

  defp format_tour_tex(vertices) do
    Enum.join(vertices, "\\text{-}")
  end
end
