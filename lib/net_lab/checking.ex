defmodule NetLab.Checking do
  @moduledoc """
  Normalises and checks user answers against `%NetLab.Content.Answer{}` (or plain map)
  specifications across all supported answer kinds:

    * `:number` — exact or within `tolerance` (supports `"inf"` / `"∞"` and decimal comma)
    * `:choice` — single 0-based option index
    * `:multi_choice` — set of 0-based option indices with partial credit
    * `:sequence` — ordered list of tokens (optional `accept_reversed: true`)
    * `:set` — unordered set of tokens (optional `undirected_pairs: true`)
    * `:table` — row-by-row grid with typed columns (`:number`, `:token`, `:set`), reporting
      every wrong cell and `first_wrong: %{row: r, col: c, ...}`
    * `:matrix` — fixed-dimension cell-by-cell grid (`"inf"` / `"∞"`, `"-"`, numbers), reporting
      `first_wrong: %{row: r, col: c, ...}`
    * `:self_check` — returns the rubric (and evaluates checked rubric items when provided)
  """

  alias NetLab.Content.Answer

  @float_eps 1.0e-9

  @type status :: :ok | :partial | :wrong | :self_check

  @type wrong_cell :: %{
          row: non_neg_integer(),
          col: non_neg_integer(),
          column: String.t() | nil,
          expected: term(),
          actual: term()
        }

  @type result :: {status(), map()}

  @doc """
  Checks `user_input` against `answer_spec` (`%NetLab.Content.Answer{}` or map with `:kind`).
  Never raises on malformed user input.
  """
  @spec check(Answer.t() | map(), term()) :: result()
  def check(%Answer{} = spec, input), do: do_check(spec.kind, spec, input)

  def check(%{} = raw_spec, input) do
    spec = %Answer{
      kind: Map.fetch!(raw_spec, :kind),
      value: Map.get(raw_spec, :value),
      tolerance: Map.get(raw_spec, :tolerance),
      options: Map.get(raw_spec, :options),
      options_html: Map.get(raw_spec, :options_html),
      accept_reversed: Map.get(raw_spec, :accept_reversed),
      undirected_pairs: Map.get(raw_spec, :undirected_pairs),
      columns: Map.get(raw_spec, :columns),
      column_types: Map.get(raw_spec, :column_types),
      rubric: Map.get(raw_spec, :rubric),
      rubric_html: Map.get(raw_spec, :rubric_html)
    }

    do_check(spec.kind, spec, input)
  end

  # ---------- 1. Number ----------

  defp do_check(:number, %Answer{value: expected_raw, tolerance: tol}, input) do
    tol_val = if is_number(tol) and tol > 0, do: tol * 1.0, else: 0.0
    {:ok, expected} = parse_number_or_special(expected_raw)

    case parse_number_or_special(input) do
      {:ok, :empty} ->
        {:wrong, %{kind: :number, score: 0.0, reason: :empty, expected: expected_raw}}

      {:ok, actual} ->
        if numbers_match?(expected, actual, tol_val) do
          {:ok, %{kind: :number, score: 1.0, actual: actual, expected: expected_raw}}
        else
          {:wrong, %{kind: :number, score: 0.0, actual: actual, expected: expected_raw}}
        end

      :error ->
        {:wrong, %{kind: :number, score: 0.0, reason: :invalid_number, expected: expected_raw}}
    end
  end

  # ---------- 2. Choice ----------

  defp do_check(:choice, %Answer{value: expected}, input) when is_integer(expected) do
    case parse_index(input) do
      {:ok, ^expected} ->
        {:ok, %{kind: :choice, score: 1.0, actual: expected, expected: expected}}

      {:ok, actual} ->
        {:wrong, %{kind: :choice, score: 0.0, actual: actual, expected: expected}}

      :error ->
        {:wrong, %{kind: :choice, score: 0.0, reason: :empty, expected: expected}}
    end
  end

  # ---------- 3. Multi-choice ----------

  defp do_check(:multi_choice, %Answer{value: expected_list}, input)
       when is_list(expected_list) do
    expected_set = MapSet.new(expected_list)
    actual_set = parse_index_set(input)

    cond do
      MapSet.size(actual_set) == 0 and MapSet.size(expected_set) > 0 ->
        {:wrong,
         %{
           kind: :multi_choice,
           score: 0.0,
           reason: :empty,
           missing: Enum.sort(expected_set),
           extra: []
         }}

      MapSet.equal?(actual_set, expected_set) ->
        {:ok,
         %{
           kind: :multi_choice,
           score: 1.0,
           actual: Enum.sort(actual_set),
           missing: [],
           extra: []
         }}

      true ->
        tp = MapSet.intersection(actual_set, expected_set) |> MapSet.size()
        fp = MapSet.difference(actual_set, expected_set) |> MapSet.size()
        missing = MapSet.difference(expected_set, actual_set) |> Enum.sort()
        extra = MapSet.difference(actual_set, expected_set) |> Enum.sort()
        denom = max(MapSet.size(expected_set), 1)
        raw_score = max(0.0, (tp - fp) / denom)

        status = if tp > 0 and raw_score > 0.0, do: :partial, else: :wrong

        {status,
         %{
           kind: :multi_choice,
           score: Float.round(raw_score, 4),
           actual: Enum.sort(actual_set),
           missing: missing,
           extra: extra
         }}
    end
  end

  # ---------- 4. Sequence ----------

  defp do_check(:sequence, %Answer{value: expected_raw, accept_reversed: rev?} = spec, input)
       when is_list(expected_raw) do
    undirected? = spec.undirected_pairs == true
    allow_hyphen_split? = not Enum.any?(expected_raw, &token_has_hyphen?/1)
    expected = Enum.map(expected_raw, &normalize_token(&1, undirected: undirected?))

    actual =
      input
      |> split_tokens(strip_outer_braces: false, split_hyphens: allow_hyphen_split?)
      |> Enum.map(&normalize_token(&1, undirected: undirected?))

    cond do
      actual == [] and expected != [] ->
        {:wrong, %{kind: :sequence, score: 0.0, reason: :empty, actual: [], expected: expected}}

      actual == expected ->
        {:ok, %{kind: :sequence, score: 1.0, actual: actual, reversed?: false}}

      rev? == true and actual == Enum.reverse(expected) ->
        {:ok, %{kind: :sequence, score: 1.0, actual: actual, reversed?: true}}

      true ->
        first_wrong_idx = first_mismatch_index(expected, actual)

        {:wrong,
         %{
           kind: :sequence,
           score: 0.0,
           actual: actual,
           expected: expected,
           first_wrong_index: first_wrong_idx
         }}
    end
  end

  # ---------- 5. Set ----------

  defp do_check(:set, %Answer{value: expected_raw, undirected_pairs: undirected?}, input)
       when is_list(expected_raw) do
    undir = undirected? == true
    accept_square_pairs? = Enum.any?(expected_raw, &looks_like_paren_pair?/1)
    cluster_sets? = Enum.any?(expected_raw, &braced_set_token?/1)

    norm_opts = [
      undirected: undir,
      square_to_paren_pair: accept_square_pairs?,
      cluster_sets: cluster_sets?
    ]

    expected_map =
      Map.new(expected_raw, fn raw ->
        {normalize_token(raw, norm_opts), to_string(raw)}
      end)

    expected_set = MapSet.new(Map.keys(expected_map))

    actual_tokens =
      case parse_set_tokens(input, norm_opts) do
        {:empty_input, []} -> :empty_input
        {:explicit_empty, []} -> []
        {:tokens, list} -> list
      end

    case actual_tokens do
      :empty_input when expected_raw != [] ->
        {:wrong,
         %{
           kind: :set,
           score: 0.0,
           reason: :empty,
           missing: Enum.sort(expected_set),
           extra: []
         }}

      :empty_input ->
        {:wrong, %{kind: :set, score: 0.0, reason: :empty, missing: [], extra: []}}

      list ->
        actual_set = MapSet.new(list)

        if MapSet.equal?(actual_set, expected_set) do
          {:ok, %{kind: :set, score: 1.0, actual: Enum.sort(actual_set), missing: [], extra: []}}
        else
          tp = MapSet.intersection(actual_set, expected_set) |> MapSet.size()
          fp = MapSet.difference(actual_set, expected_set) |> MapSet.size()
          missing = MapSet.difference(expected_set, actual_set) |> Enum.sort()
          extra = MapSet.difference(actual_set, expected_set) |> Enum.sort()
          denom = max(MapSet.size(expected_set), 1)
          raw_score = max(0.0, (tp - fp) / denom)
          status = if tp > 0 and raw_score > 0.0, do: :partial, else: :wrong

          {status,
           %{
             kind: :set,
             score: Float.round(raw_score, 4),
             actual: Enum.sort(actual_set),
             missing: missing,
             extra: extra
           }}
        end
    end
  end

  # ---------- 6. Table ----------

  defp do_check(
         :table,
         %Answer{value: expected_rows, columns: columns, column_types: col_types},
         input
       )
       when is_list(expected_rows) and is_list(columns) and is_list(col_types) do
    actual_rows = normalize_grid_input(input, length(columns))
    exp_row_count = length(expected_rows)
    act_row_count = length(actual_rows)
    col_count = length(columns)
    total_expected_cells = max(exp_row_count * col_count, 1)

    max_rows = max(exp_row_count, act_row_count)

    {wrong_cells_rev, correct_count} =
      Enum.reduce(0..(max_rows - 1)//1, {[], 0}, fn r_idx, {acc_wrong, acc_ok} ->
        exp_row = Enum.at(expected_rows, r_idx)
        act_row = Enum.at(actual_rows, r_idx)

        cond do
          is_list(exp_row) and is_list(act_row) ->
            Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
              col_name = Enum.at(columns, c_idx)
              col_type = Enum.at(col_types, c_idx)
              exp_cell = Enum.at(exp_row, c_idx)
              act_cell = Enum.at(act_row, c_idx)

              if table_cell_matches?(col_type, exp_cell, act_cell) do
                {w_acc, ok_acc + 1}
              else
                entry = %{
                  row: r_idx,
                  col: c_idx,
                  column: col_name,
                  expected: exp_cell,
                  actual: act_cell
                }

                {[entry | w_acc], ok_acc}
              end
            end)

          is_list(exp_row) and is_nil(act_row) ->
            # Missing row in user input: mark column 0 (and all columns) wrong starting at col 0
            Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
              entry = %{
                row: r_idx,
                col: c_idx,
                column: Enum.at(columns, c_idx),
                expected: Enum.at(exp_row, c_idx),
                actual: nil
              }

              {[entry | w_acc], ok_acc}
            end)

          is_nil(exp_row) and is_list(act_row) ->
            # Extra row supplied by user beyond expected rows: mark every cell in the extra row wrong
            Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
              entry = %{
                row: r_idx,
                col: c_idx,
                column: Enum.at(columns, c_idx),
                expected: nil,
                actual: Enum.at(act_row, c_idx)
              }

              {[entry | w_acc], ok_acc}
            end)

          true ->
            {acc_wrong, acc_ok}
        end
      end)

    wrong_cells = Enum.reverse(wrong_cells_rev)
    first_wrong = List.first(wrong_cells)
    extra_rows = max(0, act_row_count - exp_row_count)

    penalty_denom = total_expected_cells + extra_rows * col_count
    score = Float.round(correct_count / max(penalty_denom, 1), 4)

    status =
      cond do
        wrong_cells == [] and act_row_count == exp_row_count -> :ok
        correct_count > 0 -> :partial
        true -> :wrong
      end

    {status,
     %{
       kind: :table,
       score: if(status == :ok, do: 1.0, else: score),
       first_wrong: first_wrong,
       wrong_cells: wrong_cells,
       expected_rows: exp_row_count,
       actual_rows: act_row_count,
       row_count_match?: act_row_count == exp_row_count
     }}
  end

  # ---------- 7. Matrix ----------

  defp do_check(:matrix, %Answer{value: expected_rows}, input)
       when is_list(expected_rows) do
    exp_row_count = length(expected_rows)
    col_count = expected_rows |> List.first([]) |> length()
    actual_rows = normalize_grid_input(input, col_count)
    act_row_count = length(actual_rows)
    max_rows = max(exp_row_count, act_row_count)

    {wrong_cells_rev, correct_count} =
      if max_rows == 0 or col_count == 0 do
        {[], 0}
      else
        Enum.reduce(0..(max_rows - 1)//1, {[], 0}, fn r_idx, {acc_wrong, acc_ok} ->
          exp_row = Enum.at(expected_rows, r_idx)
          act_row = Enum.at(actual_rows, r_idx)

          cond do
            is_list(exp_row) and is_list(act_row) ->
              Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
                exp_cell = Enum.at(exp_row, c_idx)
                act_cell = Enum.at(act_row, c_idx)

                if matrix_cell_matches?(exp_cell, act_cell) do
                  {w_acc, ok_acc + 1}
                else
                  entry = %{
                    row: r_idx,
                    col: c_idx,
                    column: nil,
                    expected: exp_cell,
                    actual: act_cell
                  }

                  {[entry | w_acc], ok_acc}
                end
              end)

            is_list(exp_row) and is_nil(act_row) ->
              Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
                entry = %{
                  row: r_idx,
                  col: c_idx,
                  column: nil,
                  expected: Enum.at(exp_row, c_idx),
                  actual: nil
                }

                {[entry | w_acc], ok_acc}
              end)

            is_nil(exp_row) and is_list(act_row) ->
              Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
                entry = %{
                  row: r_idx,
                  col: c_idx,
                  column: nil,
                  expected: nil,
                  actual: Enum.at(act_row, c_idx)
                }

                {[entry | w_acc], ok_acc}
              end)

            true ->
              {acc_wrong, acc_ok}
          end
        end)
      end

    wrong_cells = Enum.reverse(wrong_cells_rev)
    first_wrong = List.first(wrong_cells)
    total_cells = max(exp_row_count * col_count, 1)
    score = Float.round(correct_count / total_cells, 4)

    status =
      cond do
        wrong_cells == [] and act_row_count == exp_row_count -> :ok
        correct_count > 0 -> :partial
        true -> :wrong
      end

    {status,
     %{
       kind: :matrix,
       score: if(status == :ok, do: 1.0, else: score),
       first_wrong: first_wrong,
       wrong_cells: wrong_cells,
       expected_rows: exp_row_count,
       expected_cols: col_count,
       actual_rows: act_row_count
     }}
  end

  # ---------- 8. Self-check ----------

  defp do_check(:self_check, %Answer{rubric: rubric, rubric_html: rubric_html}, input) do
    items = rubric || []
    total = length(items)

    case extract_rubric_checked(input, total) do
      :ungraded ->
        {:self_check,
         %{
           kind: :self_check,
           rubric: items,
           rubric_html: rubric_html,
           checked: [],
           total: total,
           score: nil
         }}

      {:graded, checked_indices} ->
        count = length(checked_indices)
        score = if total > 0, do: Float.round(count / total, 4), else: 1.0

        status =
          cond do
            count == total -> :ok
            count > 0 -> :partial
            true -> :wrong
          end

        {status,
         %{
           kind: :self_check,
           rubric: items,
           rubric_html: rubric_html,
           checked: checked_indices,
           total: total,
           score: score
         }}
    end
  end

  # ---------- Cell Matchers ----------

  defp table_cell_matches?(:number, expected, actual) do
    with {:ok, exp_val} when exp_val != :empty <- parse_number_or_special(expected),
         {:ok, act_val} when act_val != :empty <- parse_number_or_special(actual) do
      numbers_match?(exp_val, act_val, 0.0)
    else
      _ -> false
    end
  end

  defp table_cell_matches?(:set, expected, actual) do
    {:ok, exp_set} = parse_cell_set(expected, allow_implicit_empty: true)

    case parse_cell_set(actual, allow_implicit_empty: false) do
      {:ok, act_set} -> MapSet.equal?(exp_set, act_set)
      :error -> false
    end
  end

  defp table_cell_matches?(:token, expected, actual) do
    if blank_cell?(actual) do
      false
    else
      exp_str = to_string(expected)
      accept_sq? = looks_like_paren_pair?(exp_str)
      opts = [undirected: false, square_to_paren_pair: accept_sq?]
      normalize_token(exp_str, opts) == normalize_token(actual, opts)
    end
  end

  defp matrix_cell_matches?(nil, actual) do
    case parse_number_or_special(actual) do
      {:ok, val} when val in [:empty, :dash] -> true
      _ -> false
    end
  end

  defp matrix_cell_matches?(expected, actual) do
    with {:ok, exp_val} when exp_val != :empty <- parse_number_or_special(expected),
         {:ok, act_val} when act_val != :empty <- parse_number_or_special(actual) do
      numbers_match?(exp_val, act_val, 0.0)
    else
      _ ->
        if not blank_cell?(actual) and is_binary(expected) do
          normalize_token(expected, []) == normalize_token(actual, [])
        else
          false
        end
    end
  end

  # ---------- Parsing & Normalisation Helpers ----------

  @doc """
  Normalises a single token according to NetLab checking conventions:
  trims whitespace, lowercases ASCII/Unicode letters, normalises `∞` to `inf`,
  collapses spaces inside `(...)`/`[...]`/`{...}`, canonicalises undirected pair
  tokens `(u,v)` = `(v,u)` when `undirected: true`, and canonicalises matching
  tokens of the form `{(a,b),(c,d)}`.
  """
  @spec normalize_token(term(), keyword()) :: String.t()
  def normalize_token(raw, opts \\ []) do
    undirected? = Keyword.get(opts, :undirected, false)
    sq_to_paren? = Keyword.get(opts, :square_to_paren_pair, false)

    s =
      raw
      |> to_string()
      |> String.trim()
      |> String.replace("−", "-")
      |> String.replace("–", "-")
      |> String.replace("—", "-")
      |> String.downcase()

    s =
      cond do
        s in ["∞", "+∞", "+inf", "infinity", "+infinity"] -> "inf"
        s in ["-∞", "-infinity"] -> "-inf"
        true -> collapse_inner_spaces(s)
      end

    cond do
      matching_set_token?(s) ->
        canonicalize_matching_token(s)

      braced_set_token?(s) ->
        canonicalize_braced_set_token(s)

      undirected? ->
        canonicalize_pair_token(s, true)

      sq_to_paren? ->
        canonicalize_pair_token(s, false)

      true ->
        s
    end
  end

  defp collapse_inner_spaces(s) do
    if String.contains?(s, ["(", ")", "[", "]", "{", "}"]) do
      String.replace(s, ~r/\s+/, "")
    else
      String.replace(s, ~r/\s+/, " ")
    end
  end

  defp looks_like_paren_pair?(val) do
    s = val |> to_string() |> String.trim()
    Regex.match?(~r/^\([^(),]+\s*,\s*[^(),]+\)$/, s)
  end

  defp canonicalize_pair_token(s, undirected?) do
    case Regex.run(~r/^[\(\[]([^()\[\],]+),([^()\[\],]+)[\)\]]$/, s) do
      [_, a, b] ->
        if undirected? do
          [x, y] = Enum.sort([a, b], &natural_lte?/2)
          "(#{x},#{y})"
        else
          "(#{a},#{b})"
        end

      _ ->
        s
    end
  end

  defp matching_set_token?(s) do
    Regex.match?(~r/^\{(\([^()\[\],]+,[^()\[\],]+\))(,\([^()\[\],]+,[^()\[\],]+\))*\}$/, s)
  end

  defp braced_set_token?(raw) do
    s = raw |> to_string() |> String.trim()
    Regex.match?(~r/^\{[^{}()\[\]]+\}$/, s)
  end

  defp canonicalize_braced_set_token(s) do
    inner = String.slice(s, 1, String.length(s) - 2)

    elems =
      inner
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq()
      |> Enum.sort(&natural_lte?/2)

    "{" <> Enum.join(elems, ",") <> "}"
  end

  defp canonicalize_matching_token(s) do
    inner = String.slice(s, 1, String.length(s) - 2)

    pairs =
      Regex.scan(~r/\(([^()\[\],]+),([^()\[\],]+)\)/, inner)
      |> Enum.map(fn [_, a, b] ->
        [x, y] = Enum.sort([a, b], &natural_lte?/2)
        "(#{x},#{y})"
      end)
      |> Enum.sort()

    "{" <> Enum.join(pairs, ",") <> "}"
  end

  defp natural_lte?(a, b) do
    case {Integer.parse(a), Integer.parse(b)} do
      {{ia, ""}, {ib, ""}} -> ia <= ib
      _ -> a <= b
    end
  end

  defp token_has_hyphen?(raw) do
    raw
    |> to_string()
    |> String.contains?(["-", "−", "–", "—"])
  end

  @doc """
  Splits a user input string (or list) into raw token strings, keeping nested
  parentheses/brackets/braces intact (so `"(1, 2) (3, 4)"` yields `["(1, 2)", "(3, 4)"]`).
  """
  @spec split_tokens(term(), keyword()) :: [String.t()]
  def split_tokens(input, opts \\ [])

  def split_tokens(nil, _opts), do: []

  def split_tokens(list, _opts) when is_list(list) do
    list
    |> Enum.map(&(&1 |> to_string() |> String.trim()))
    |> Enum.reject(&(&1 == ""))
  end

  def split_tokens(input, opts) when is_number(input) do
    split_tokens(to_string(input), opts)
  end

  def split_tokens(input, opts) when is_binary(input) do
    strip_braces? = Keyword.get(opts, :strip_outer_braces, false)
    split_hyphens? = Keyword.get(opts, :split_hyphens, false)

    s = String.trim(input)

    cond do
      s == "" ->
        []

      strip_braces? and s in ["{}", "∅"] ->
        []

      true ->
        unwrapped =
          if strip_braces? and wrapped_in_single_outer_braces?(s) do
            s |> String.slice(1, String.length(s) - 2) |> String.trim()
          else
            s
          end

        if unwrapped == "" do
          []
        else
          scan_top_level_tokens(unwrapped, split_hyphens?)
        end
    end
  end

  def split_tokens(_other, _opts), do: []

  defp wrapped_in_single_outer_braces?(s) do
    if String.starts_with?(s, "{") and String.ends_with?(s, "}") do
      graphemes = String.graphemes(s)
      total = length(graphemes)

      {final_depth, closed_at_before_end?} =
        graphemes
        |> Enum.with_index()
        |> Enum.reduce({0, false}, fn {ch, idx}, {depth, early?} ->
          new_depth =
            case ch do
              "{" -> depth + 1
              "}" -> depth - 1
              _ -> depth
            end

          early_close? = early? or (new_depth == 0 and idx < total - 1)
          {new_depth, early_close?}
        end)

      final_depth == 0 and not closed_at_before_end?
    else
      false
    end
  end

  defp scan_top_level_tokens(s, split_hyphens?) do
    s
    |> String.replace("->", " ")
    |> String.replace("→", " ")
    |> String.graphemes()
    |> do_scan_tokens(0, [], [], split_hyphens?)
  end

  defp do_scan_tokens([], _depth, current_rev, acc_rev, _split_hyphens?) do
    acc_rev = push_current_token(current_rev, acc_rev)
    Enum.reverse(acc_rev)
  end

  defp do_scan_tokens([ch | rest], depth, current_rev, acc_rev, split_hyphens?) do
    cond do
      ch in ["(", "[", "{"] ->
        do_scan_tokens(rest, depth + 1, [ch | current_rev], acc_rev, split_hyphens?)

      ch in [")", "]", "}"] ->
        do_scan_tokens(rest, max(depth - 1, 0), [ch | current_rev], acc_rev, split_hyphens?)

      depth == 0 and separator_char?(ch, split_hyphens?) ->
        do_scan_tokens(rest, 0, [], push_current_token(current_rev, acc_rev), split_hyphens?)

      true ->
        do_scan_tokens(rest, depth, [ch | current_rev], acc_rev, split_hyphens?)
    end
  end

  defp separator_char?(ch, split_hyphens?) do
    ch in [" ", "\t", "\n", "\r", ",", ";"] or
      (split_hyphens? and ch in ["-", "–", "—", "−"])
  end

  defp push_current_token([], acc), do: acc

  defp push_current_token(current_rev, acc) do
    tok = current_rev |> Enum.reverse() |> Enum.join() |> String.trim()
    if tok == "", do: acc, else: [tok | acc]
  end

  defp parse_set_tokens(nil, _norm_opts), do: {:empty_input, []}

  defp parse_set_tokens(list, norm_opts) when is_list(list) do
    if list == [] do
      {:explicit_empty, []}
    else
      tokens =
        list
        |> Enum.map(&(&1 |> to_string() |> String.trim()))
        |> Enum.reject(&(&1 == ""))
        |> Enum.map(&normalize_token(&1, norm_opts))

      {:tokens, tokens}
    end
  end

  defp parse_set_tokens(str, norm_opts) when is_binary(str) do
    trimmed = String.trim(str)

    cond do
      trimmed == "" ->
        {:empty_input, []}

      trimmed in ["{}", "∅"] or Regex.match?(~r/^\{\s*\}$/, trimmed) ->
        {:explicit_empty, []}

      true ->
        cluster_sets? = Keyword.get(norm_opts, :cluster_sets, false)

        strip_outer? =
          if cluster_sets? do
            # Only strip outer braces if they wrap nested `{...}` cluster tokens (e.g. `{{1,2},{3}}`),
            # not when the whole input is a single cluster like `{1,2,3}`.
            wrapped_in_single_outer_braces?(trimmed) and
              String.contains?(String.slice(trimmed, 1, String.length(trimmed) - 2), "{")
          else
            true
          end

        tokens =
          trimmed
          |> split_tokens(strip_outer_braces: strip_outer?, split_hyphens: false)
          |> Enum.map(&normalize_token(&1, norm_opts))

        {:tokens, tokens}
    end
  end

  defp parse_set_tokens(other, norm_opts), do: parse_set_tokens(to_string(other), norm_opts)

  defp parse_cell_set(nil, _opts), do: :error

  defp parse_cell_set(raw, opts) do
    allow_implicit_empty? = Keyword.get(opts, :allow_implicit_empty, false)
    s = raw |> to_string() |> String.trim()

    cond do
      s == "" ->
        if allow_implicit_empty?, do: {:ok, MapSet.new()}, else: :error

      s in ["{}", "∅"] or Regex.match?(~r/^\{\s*\}$/, s) ->
        {:ok, MapSet.new()}

      true ->
        tokens =
          s
          |> split_tokens(strip_outer_braces: true, split_hyphens: false)
          |> Enum.map(&normalize_token(&1, []))

        {:ok, MapSet.new(tokens)}
    end
  end

  defp parse_number_or_special(nil), do: {:ok, :empty}
  defp parse_number_or_special(n) when is_integer(n), do: {:ok, n * 1.0}
  defp parse_number_or_special(n) when is_float(n), do: {:ok, n}
  defp parse_number_or_special(:infinity), do: {:ok, :inf}
  defp parse_number_or_special(:inf), do: {:ok, :inf}

  defp parse_number_or_special(str) when is_binary(str) do
    s =
      str
      |> String.trim()
      |> String.replace("−", "-")
      |> String.downcase()

    cond do
      s == "" ->
        {:ok, :empty}

      s in ["-", "–", "—"] ->
        {:ok, :dash}

      s in ["inf", "+inf", "infinity", "+infinity", "∞", "+∞"] ->
        {:ok, :inf}

      s in ["-inf", "-infinity", "-∞"] ->
        {:ok, :neg_inf}

      true ->
        normalized =
          if Regex.match?(~r/^[+-]?\d+,\d+$/, s) do
            String.replace(s, ",", ".")
          else
            s
          end

        case Float.parse(normalized) do
          {num, ""} -> {:ok, num}
          _ -> :error
        end
    end
  end

  defp parse_number_or_special(_other), do: :error

  defp numbers_match?(a, b, tol) when is_number(a) and is_number(b) do
    abs(a - b) <= max(tol, @float_eps)
  end

  defp numbers_match?(same, same, _tol) when is_atom(same), do: true
  defp numbers_match?(_, _, _), do: false

  defp blank_cell?(nil), do: true
  defp blank_cell?(s) when is_binary(s), do: String.trim(s) == ""
  defp blank_cell?(_), do: false

  defp parse_index(idx) when is_integer(idx) and idx >= 0, do: {:ok, idx}

  defp parse_index(str) when is_binary(str) do
    case Integer.parse(String.trim(str)) do
      {idx, ""} when idx >= 0 -> {:ok, idx}
      _ -> :error
    end
  end

  defp parse_index(_), do: :error

  defp parse_index_set(nil), do: MapSet.new()

  defp parse_index_set(list) when is_list(list) do
    Enum.reduce(list, MapSet.new(), fn item, acc ->
      case parse_index(item) do
        {:ok, idx} -> MapSet.put(acc, idx)
        :error -> acc
      end
    end)
  end

  defp parse_index_set(%MapSet{} = set), do: parse_index_set(MapSet.to_list(set))

  defp parse_index_set(map) when is_map(map) do
    Enum.reduce(map, MapSet.new(), fn {k, v}, acc ->
      if v in [true, "true", "on", "1", 1] do
        case parse_index(k) do
          {:ok, idx} -> MapSet.put(acc, idx)
          :error -> acc
        end
      else
        acc
      end
    end)
  end

  defp parse_index_set(str) when is_binary(str) do
    str
    |> split_tokens()
    |> parse_index_set()
  end

  defp parse_index_set(_), do: MapSet.new()

  defp normalize_grid_input(nil, _col_count), do: []

  defp normalize_grid_input(rows, col_count) when is_list(rows) do
    Enum.map(rows, fn
      row when is_list(row) ->
        pad_or_trim_row(row, col_count)

      row when is_map(row) ->
        0..max(col_count - 1, 0)//1
        |> Enum.map(fn c -> Map.get(row, c, Map.get(row, Integer.to_string(c))) end)

      other ->
        pad_or_trim_row([other], col_count)
    end)
  end

  defp normalize_grid_input(map, col_count) when is_map(map) do
    map
    |> Enum.flat_map(fn {k, v} ->
      case parse_index(k) do
        {:ok, r_idx} -> [{r_idx, v}]
        :error -> []
      end
    end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(fn {_r_idx, row} ->
      case row do
        r when is_list(r) ->
          pad_or_trim_row(r, col_count)

        r when is_map(r) ->
          0..max(col_count - 1, 0)//1
          |> Enum.map(fn c -> Map.get(r, c, Map.get(r, Integer.to_string(c))) end)

        other ->
          pad_or_trim_row([other], col_count)
      end
    end)
  end

  defp normalize_grid_input(_other, _col_count), do: []

  defp pad_or_trim_row(row, 0), do: row

  defp pad_or_trim_row(row, col_count) do
    len = length(row)

    cond do
      len == col_count -> row
      len < col_count -> row ++ List.duplicate(nil, col_count - len)
      true -> Enum.take(row, col_count)
    end
  end

  defp first_mismatch_index(expected, actual) do
    max_len = max(length(expected), length(actual))

    if max_len == 0 do
      0
    else
      Enum.find(0..(max_len - 1)//1, 0, fn idx ->
        Enum.at(expected, idx) != Enum.at(actual, idx)
      end)
    end
  end

  defp extract_rubric_checked(nil, _total), do: :ungraded
  defp extract_rubric_checked("", _total), do: :ungraded

  defp extract_rubric_checked(input, total) when is_list(input) do
    indices =
      input
      |> parse_index_set()
      |> Enum.filter(&(&1 >= 0 and &1 < total))
      |> Enum.sort()

    {:graded, indices}
  end

  defp extract_rubric_checked(%{checked: checked}, total) when not is_nil(checked) do
    indices =
      checked
      |> parse_index_set()
      |> Enum.filter(&(&1 >= 0 and &1 < total))
      |> Enum.sort()

    {:graded, indices}
  end

  defp extract_rubric_checked(%{"checked" => checked}, total) when not is_nil(checked) do
    indices =
      checked
      |> parse_index_set()
      |> Enum.filter(&(&1 >= 0 and &1 < total))
      |> Enum.sort()

    {:graded, indices}
  end

  defp extract_rubric_checked(_other, _total), do: :ungraded
end
