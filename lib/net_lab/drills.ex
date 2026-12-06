defmodule NetLab.Drills do
  @moduledoc """
  Seeded generator for the three Notation Drill modes defined in `docs/SPEC.md` §4.3:

  1. `:symbol_to_meaning` — given a typeset symbol, pick its meaning.
  2. `:meaning_to_symbol` — given a meaning, pick the exact formula among `distractors`.
  3. `:complete_formulation` — given an optimization model with one blanked line
     (objective, constraint, or domain), pick the missing mathematical piece.

  All drills draw from the target topic and all earlier `ready` topics (`order <= topic.order`)
  and are 100% deterministic for `{topic_slug, mode, seed}`.
  """

  alias NetLab.Content
  alias NetLab.Content.{NotationItem, Topic}

  @concrete_kinds [:symbol_to_meaning, :meaning_to_symbol, :complete_formulation]

  @type mode :: :mixed | :symbol_to_meaning | :meaning_to_symbol | :complete_formulation
  @type concrete_kind :: :symbol_to_meaning | :meaning_to_symbol | :complete_formulation

  @type option :: %{
          index: non_neg_integer(),
          kind: :html | :latex,
          html: %{en: String.t(), es: String.t() | nil} | nil,
          latex: String.t() | nil
        }

  @type drill :: %{
          mode: mode(),
          kind: concrete_kind(),
          seed: pos_integer(),
          topic_slug: String.t(),
          source_topic_slug: String.t(),
          source_topic_title: %{en: String.t(), es: String.t() | nil},
          notation_key: String.t(),
          blank_role: :objective | :constraint | :domain | nil,
          context_title: %{en: String.t(), es: String.t() | nil} | nil,
          prompt_latex: String.t() | nil,
          prompt_html: %{en: String.t(), es: String.t() | nil} | nil,
          options: [option()],
          correct_index: non_neg_integer(),
          explanation_latex: String.t() | nil,
          explanation_html: %{en: String.t(), es: String.t() | nil} | nil
        }

  @doc """
  Validates a mode string from URL params, defaulting to `:mixed`.
  Never converts arbitrary user input to atoms.
  """
  @spec parse_mode(term()) :: mode()
  def parse_mode("symbol_to_meaning"), do: :symbol_to_meaning
  def parse_mode("meaning_to_symbol"), do: :meaning_to_symbol
  def parse_mode("complete_formulation"), do: :complete_formulation
  def parse_mode("mixed"), do: :mixed
  def parse_mode(atom) when atom in [:mixed | @concrete_kinds], do: atom
  def parse_mode(_), do: :mixed

  @spec mode_to_param(mode()) :: String.t()
  def mode_to_param(mode) when mode in [:mixed | @concrete_kinds], do: Atom.to_string(mode)

  @doc """
  Parses a positive integer seed from URL params or returns a default deterministic seed.
  """
  @spec parse_seed(term(), pos_integer()) :: pos_integer()
  def parse_seed(val, default \\ 104_729)
  def parse_seed(val, _default) when is_integer(val) and val > 0, do: rem(val, 1_000_000_000)

  def parse_seed(val, default) when is_binary(val) do
    case Integer.parse(String.trim(val)) do
      {n, ""} when n > 0 -> rem(n, 1_000_000_000)
      _ -> default
    end
  end

  def parse_seed(_, default), do: default

  @doc """
  Produces the next deterministic seed in `[1, 999_999_937]`.
  """
  @spec next_seed(pos_integer()) :: pos_integer()
  def next_seed(seed) when is_integer(seed) and seed > 0 do
    rem(seed * 48_271 + 12_345, 999_999_937) + 1
  end

  @doc """
  Generates a deterministic notation drill question for `topic_slug`, `mode`, and `seed`.
  """
  @spec generate(String.t(), mode() | String.t(), pos_integer()) :: drill()
  def generate(topic_slug, mode \\ :mixed, seed \\ 104_729) when is_binary(topic_slug) do
    parsed_mode = parse_mode(mode)
    clean_seed = parse_seed(seed)
    topic = Content.topic!(topic_slug)

    pool_topics =
      Content.topics()
      |> Enum.filter(&(&1.order <= topic.order))
      |> case do
        [] -> [topic]
        list -> list
      end

    rng = seed_rng(clean_seed)

    {chosen_kind, rng} =
      case parsed_mode do
        :mixed -> pick_one(@concrete_kinds, rng)
        concrete -> {concrete, rng}
      end

    base =
      case chosen_kind do
        :symbol_to_meaning -> build_symbol_to_meaning(topic, pool_topics, rng)
        :meaning_to_symbol -> build_meaning_to_symbol(topic, pool_topics, rng)
        :complete_formulation -> build_complete_formulation(topic, pool_topics, rng)
      end

    Map.merge(base, %{
      mode: parsed_mode,
      kind: chosen_kind,
      seed: clean_seed,
      topic_slug: topic.slug
    })
  end

  # ---------- 1. Symbol -> Meaning ----------

  defp build_symbol_to_meaning(%Topic{} = topic, pool_topics, rng) do
    all_pairs = notation_pairs(pool_topics)
    current_pairs = notation_pairs([topic])

    {{src_topic, %NotationItem{} = target}, rng} =
      pick_weighted_pair(current_pairs, all_pairs, rng)

    distractor_candidates =
      all_pairs
      |> Enum.reject(fn {_t, item} ->
        item.id == target.id or item.meaning.en == target.meaning.en
      end)
      |> Enum.uniq_by(fn {_t, item} -> item.meaning.en end)

    {chosen_distractors, rng} = take_random(distractor_candidates, 3, rng)

    raw_options =
      [
        {true, target.meaning_html}
        | Enum.map(chosen_distractors, fn {_t, i} -> {false, i.meaning_html} end)
      ]

    {options, correct_idx, _rng} = finalize_html_options(raw_options, rng)

    %{
      source_topic_slug: src_topic.slug,
      source_topic_title: src_topic.title,
      notation_key: "#{src_topic.slug}/#{target.id}",
      blank_role: nil,
      context_title: nil,
      prompt_latex: target.symbol,
      prompt_html: nil,
      options: options,
      correct_index: correct_idx,
      explanation_latex: target.symbol,
      explanation_html: target.example_html || target.meaning_html
    }
  end

  # ---------- 2. Meaning -> Symbol ----------

  defp build_meaning_to_symbol(%Topic{} = topic, pool_topics, rng) do
    all_pairs = notation_pairs(pool_topics)
    with_distractors = Enum.filter(all_pairs, fn {_t, i} -> i.distractors != [] end)

    current_with_distractors =
      topic
      |> List.wrap()
      |> notation_pairs()
      |> Enum.filter(fn {_t, i} -> i.distractors != [] end)

    effective_pool = if with_distractors != [], do: with_distractors, else: all_pairs

    effective_current =
      if current_with_distractors != [],
        do: current_with_distractors,
        else: notation_pairs([topic])

    {{src_topic, %NotationItem{} = target}, rng} =
      pick_weighted_pair(effective_current, effective_pool, rng)

    norm_target = normalize_latex(target.symbol)

    near_misses =
      target.distractors
      |> Enum.reject(&(normalize_latex(&1) == norm_target))
      |> Enum.uniq_by(&normalize_latex/1)

    {picked_misses, rng} =
      if length(near_misses) >= 3 do
        take_random(near_misses, 3, rng)
      else
        needed = 3 - length(near_misses)
        seen_norms = MapSet.new([norm_target | Enum.map(near_misses, &normalize_latex/1)])

        extra_pool =
          all_pairs
          |> Enum.map(fn {_t, i} -> i.symbol end)
          |> Enum.reject(&MapSet.member?(seen_norms, normalize_latex(&1)))
          |> Enum.uniq_by(&normalize_latex/1)

        {extras, rng2} = take_random(extra_pool, needed, rng)
        {near_misses ++ extras, rng2}
      end

    raw_options = [{true, target.symbol} | Enum.map(picked_misses, &{false, &1})]
    {options, correct_idx, _rng} = finalize_latex_options(raw_options, rng)

    %{
      source_topic_slug: src_topic.slug,
      source_topic_title: src_topic.title,
      notation_key: "#{src_topic.slug}/#{target.id}",
      blank_role: nil,
      context_title: nil,
      prompt_latex: nil,
      prompt_html: target.meaning_html,
      options: options,
      correct_index: correct_idx,
      explanation_latex: target.symbol,
      explanation_html: target.read
    }
  end

  # ---------- 3. Complete the Formulation ----------

  defp build_complete_formulation(%Topic{} = topic, pool_topics, rng) do
    all_models = extract_models(pool_topics)
    current_models = Enum.filter(all_models, &(&1.topic.slug == topic.slug))

    case all_models do
      [] ->
        build_fallback_formula_completion(topic, pool_topics, rng)

      models ->
        {chosen_model, rng} =
          if current_models != [] do
            {u, rng2} = :rand.uniform_s(10, rng)
            if u <= 7, do: pick_one(current_models, rng2), else: pick_one(models, rng2)
          else
            pick_one(models, rng)
          end

        {target_row, rng} = pick_one(chosen_model.rows, rng)

        blanked_aligned = render_blanked_aligned(chosen_model.rows, target_row.idx)
        full_aligned = render_full_aligned(chosen_model.rows)

        all_pairs = notation_pairs(pool_topics)
        matched_item = find_matching_notation_item(target_row.expr, chosen_model.topic, all_pairs)

        notation_key =
          case matched_item do
            {nt, ni} -> "#{nt.slug}/#{ni.id}"
            nil -> default_notation_key(chosen_model.topic, all_pairs)
          end

        distractors =
          build_formulation_distractors(
            target_row,
            matched_item,
            models,
            all_pairs,
            rng
          )

        {picked_distractors, rng} = take_random(distractors, 3, rng)
        raw_options = [{true, target_row.expr} | Enum.map(picked_distractors, &{false, &1})]
        {options, correct_idx, _rng} = finalize_latex_options(raw_options, rng)

        %{
          source_topic_slug: chosen_model.topic.slug,
          source_topic_title: chosen_model.topic.title,
          notation_key: notation_key,
          blank_role: target_row.role,
          context_title: chosen_model.context_title,
          prompt_latex: blanked_aligned,
          prompt_html: nil,
          options: options,
          correct_index: correct_idx,
          explanation_latex: full_aligned,
          explanation_html: nil
        }
    end
  end

  defp build_fallback_formula_completion(topic, pool_topics, rng) do
    # Fallback when no \begin{aligned} model exists in a synthetic single-topic test fixture:
    # blank the right-hand side of an equation/relation in notation.
    all_pairs = notation_pairs(pool_topics)

    splittable =
      Enum.filter(all_pairs, fn {_t, i} ->
        i.distractors != [] and Regex.match?(~r/(=|\\le|\\ge|\\in)/, i.symbol)
      end)

    case splittable do
      [] ->
        build_meaning_to_symbol(topic, pool_topics, rng)

      candidates ->
        {{src_topic, item}, rng} = pick_one(candidates, rng)

        [lhs, rhs] =
          case String.split(item.symbol, "=", parts: 2) do
            [l, r] -> [String.trim(l) <> " =", String.trim(r)]
            _ -> [item.symbol, item.symbol]
          end

        blanked =
          if lhs != item.symbol do
            "#{lhs} \\boxed{\\;\\text{?}\\;}"
          else
            "\\boxed{\\;\\text{?}\\;}"
          end

        correct_piece = if lhs != item.symbol, do: rhs, else: item.symbol

        distractor_pieces =
          item.distractors
          |> Enum.map(fn d ->
            case String.split(d, "=", parts: 2) do
              [_dl, dr] when lhs != item.symbol -> String.trim(dr)
              _ -> d
            end
          end)
          |> Enum.reject(&(normalize_latex(&1) == normalize_latex(correct_piece)))
          |> Enum.uniq_by(&normalize_latex/1)

        {picked, rng} = take_random(distractor_pieces, min(3, length(distractor_pieces)), rng)
        raw_options = [{true, correct_piece} | Enum.map(picked, &{false, &1})]
        {options, correct_idx, _rng} = finalize_latex_options(raw_options, rng)

        %{
          source_topic_slug: src_topic.slug,
          source_topic_title: src_topic.title,
          notation_key: "#{src_topic.slug}/#{item.id}",
          blank_role: :constraint,
          context_title: src_topic.title,
          prompt_latex: blanked,
          prompt_html: item.meaning_html,
          options: options,
          correct_index: correct_idx,
          explanation_latex: item.symbol,
          explanation_html: item.meaning_html
        }
    end
  end

  # ---------- Aligned Model Extraction ----------

  defp extract_models(topics) do
    Enum.flat_map(topics, fn %Topic{} = t ->
      theory_blocks =
        scan_aligned_blocks(t.theory.en)
        |> Enum.map(&{t, t.title, &1})

      we_blocks =
        Enum.flat_map(t.worked_examples, fn we ->
          Enum.flat_map(we.steps, fn step ->
            scan_aligned_blocks(step.text.en)
            |> Enum.map(&{t, we.title, &1})
          end)
        end)

      ex_blocks =
        t.exercises
        |> Enum.filter(&(&1.type == :formulation))
        |> Enum.flat_map(fn ex ->
          Enum.flat_map(ex.parts, fn part ->
            scan_aligned_blocks(part.solution.key.en)
            |> Enum.map(&{t, ex.title, &1})
          end)
        end)

      (theory_blocks ++ we_blocks ++ ex_blocks)
      |> Enum.flat_map(fn {src_topic, ctx_title, raw_body} ->
        rows = parse_aligned_rows(raw_body)

        if length(rows) >= 2 do
          [%{topic: src_topic, context_title: ctx_title, rows: rows}]
        else
          []
        end
      end)
      |> Enum.uniq_by(fn model ->
        Enum.map_join(model.rows, "||", &normalize_latex(&1.expr))
      end)
    end)
  end

  defp scan_aligned_blocks(text) when is_binary(text) do
    Regex.scan(~r/\\begin\{aligned\}([\s\S]*?)\\end\{aligned\}/, text, capture: :all_but_first)
    |> List.flatten()
  end

  defp parse_aligned_rows(body) do
    body
    |> String.split(~r/\\\\(?:\s*\r?\n|\s+)/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.with_index()
    |> Enum.flat_map(fn {raw_line, idx} ->
      cleaned_line = strip_trailing_text_note(raw_line)

      case parse_single_aligned_row(cleaned_line, idx) do
        {:ok, row} -> [row]
        :skip -> []
      end
    end)
    |> Enum.with_index()
    |> Enum.map(fn {row, new_idx} -> Map.put(row, :idx, new_idx) end)
  end

  defp strip_trailing_text_note(line) do
    line
    |> String.replace(~r/\s*(?:&&|\\qquad|\\quad)\s*\\text\{\([^}]*\)\}\s*\z/, "")
    |> String.replace(~r/\s*&&\s*\([a-zA-Z0-9_]+\)\s*\z/, "")
    |> String.trim()
  end

  defp parse_single_aligned_row(line, idx) do
    cond do
      Regex.match?(~r/\A\\(?:max|min)\b/, line) ->
        expr =
          line
          |> String.replace(~r/\A(\\(?:max|min))\\?\s*&\s*/, "\\1 ")
          |> String.replace("&&", " \\quad ")
          |> String.trim()

        {:ok,
         %{
           idx: idx,
           role: :objective,
           blank_prefix: "& ",
           full_row: line,
           expr: expr
         }}

      true ->
        case String.split(line, "&", parts: 2) do
          [lead, rest] ->
            trimmed_lead = String.trim(lead)
            clean_rest = rest |> String.replace("&&", " \\quad ") |> String.trim()

            if clean_rest == "" do
              :skip
            else
              role = classify_row_role(clean_rest)
              prefix = if trimmed_lead == "", do: "& ", else: "#{trimmed_lead} & "

              {:ok,
               %{
                 idx: idx,
                 role: role,
                 blank_prefix: prefix,
                 full_row: line,
                 expr: clean_rest
               }}
            end

          _ ->
            :skip
        end
    end
  end

  defp classify_row_role(expr) do
    cond do
      String.contains?(expr, "\\in \\mathbb{") or
        String.contains?(expr, "\\in \\{0") or
          Regex.match?(~r/\A[a-zA-Z_0-9,\s\\]+\s*(?:\\ge|\\le)\s*0(\s|\\|\z)/, expr) ->
        :domain

      true ->
        :constraint
    end
  end

  defp render_blanked_aligned(rows, blank_idx) do
    body =
      rows
      |> Enum.map_join(" \\\\\n", fn row ->
        if row.idx == blank_idx do
          "#{row.blank_prefix}\\boxed{\\;\\text{?}\\;}"
        else
          row.full_row
        end
      end)

    "\\begin{aligned}\n#{body}\n\\end{aligned}"
  end

  defp render_full_aligned(rows) do
    body = Enum.map_join(rows, " \\\\\n", & &1.full_row)
    "\\begin{aligned}\n#{body}\n\\end{aligned}"
  end

  defp find_matching_notation_item(expr, preferred_topic, all_pairs) do
    norm = normalize_latex(expr)

    Enum.find(all_pairs, fn {t, i} ->
      t.slug == preferred_topic.slug and normalize_latex(i.symbol) == norm
    end) ||
      Enum.find(all_pairs, fn {_t, i} -> normalize_latex(i.symbol) == norm end)
  end

  defp default_notation_key(%Topic{notation: [first | _], slug: slug}, _all_pairs),
    do: "#{slug}/#{first.id}"

  defp default_notation_key(_topic, [{t, first} | _]), do: "#{t.slug}/#{first.id}"
  defp default_notation_key(%Topic{slug: slug}, []), do: "#{slug}/model"

  defp build_formulation_distractors(target_row, matched_item, models, _all_pairs, _rng) do
    expr = target_row.expr
    norm_expr = normalize_latex(expr)

    from_notation =
      case matched_item do
        {_t, %NotationItem{distractors: ds}} -> ds
        nil -> []
      end

    perturbations = perturb_latex(expr, target_row.role)

    same_role_other =
      models
      |> Enum.flat_map(& &1.rows)
      |> Enum.filter(&(&1.role == target_row.role))
      |> Enum.map(& &1.expr)

    (from_notation ++ perturbations ++ same_role_other)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or normalize_latex(&1) == norm_expr))
    |> Enum.uniq_by(&normalize_latex/1)
  end

  defp perturb_latex(expr, :objective) do
    flipped_sense =
      cond do
        String.starts_with?(expr, "\\max") -> String.replace_prefix(expr, "\\max", "\\min")
        String.starts_with?(expr, "\\min") -> String.replace_prefix(expr, "\\min", "\\max")
        true -> "\\min " <> expr
      end

    sum_to_plus =
      if Regex.match?(~r/\\sum_\{[^}]+\}\s*([a-zA-Z_0-9{}]+)\\?,?\s*([x-zA-Z_0-9{}]+)/, expr) do
        Regex.replace(
          ~r/(\\sum_\{[^}]+\})\s*([a-zA-Z_0-9{}]+)\\?,?\s*([x-zA-Z_0-9{}]+)/,
          expr,
          "\\1 (\\2 + \\3)",
          global: false
        )
      else
        ""
      end

    swapped_indices = swap_double_subscripts(expr)
    sense_and_indices = swap_double_subscripts(flipped_sense)

    [flipped_sense, sum_to_plus, swapped_indices, sense_and_indices]
  end

  defp perturb_latex(expr, :domain) do
    [
      String.replace(expr, "\\in \\mathbb{N}", "\\in \\{0, 1\\}"),
      String.replace(expr, "\\in \\mathbb{N}", "\\in \\mathbb{R}"),
      String.replace(expr, "\\in \\{0,1\\}", "\\in [0, 1]"),
      String.replace(expr, "\\in \\{0, 1\\}", "\\in [0, 1]"),
      String.replace(expr, "\\in \\{0,1\\}", "\\in \\mathbb{N}"),
      String.replace(expr, "\\in \\{0, 1\\}", "\\in \\mathbb{N}"),
      String.replace(expr, "\\ge 0", "\\in \\{0, 1\\}"),
      String.replace(expr, "\\ge 0", "\\le 0"),
      String.replace(expr, "\\forall", "\\exists")
    ]
  end

  defp perturb_latex(expr, :constraint) do
    ineq_variants =
      cond do
        String.contains?(expr, "\\le") ->
          [
            String.replace(expr, "\\le", "\\ge", global: false),
            String.replace(expr, "\\le", "=", global: false)
          ]

        String.contains?(expr, "\\ge") ->
          [
            String.replace(expr, "\\ge", "\\le", global: false),
            String.replace(expr, "\\ge", "=", global: false)
          ]

        String.contains?(expr, "=") ->
          [
            String.replace(expr, "=", "\\le", global: false),
            String.replace(expr, "=", "\\ge", global: false)
          ]

        true ->
          []
      end

    quantifier_variant =
      if String.contains?(expr, "\\forall") do
        [String.replace(expr, "\\forall", "\\exists")]
      else
        []
      end

    sign_variant =
      cond do
        String.contains?(expr, " - ") -> [String.replace(expr, " - ", " + ", global: false)]
        String.contains?(expr, " + ") -> [String.replace(expr, " + ", " - ", global: false)]
        true -> []
      end

    index_variant = [swap_double_subscripts(expr)]

    ineq_variants ++ quantifier_variant ++ sign_variant ++ index_variant
  end

  defp swap_double_subscripts(expr) do
    Regex.replace(~r/_\{([a-zA-Z])([a-zA-Z])\}/, expr, fn _, a, b ->
      if a == b, do: "_{#{a}#{b}}", else: "_{#{b}#{a}}"
    end)
  end

  # ---------- Option Formatting & Pure Seeded RNG Helpers ----------

  defp notation_pairs(topics) do
    for %Topic{} = t <- topics, %NotationItem{} = item <- t.notation do
      {t, item}
    end
  end

  defp pick_weighted_pair([], fallback_pairs, rng), do: pick_one(fallback_pairs, rng)

  defp pick_weighted_pair(current_pairs, all_pairs, rng) do
    if length(all_pairs) > length(current_pairs) do
      {u, rng2} = :rand.uniform_s(10, rng)
      if u <= 7, do: pick_one(current_pairs, rng2), else: pick_one(all_pairs, rng2)
    else
      pick_one(current_pairs, rng)
    end
  end

  defp finalize_html_options(tagged_items, rng) do
    {shuffled, rng} = shuffle_s(tagged_items, rng)

    options =
      shuffled
      |> Enum.with_index()
      |> Enum.map(fn {{_correct?, html_map}, idx} ->
        %{index: idx, kind: :html, html: html_map, latex: nil}
      end)

    correct_idx = Enum.find_index(shuffled, fn {correct?, _} -> correct? end) || 0
    {options, correct_idx, rng}
  end

  defp finalize_latex_options(tagged_items, rng) do
    {shuffled, rng} = shuffle_s(tagged_items, rng)

    options =
      shuffled
      |> Enum.with_index()
      |> Enum.map(fn {{_correct?, latex}, idx} ->
        %{index: idx, kind: :latex, html: nil, latex: latex}
      end)

    correct_idx = Enum.find_index(shuffled, fn {correct?, _} -> correct? end) || 0
    {options, correct_idx, rng}
  end

  defp normalize_latex(str) do
    str
    |> String.replace(~r/\\(?:,|;|quad|qquad)\b/, " ")
    |> String.replace("\\ ", " ")
    |> String.replace(~r/\s+/, "")
  end

  defp seed_rng(seed) do
    :rand.seed_s(:exsss, {seed, seed * 31 + 7, seed * 97 + 13})
  end

  defp pick_one([single], rng), do: {single, rng}

  defp pick_one(list, rng) when is_list(list) and list != [] do
    {idx, rng2} = :rand.uniform_s(length(list), rng)
    {Enum.at(list, idx - 1), rng2}
  end

  defp take_random(list, count, rng) when count <= 0 or list == [], do: {[], rng}

  defp take_random(list, count, rng) do
    {shuffled, rng2} = shuffle_s(list, rng)
    {Enum.take(shuffled, count), rng2}
  end

  defp shuffle_s(list, rng) do
    {keyed, rng_out} =
      Enum.map_reduce(list, rng, fn elem, r ->
        {weight, r2} = :rand.uniform_s(1_000_000_000, r)
        {{weight, elem}, r2}
      end)

    shuffled =
      keyed
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(&elem(&1, 1))

    {shuffled, rng_out}
  end
end
