defmodule NetLab.Checking.Normalizer do
  @moduledoc """
  Pure lexical parsing and canonicalisation helpers used by `NetLab.Checking`.

  Handles whitespace/case normalisation, infinity and dash symbols, decimal commas,
  undirected edge pairs `(u,v) = (v,u)`, matching tokens `{(a,b),(c,d)}`,
  VRP route cluster sets `{1,3,4}`, nested-delimiter token splitting, index sets,
  and table/matrix grid inputs.
  """

  @float_eps 1.0e-9

  @doc """
  Normalises a single token according to NetLab checking conventions:
  trims whitespace, lowercases ASCII/Unicode letters, normalises `∞` to `inf`,
  collapses spaces inside `(...)`/`[...]`/`{...}`, canonicalises undirected pair
  tokens `(u,v)` = `(v,u)` when `undirected: true`, canonicalises matching
  tokens `{(a,b),(c,d)}`, and canonicalises braced cluster sets `{1,3,4}`.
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

  @spec looks_like_paren_pair?(term()) :: boolean()
  def looks_like_paren_pair?(val) do
    s = val |> to_string() |> String.trim()
    Regex.match?(~r/^\([^(),]+\s*,\s*[^(),]+\)$/, s)
  end

  @spec braced_set_token?(term()) :: boolean()
  def braced_set_token?(raw) do
    s = raw |> to_string() |> String.trim()
    Regex.match?(~r/^\{[^{}()\[\]]+\}$/, s)
  end

  @spec token_has_hyphen?(term()) :: boolean()
  def token_has_hyphen?(raw) do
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

  @spec parse_set_tokens(term(), keyword()) ::
          {:empty_input, []} | {:explicit_empty, []} | {:tokens, [String.t()]}
  def parse_set_tokens(nil, _norm_opts), do: {:empty_input, []}

  def parse_set_tokens(list, norm_opts) when is_list(list) do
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

  def parse_set_tokens(str, norm_opts) when is_binary(str) do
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

  def parse_set_tokens(other, norm_opts), do: parse_set_tokens(to_string(other), norm_opts)

  @spec parse_cell_set(term(), keyword()) :: {:ok, MapSet.t(String.t())} | :error
  def parse_cell_set(nil, _opts), do: :error

  def parse_cell_set(raw, opts) do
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

  @spec parse_number_or_special(term()) ::
          {:ok, float() | :empty | :dash | :inf | :neg_inf} | :error
  def parse_number_or_special(nil), do: {:ok, :empty}
  def parse_number_or_special(n) when is_integer(n), do: {:ok, n * 1.0}
  def parse_number_or_special(n) when is_float(n), do: {:ok, n}
  def parse_number_or_special(:infinity), do: {:ok, :inf}
  def parse_number_or_special(:inf), do: {:ok, :inf}

  def parse_number_or_special(str) when is_binary(str) do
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

  def parse_number_or_special(_other), do: :error

  @spec numbers_match?(term(), term(), float()) :: boolean()
  def numbers_match?(a, b, tol) when is_number(a) and is_number(b) do
    abs(a - b) <= max(tol, @float_eps)
  end

  def numbers_match?(same, same, _tol) when is_atom(same), do: true
  def numbers_match?(_, _, _), do: false

  @spec blank_cell?(term()) :: boolean()
  def blank_cell?(nil), do: true
  def blank_cell?(s) when is_binary(s), do: String.trim(s) == ""
  def blank_cell?(_), do: false

  @spec parse_index(term()) :: {:ok, non_neg_integer()} | :error
  def parse_index(idx) when is_integer(idx) and idx >= 0, do: {:ok, idx}

  def parse_index(str) when is_binary(str) do
    case Integer.parse(String.trim(str)) do
      {idx, ""} when idx >= 0 -> {:ok, idx}
      _ -> :error
    end
  end

  def parse_index(_), do: :error

  @spec parse_index_set(term()) :: MapSet.t(non_neg_integer())
  def parse_index_set(nil), do: MapSet.new()

  def parse_index_set(list) when is_list(list) do
    Enum.reduce(list, MapSet.new(), fn item, acc ->
      case parse_index(item) do
        {:ok, idx} -> MapSet.put(acc, idx)
        :error -> acc
      end
    end)
  end

  def parse_index_set(%MapSet{} = set), do: parse_index_set(MapSet.to_list(set))

  def parse_index_set(map) when is_map(map) do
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

  def parse_index_set(str) when is_binary(str) do
    str
    |> split_tokens()
    |> parse_index_set()
  end

  def parse_index_set(_), do: MapSet.new()

  @spec normalize_grid_input(term(), non_neg_integer()) :: [[term()]]
  def normalize_grid_input(nil, _col_count), do: []

  def normalize_grid_input(rows, col_count) when is_list(rows) do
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

  def normalize_grid_input(map, col_count) when is_map(map) do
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

  def normalize_grid_input(_other, _col_count), do: []

  @spec extract_rubric_checked(term(), non_neg_integer()) ::
          :ungraded | {:graded, [non_neg_integer()]}
  def extract_rubric_checked(nil, _total), do: :ungraded
  def extract_rubric_checked("", _total), do: :ungraded

  def extract_rubric_checked(input, total) when is_list(input) do
    indices =
      input
      |> parse_index_set()
      |> Enum.filter(&(&1 >= 0 and &1 < total))
      |> Enum.sort()

    {:graded, indices}
  end

  def extract_rubric_checked(%{checked: checked}, total) when not is_nil(checked) do
    indices =
      checked
      |> parse_index_set()
      |> Enum.filter(&(&1 >= 0 and &1 < total))
      |> Enum.sort()

    {:graded, indices}
  end

  def extract_rubric_checked(%{"checked" => checked}, total) when not is_nil(checked) do
    indices =
      checked
      |> parse_index_set()
      |> Enum.filter(&(&1 >= 0 and &1 < total))
      |> Enum.sort()

    {:graded, indices}
  end

  def extract_rubric_checked(_other, _total), do: :ungraded

  # ---------- Private Helpers ----------

  defp collapse_inner_spaces(s) do
    if String.contains?(s, ["(", ")", "[", "]", "{", "}"]) do
      String.replace(s, ~r/\s+/, "")
    else
      String.replace(s, ~r/\s+/, " ")
    end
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

  defp pad_or_trim_row(row, 0), do: row

  defp pad_or_trim_row(row, col_count) do
    len = length(row)

    cond do
      len == col_count -> row
      len < col_count -> row ++ List.duplicate(nil, col_count - len)
      true -> Enum.take(row, col_count)
    end
  end
end
