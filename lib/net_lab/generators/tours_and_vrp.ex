defmodule NetLab.Generators.ToursAndVrp do
  @moduledoc """
  Seeded problem generator builder for Eulerian circuits (`euler_trace`),
  Chinese Postman (`postman_trace`), TSP (`one_tree`, `nearest_neighbor`,
  `two_opt_gain`), and CVRP (`savings_routes`).
  """

  @behaviour NetLab.Generators.Builder

  import NetLab.Generators.Helpers

  alias NetLab.Content.Instance
  alias NetLab.Solvers.{Euler, Postman, Tsp, Vrp}
  alias NetLab.Solvers.Graph, as: SGraph

  @impl true
  def supported_generators do
    [
      "euler_trace",
      "postman_trace",
      "one_tree",
      "nearest_neighbor",
      "two_opt_gain",
      "savings_routes"
    ]
  end

  @impl true
  def build("euler_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 7}, 4, 9)
    {e_lo, e_hi} = parse_int_pair!(params, "edges", {8, 11}, 6, 18)
    min_sub = Map.get(params, "min_subcircuits", 2)

    search_valid(rng, default_max_attempts() * 3, fn r0 ->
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

  def build("postman_trace", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 7}, 4, 9)
    {e_lo, e_hi} = parse_int_pair!(params, "edges", {7, 10}, 5, 16)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {2, 9}, 1, 50)
    target_odd = Map.get(params, "odd_vertices", 4)
    unique_m? = Map.get(params, "unique_matching", true) == true

    search_valid(rng, default_max_attempts() * 3, fn r0 ->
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

  def build("one_tree", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {5, 6}, 4, 8)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {2, 30}, 1, 200)
    unique? = Map.get(params, "unique", true) == true

    search_valid(rng, default_max_attempts(), fn r0 ->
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

  def build("nearest_neighbor", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {6, 7}, 4, 9)
    {w_lo, w_hi} = parse_int_pair!(params, "weights", {2, 40}, 1, 300)
    no_ties? = Map.get(params, "no_ties", true) == true

    search_valid(rng, default_max_attempts(), fn r0 ->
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

  def build("two_opt_gain", params, rng) do
    {v_lo, v_hi} = parse_int_pair!(params, "vertices", {6, 7}, 4, 9)
    metric = Map.get(params, "metric", "manhattan")
    unique? = Map.get(params, "unique", true) == true

    if metric not in ["manhattan", "euclidean"] do
      raise ArgumentError, "invalid metric parameter: #{inspect(metric)}"
    end

    search_valid(rng, default_max_attempts() * 3, fn r0 ->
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

  def build("savings_routes", params, rng) do
    {c_lo, c_hi} = parse_int_pair!(params, "customers", {5, 7}, 3, 8)
    capacity = Map.get(params, "capacity", 10)
    unique? = Map.get(params, "unique", true) == true

    if not is_integer(capacity) or capacity < 2 or capacity > 100 do
      raise ArgumentError, "invalid capacity parameter: #{inspect(capacity)}"
    end

    max_demand = max(2, min(capacity - 2, div(capacity, 2)))

    search_valid(rng, default_max_attempts() * 4, fn r0 ->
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

  defp random_eulerian_simple_edges(vertices, {e_lo, e_hi}, rng) do
    n = length(vertices)
    {perm1, r1} = shuffle_s(vertices, rng)
    {c1_len, r2} = rand_between(3, max(3, n - 1), r1)
    c1_vs = Enum.take(perm1, c1_len)
    c1_edges = cycle_pairs(c1_vs)

    used = MapSet.new(c1_edges)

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
end
