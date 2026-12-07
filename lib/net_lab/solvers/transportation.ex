defmodule NetLab.Solvers.Transportation do
  @moduledoc """
  Pure Elixir transportation solvers and exact small-instance LP evaluator:

    * `increasing_costs/4` — cheapest open cell heuristic (ties: smallest row index, then col)
    * `vogel/4` — Vogel's approximation method with per-step row & column regrets
    * `balance/3` — checks balance or adds a 0-cost dummy supplier/demander
    * `optimal/3` — exact minimum-cost transport plan on small balanced instances via
      stepping-stone / MODI basis improvement (for verification and property tests)
  """

  @doc """
  Method of increasing costs on a balanced transportation problem (`sum(a) == sum(b)`).

  ## Options
    * `:row_labels` — list of supplier labels (default `["1", ..., "m"]`)
    * `:col_labels` — list of demander labels (default `["m+1", ..., "m+n"]`)
  """
  @spec increasing_costs([number()], [number()], [[number()]], keyword()) :: map()
  def increasing_costs(a, b, costs, opts \\ []) do
    validate_balanced!(a, b, costs)
    m = length(a)
    n = length(b)

    row_labels =
      Keyword.get_lazy(opts, :row_labels, fn -> Enum.map(1..m, &Integer.to_string/1) end)

    col_labels =
      Keyword.get_lazy(opts, :col_labels, fn ->
        Enum.map((m + 1)..(m + n), &Integer.to_string/1)
      end)

    init_state = %{
      rem_a: Map.new(Enum.with_index(a), fn {v, idx} -> {idx, v} end),
      rem_b: Map.new(Enum.with_index(b), fn {v, idx} -> {idx, v} end),
      open_rows: MapSet.new(0..(m - 1)),
      open_cols: MapSet.new(0..(n - 1)),
      plan: Map.new(for r <- 0..(m - 1), c <- 0..(n - 1), do: {{r, c}, 0}),
      steps_rev: []
    }

    final = do_increasing_loop(init_state, costs, row_labels, col_labels)
    steps = Enum.reverse(final.steps_rev)
    plan_matrix = plan_to_matrix(final.plan, m, n)
    total_cost = compute_total_cost(plan_matrix, costs)

    %{
      plan: plan_matrix,
      cost: total_cost,
      chosen_cells: Enum.map(steps, & &1.cell),
      trace: steps
    }
  end

  defp do_increasing_loop(state, costs, row_labels, col_labels) do
    if MapSet.size(state.open_rows) == 0 or MapSet.size(state.open_cols) == 0 do
      state
    else
      {r, c, unit_cost} =
        for r <- Enum.sort(state.open_rows),
            c <- Enum.sort(state.open_cols) do
          {r, c, cost_at(costs, r, c)}
        end
        |> Enum.min_by(fn {r, c, w} -> {w, r, c} end)

      allocate_and_continue(state, r, c, unit_cost, costs, row_labels, col_labels, nil)
      |> do_increasing_loop(costs, row_labels, col_labels)
    end
  end

  @doc """
  Vogel's approximation method on a balanced transportation problem.
  Computes regrets for every step where at least 2 rows and 2 columns remain open;
  once a single row or single column remains open, regrets are undefined and the
  remaining open cells are forced.
  """
  @spec vogel([number()], [number()], [[number()]], keyword()) :: map()
  def vogel(a, b, costs, opts \\ []) do
    validate_balanced!(a, b, costs)
    m = length(a)
    n = length(b)

    row_labels =
      Keyword.get_lazy(opts, :row_labels, fn -> Enum.map(1..m, &Integer.to_string/1) end)

    col_labels =
      Keyword.get_lazy(opts, :col_labels, fn ->
        Enum.map((m + 1)..(m + n), &Integer.to_string/1)
      end)

    init_state = %{
      rem_a: Map.new(Enum.with_index(a), fn {v, idx} -> {idx, v} end),
      rem_b: Map.new(Enum.with_index(b), fn {v, idx} -> {idx, v} end),
      open_rows: MapSet.new(0..(m - 1)),
      open_cols: MapSet.new(0..(n - 1)),
      plan: Map.new(for r <- 0..(m - 1), c <- 0..(n - 1), do: {{r, c}, 0}),
      regret_steps_rev: [],
      all_steps_rev: []
    }

    final = do_vogel_loop(init_state, 1, m, n, costs, row_labels, col_labels)
    regret_steps = Enum.reverse(final.regret_steps_rev)
    plan_matrix = plan_to_matrix(final.plan, m, n)
    total_cost = compute_total_cost(plan_matrix, costs)

    columns =
      ["step"] ++
        Enum.map(row_labels, &"r#{&1}") ++
        Enum.map(col_labels, &"c#{&1}") ++
        ["cell", "amount"]

    column_types =
      [:number] ++
        List.duplicate(:number, m + n) ++
        [:token, :number]

    table_rows =
      Enum.map(regret_steps, fn s ->
        [s.step] ++ s.row_regrets ++ s.col_regrets ++ [s.cell, s.amount]
      end)

    %{
      plan: plan_matrix,
      cost: total_cost,
      trace: regret_steps,
      all_steps: Enum.reverse(final.all_steps_rev),
      columns: columns,
      column_types: column_types,
      table_rows: table_rows
    }
  end

  defp do_vogel_loop(state, step, m, n, costs, row_labels, col_labels) do
    open_r_count = MapSet.size(state.open_rows)
    open_c_count = MapSet.size(state.open_cols)

    cond do
      open_r_count == 0 or open_c_count == 0 ->
        state

      open_r_count >= 2 and open_c_count >= 2 ->
        open_rs = Enum.sort(state.open_rows)
        open_cs = Enum.sort(state.open_cols)

        row_regrets =
          Enum.map(0..(m - 1), fn r ->
            if MapSet.member?(state.open_rows, r) do
              line_regret(Enum.map(open_cs, &cost_at(costs, r, &1)))
            else
              "-"
            end
          end)

        col_regrets =
          Enum.map(0..(n - 1), fn c ->
            if MapSet.member?(state.open_cols, c) do
              line_regret(Enum.map(open_rs, &cost_at(costs, &1, c)))
            else
              "-"
            end
          end)

        candidates =
          for(r <- open_rs, do: {-Enum.at(row_regrets, r), 0, r}) ++
            for(c <- open_cs, do: {-Enum.at(col_regrets, c), 1, c})

        {_neg_reg, kind, line_idx} = Enum.min(candidates)

        {chosen_r, chosen_c} =
          if kind == 0 do
            best_c = Enum.min_by(open_cs, &{cost_at(costs, line_idx, &1), &1})
            {line_idx, best_c}
          else
            best_r = Enum.min_by(open_rs, &{cost_at(costs, &1, line_idx), &1})
            {best_r, line_idx}
          end

        q = min(Map.fetch!(state.rem_a, chosen_r), Map.fetch!(state.rem_b, chosen_c))
        cell_tok = "(#{Enum.at(row_labels, chosen_r)},#{Enum.at(col_labels, chosen_c)})"

        reg_entry = %{
          step: step,
          row_regrets: row_regrets,
          col_regrets: col_regrets,
          cell: cell_tok,
          row: chosen_r,
          col: chosen_c,
          amount: q
        }

        next_state =
          state
          |> apply_allocation(chosen_r, chosen_c, q, cell_tok, cost_at(costs, chosen_r, chosen_c))
          |> Map.update!(:regret_steps_rev, &[reg_entry | &1])

        do_vogel_loop(next_state, step + 1, m, n, costs, row_labels, col_labels)

      true ->
        # Single open row or single open column left: remaining allocations are forced
        open_rs = Enum.sort(state.open_rows)
        open_cs = Enum.sort(state.open_cols)

        {chosen_r, chosen_c} =
          for(r <- open_rs, c <- open_cs, do: {r, c})
          |> Enum.min_by(fn {r, c} -> {cost_at(costs, r, c), r, c} end)

        q = min(Map.fetch!(state.rem_a, chosen_r), Map.fetch!(state.rem_b, chosen_c))
        cell_tok = "(#{Enum.at(row_labels, chosen_r)},#{Enum.at(col_labels, chosen_c)})"

        next_state =
          apply_allocation(
            state,
            chosen_r,
            chosen_c,
            q,
            cell_tok,
            cost_at(costs, chosen_r, chosen_c)
          )

        do_vogel_loop(next_state, step, m, n, costs, row_labels, col_labels)
    end
  end

  defp line_regret(values) do
    [m1, m2 | _] = Enum.sort(values)
    m2 - m1
  end

  defp allocate_and_continue(state, r, c, unit_cost, _costs, row_labels, col_labels, _extra) do
    q = min(Map.fetch!(state.rem_a, r), Map.fetch!(state.rem_b, c))
    cell_tok = "(#{Enum.at(row_labels, r)},#{Enum.at(col_labels, c)})"

    rem_a = Map.put(state.rem_a, r, Map.fetch!(state.rem_a, r) - q)
    rem_b = Map.put(state.rem_b, c, Map.fetch!(state.rem_b, c) - q)

    open_rows =
      if Map.fetch!(rem_a, r) == 0, do: MapSet.delete(state.open_rows, r), else: state.open_rows

    open_cols =
      if Map.fetch!(rem_b, c) == 0, do: MapSet.delete(state.open_cols, c), else: state.open_cols

    step_entry = %{cell: cell_tok, row: r, col: c, amount: q, unit_cost: unit_cost}

    %{
      state
      | rem_a: rem_a,
        rem_b: rem_b,
        open_rows: open_rows,
        open_cols: open_cols,
        plan: Map.update!(state.plan, {r, c}, &(&1 + q)),
        steps_rev: [step_entry | state.steps_rev]
    }
  end

  defp apply_allocation(state, r, c, q, cell_tok, unit_cost) do
    rem_a = Map.put(state.rem_a, r, Map.fetch!(state.rem_a, r) - q)
    rem_b = Map.put(state.rem_b, c, Map.fetch!(state.rem_b, c) - q)

    open_rows =
      if Map.fetch!(rem_a, r) == 0, do: MapSet.delete(state.open_rows, r), else: state.open_rows

    open_cols =
      if Map.fetch!(rem_b, c) == 0, do: MapSet.delete(state.open_cols, c), else: state.open_cols

    step_entry = %{cell: cell_tok, row: r, col: c, amount: q, unit_cost: unit_cost}

    %{
      state
      | rem_a: rem_a,
        rem_b: rem_b,
        open_rows: open_rows,
        open_cols: open_cols,
        plan: Map.update!(state.plan, {r, c}, &(&1 + q)),
        all_steps_rev: [step_entry | state.all_steps_rev]
    }
  end

  @doc """
  Balances an unbalanced transportation instance by adding a 0-cost dummy column
  (excess supply) or 0-cost dummy row (excess demand).
  """
  @spec balance([number()], [number()], [[number()]]) :: %{
          status: :balanced | :excess_supply | :excess_demand,
          a: [number()],
          b: [number()],
          costs: [[number()]]
        }
  def balance(a, b, costs) do
    sum_a = Enum.sum(a)
    sum_b = Enum.sum(b)

    cond do
      sum_a == sum_b ->
        %{status: :balanced, a: a, b: b, costs: costs}

      sum_a > sum_b ->
        diff = sum_a - sum_b
        new_costs = Enum.map(costs, &(&1 ++ [0]))
        %{status: :excess_supply, a: a, b: b ++ [diff], costs: new_costs}

      true ->
        diff = sum_b - sum_a
        dummy_row = List.duplicate(0, length(b))
        %{status: :excess_demand, a: a ++ [diff], b: b, costs: costs ++ [dummy_row]}
    end
  end

  @doc """
  Computes the exact minimum transportation cost on small balanced instances (`m, n <= 6`)
  using the MODI / stepping-stone basis simplex method starting from the Northwest-Corner /
  Vogel spanning-tree basis.
  """
  @spec optimal([number()], [number()], [[number()]]) :: %{plan: [[number()]], cost: number()}
  def optimal(a, b, costs) do
    validate_balanced!(a, b, costs)
    m = length(a)
    n = length(b)
    {init_plan, init_basis} = northwest_tree_basis(a, b)
    final_plan = modi_improve(init_plan, init_basis, m, n, costs, 0)
    mat = plan_to_matrix(final_plan, m, n)
    %{plan: mat, cost: compute_total_cost(mat, costs)}
  end

  defp northwest_tree_basis(a, b) do
    m = length(a)
    n = length(b)
    rem_a = Map.new(Enum.with_index(a), fn {v, i} -> {i, v} end)
    rem_b = Map.new(Enum.with_index(b), fn {v, j} -> {j, v} end)
    plan = Map.new(for r <- 0..(m - 1), c <- 0..(n - 1), do: {{r, c}, 0})
    do_nw(0, 0, m, n, rem_a, rem_b, plan, MapSet.new())
  end

  defp do_nw(r, c, m, n, rem_a, rem_b, plan, basis) when r < m and c < n do
    ar = Map.fetch!(rem_a, r)
    bc = Map.fetch!(rem_b, c)
    q = min(ar, bc)
    plan = Map.put(plan, {r, c}, q)
    basis = MapSet.put(basis, {r, c})
    rem_a = Map.put(rem_a, r, ar - q)
    rem_b = Map.put(rem_b, c, bc - q)

    cond do
      r == m - 1 and c == n - 1 ->
        {plan, basis}

      ar - q == 0 and r < m - 1 ->
        do_nw(r + 1, c, m, n, rem_a, rem_b, plan, basis)

      true ->
        do_nw(r, c + 1, m, n, rem_a, rem_b, plan, basis)
    end
  end

  defp modi_improve(plan, _basis, _m, _n, _costs, iter) when iter > 200, do: plan

  defp modi_improve(plan, basis, m, n, costs, iter) do
    {u, v} = compute_potentials(basis, m, n, costs)

    non_basic =
      for r <- 0..(m - 1),
          c <- 0..(n - 1),
          not MapSet.member?(basis, {r, c}) do
        rc = cost_at(costs, r, c) - Map.fetch!(u, r) - Map.fetch!(v, c)
        {rc, r, c}
      end

    case Enum.filter(non_basic, fn {rc, _, _} -> rc < -1.0e-9 end) do
      [] ->
        plan

      negatives ->
        {_best_rc, enter_r, enter_c} = Enum.min_by(negatives, fn {rc, r, c} -> {rc, r, c} end)
        cycle = find_stepping_stone_cycle(basis, enter_r, enter_c)

        minus_cells =
          cycle
          |> Enum.with_index()
          |> Enum.filter(fn {_cell, idx} -> rem(idx, 2) == 1 end)
          |> Enum.map(&elem(&1, 0))

        leave_cell = Enum.min_by(minus_cells, fn cell -> {Map.fetch!(plan, cell), cell} end)
        theta = Map.fetch!(plan, leave_cell)

        new_plan =
          cycle
          |> Enum.with_index()
          |> Enum.reduce(plan, fn {cell, idx}, acc ->
            delta = if rem(idx, 2) == 0, do: theta, else: -theta
            Map.update!(acc, cell, &(&1 + delta))
          end)

        new_basis =
          basis
          |> MapSet.delete(leave_cell)
          |> MapSet.put({enter_r, enter_c})

        modi_improve(new_plan, new_basis, m, n, costs, iter + 1)
    end
  end

  defp compute_potentials(basis, _m, _n, costs) do
    do_potentials(MapSet.to_list(basis), %{0 => 0}, %{}, costs)
  end

  defp do_potentials(basis_list, u, v, costs) do
    {u_next, v_next, changed?} =
      Enum.reduce(basis_list, {u, v, false}, fn {r, c}, {u_acc, v_acc, ch?} ->
        c_rc = cost_at(costs, r, c)

        cond do
          Map.has_key?(u_acc, r) and not Map.has_key?(v_acc, c) ->
            {u_acc, Map.put(v_acc, c, c_rc - Map.fetch!(u_acc, r)), true}

          Map.has_key?(v_acc, c) and not Map.has_key?(u_acc, r) ->
            {Map.put(u_acc, r, c_rc - Map.fetch!(v_acc, c)), v_acc, true}

          true ->
            {u_acc, v_acc, ch?}
        end
      end)

    if changed? do
      do_potentials(basis_list, u_next, v_next, costs)
    else
      {u_next, v_next}
    end
  end

  defp find_stepping_stone_cycle(basis, enter_r, enter_c) do
    start = {enter_r, enter_c}
    cells = MapSet.put(basis, start)
    dfs_cycle(cells, start, start, :row, MapSet.new(), [start])
  end

  defp dfs_cycle(cells, start, {curr_r, curr_c}, next_axis, visited, path_rev) do
    candidates =
      case next_axis do
        :row ->
          for {r, c} <- cells, r == curr_r, c != curr_c, do: {r, c}

        :col ->
          for {r, c} <- cells, c == curr_c, r != curr_r, do: {r, c}
      end

    flip_axis = if next_axis == :row, do: :col, else: :row

    Enum.find_value(candidates, fn cand ->
      cond do
        cand == start and length(path_rev) >= 4 ->
          Enum.reverse(path_rev)

        not MapSet.member?(visited, cand) and cand != start ->
          dfs_cycle(cells, start, cand, flip_axis, MapSet.put(visited, cand), [cand | path_rev])

        true ->
          nil
      end
    end)
  end

  defp validate_balanced!(a, b, costs) do
    if a == [] or b == [] do
      raise ArgumentError, "supply and demand lists must be non-empty"
    end

    if length(costs) != length(a) or Enum.any?(costs, &(length(&1) != length(b))) do
      raise ArgumentError, "cost matrix dimensions must match length(a) x length(b)"
    end

    if Enum.sum(a) != Enum.sum(b) do
      raise ArgumentError,
            "transportation problem is unbalanced: sum(a)=#{Enum.sum(a)} != sum(b)=#{Enum.sum(b)}"
    end
  end

  defp cost_at(costs, r, c), do: costs |> Enum.at(r) |> Enum.at(c)

  defp plan_to_matrix(plan_map, m, n) do
    for r <- 0..(m - 1) do
      for c <- 0..(n - 1), do: Map.fetch!(plan_map, {r, c})
    end
  end

  defp compute_total_cost(plan_matrix, costs) do
    Enum.zip(plan_matrix, costs)
    |> Enum.reduce(0, fn {p_row, c_row}, acc ->
      row_sum =
        Enum.zip(p_row, c_row)
        |> Enum.reduce(0, fn {x, c}, r_acc -> r_acc + x * c end)

      acc + row_sum
    end)
  end
end
