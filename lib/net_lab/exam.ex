defmodule NetLab.Exam do
  @moduledoc """
  Pure functional domain engine for timed Exam Simulations (`docs/SPEC.md` §4.7,
  `docs/ROADMAP.md` F4).

  Responsibilities:
    * Validates exam configuration (`count`, `topics`, `time_mode`, `minutes`, `seed`)
      and round-trips it cleanly through URL query parameters so any exam can be
      shared or reopened deterministically.
    * Builds a deterministic, mixed, repeat-free exam from level-2 static exercises
      and generated problems across selected ready topics.
    * Maintains JSON-serialisable answer state across all 8 answer kinds so an
      in-progress exam survives browser reloads via `localStorage`.
    * Silently grades all problems using `NetLab.Checking.check/2` when the user
      finishes or time expires, producing the review breakdown and `NetLab.Progress`
      exam summary.
  """

  alias NetLab.{Checking, Content, Generators}
  alias NetLab.Content.{Exercise, GeneratorSpec, Part, Topic}

  @default_count 10
  @min_count 1
  @max_count 15
  @default_minutes 60
  @min_minutes 5
  @max_minutes 180
  @max_table_rows 30

  @type config :: %{
          count: pos_integer(),
          topics: [String.t()],
          all_topics?: boolean(),
          time_mode: :fixed | :auto,
          minutes: pos_integer(),
          seed: pos_integer()
        }

  @type exam_problem :: %{
          index: non_neg_integer(),
          key: String.t(),
          kind: :static | :generated,
          topic_slug: String.t(),
          topic_title: map(),
          generator_id: String.t() | nil,
          seed: pos_integer() | nil,
          exercise: Exercise.t()
        }

  @type t :: %{
          id: String.t(),
          config: config(),
          problems: [exam_problem()],
          total_minutes: pos_integer(),
          total_seconds: pos_integer(),
          expected_minutes_sum: pos_integer()
        }

  # ==========================================================================
  # 1. Configuration Parsing & URL Encoding
  # ==========================================================================

  @doc """
  Returns the default exam configuration across all ready topics.
  """
  @spec default_config([Topic.t()]) :: config()
  def default_config(ready_topics \\ Content.topics()) do
    slugs = Enum.map(ready_topics, & &1.slug)

    %{
      count: @default_count,
      topics: slugs,
      all_topics?: true,
      time_mode: :fixed,
      minutes: @default_minutes,
      seed: 1
    }
  end

  @doc """
  Parses and validates untrusted URL or form parameters into a clean `config()`.
  """
  @spec parse_config(map(), [Topic.t()]) :: config()
  def parse_config(params, ready_topics \\ Content.topics()) when is_map(params) do
    ready_slugs = Enum.map(ready_topics, & &1.slug)
    ready_set = MapSet.new(ready_slugs)

    count =
      parse_bounded_int(params["n"] || params["count"], @min_count, @max_count, @default_count)

    {topics, all_topics?} = parse_topics_param(params["topics"], ready_slugs, ready_set)

    {time_mode, minutes} =
      parse_time_params(params["time_mode"], params["time"] || params["minutes"])

    seed = Generators.parse_seed(params["seed"], 1)

    %{
      count: count,
      topics: topics,
      all_topics?: all_topics?,
      time_mode: time_mode,
      minutes: minutes,
      seed: seed
    }
  end

  @doc """
  Converts an exam configuration into canonical URL query parameters for `/exam`.
  """
  @spec config_to_query(config(), String.t(), boolean()) :: [{String.t(), String.t()}]
  def config_to_query(config, locale, running? \\ true) do
    topics_val = if config.all_topics?, do: "all", else: Enum.join(config.topics, ",")
    time_val = if config.time_mode == :auto, do: "auto", else: Integer.to_string(config.minutes)

    base = [
      {"n", Integer.to_string(config.count)},
      {"topics", topics_val},
      {"time", time_val},
      {"seed", Integer.to_string(config.seed)},
      {"lang", locale}
    ]

    if running?, do: [{"run", "1"} | base], else: base
  end

  @doc """
  Computes a deterministic identifier for an exam configuration so `localStorage`
  can restore an in-progress exam after reload without colliding with other exams.
  """
  @spec exam_id(config()) :: String.t()
  def exam_id(config) do
    topics_key = if config.all_topics?, do: "all", else: Enum.join(Enum.sort(config.topics), ",")

    topics_hash =
      :erlang.phash2(topics_key, 16_777_215) |> Integer.to_string(16) |> String.downcase()

    time_key = if config.time_mode == :auto, do: "auto", else: Integer.to_string(config.minutes)
    "exam-v1-n#{config.count}-t#{topics_hash}-m#{time_key}-s#{config.seed}"
  end

  defp parse_topics_param(nil, ready_slugs, _ready_set), do: {ready_slugs, true}
  defp parse_topics_param("all", ready_slugs, _ready_set), do: {ready_slugs, true}
  defp parse_topics_param("", ready_slugs, _ready_set), do: {ready_slugs, true}

  defp parse_topics_param(list, ready_slugs, ready_set) when is_list(list) do
    picked =
      list
      |> Enum.filter(&is_binary/1)
      |> Enum.map(&String.trim/1)
      |> Enum.filter(&MapSet.member?(ready_set, &1))
      |> Enum.uniq()

    finalize_topics(picked, ready_slugs)
  end

  defp parse_topics_param(map, ready_slugs, ready_set) when is_map(map) do
    picked =
      map
      |> Enum.filter(fn {_k, v} -> v in ["true", true, "on", "1"] end)
      |> Enum.map(fn {k, _v} -> to_string(k) end)
      |> Enum.filter(&MapSet.member?(ready_set, &1))

    finalize_topics(picked, ready_slugs)
  end

  defp parse_topics_param(str, ready_slugs, ready_set) when is_binary(str) do
    picked =
      str
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.filter(&MapSet.member?(ready_set, &1))
      |> Enum.uniq()

    finalize_topics(picked, ready_slugs)
  end

  defp parse_topics_param(_, ready_slugs, _ready_set), do: {ready_slugs, true}

  defp finalize_topics([], ready_slugs), do: {ready_slugs, true}

  defp finalize_topics(picked, ready_slugs) do
    picked_set = MapSet.new(picked)
    ordered = Enum.filter(ready_slugs, &MapSet.member?(picked_set, &1))
    all? = length(ordered) == length(ready_slugs)
    {ordered, all?}
  end

  defp parse_time_params("auto", time_val) do
    minutes = parse_bounded_int(time_val, @min_minutes, @max_minutes, @default_minutes)
    {:auto, minutes}
  end

  defp parse_time_params(_mode, "auto"), do: {:auto, @default_minutes}

  defp parse_time_params(_mode, time_val) do
    minutes = parse_bounded_int(time_val, @min_minutes, @max_minutes, @default_minutes)
    {:fixed, minutes}
  end

  # ==========================================================================
  # 2. Deterministic Mixed Problem Selection (No Repeats)
  # ==========================================================================

  @doc """
  Builds a complete, deterministic exam from `config`.

  Selection strategy (`docs/SPEC.md` §4.7):
    1. Primary pool per selected topic: level-2 static exercises + generated problems.
    2. Shuffles topic order and per-topic candidates deterministically from `config.seed`,
       then draws round-robin across topics so all chosen topics are represented evenly
       with zero repeated exercises or generator specs.
    3. If `config.count` exceeds the primary pool (e.g. a narrow single-topic exam),
       supplements first with remaining static exercises (levels 1/3, no repeats) and
       then fresh distinct-seed instances from selected generators.
  """
  @spec build_exam(config(), [Topic.t()]) :: t()
  def build_exam(config, ready_topics \\ Content.topics()) do
    selected_set = MapSet.new(config.topics)

    selected_topics =
      ready_topics
      |> Enum.filter(&MapSet.member?(selected_set, &1.slug))
      |> case do
        [] -> ready_topics
        list -> list
      end

    rng = seed_rng(config)
    {shuffled_topics, rng} = shuffle_deterministic(selected_topics, rng)

    # Build shuffled primary queues per topic (level-2 static + generators)
    {primary_queues, rng} =
      shuffled_topics
      |> Enum.with_index()
      |> Enum.map_reduce(rng, fn {%Topic{} = topic, t_idx}, r ->
        static_l2 =
          topic.exercises
          |> Enum.filter(&(&1.level == 2))
          |> Enum.map(&{:static, topic, &1})

        gen_items =
          topic.generators
          |> Enum.map(&{:generated, topic, &1})

        {s_shuf, r1} = shuffle_deterministic(static_l2, r)
        {g_shuf, r2} = shuffle_deterministic(gen_items, r1)
        # Alternate whether static level-2 or generated leads each topic queue so
        # smaller multi-topic exams (e.g. 4–8 problems) still mix both kinds evenly
        queue =
          if rem(t_idx, 2) == 0,
            do: interleave_lists(s_shuf, g_shuf),
            else: interleave_lists(g_shuf, s_shuf)

        {{topic.slug, queue}, r2}
      end)

    # Round-robin draw across topics up to config.count
    primary_picked = draw_round_robin(primary_queues, config.count, [])

    # Fallback 1: non-level-2 static exercises from selected topics if still short
    {after_fallback1, rng} =
      if length(primary_picked) < config.count do
        needed = config.count - length(primary_picked)

        {other_queues, r_next} =
          Enum.map_reduce(shuffled_topics, rng, fn %Topic{} = topic, r ->
            others =
              topic.exercises
              |> Enum.reject(&(&1.level == 2))
              |> Enum.map(&{:static, topic, &1})

            {shuf, r1} = shuffle_deterministic(others, r)
            {{topic.slug, shuf}, r1}
          end)

        extra = draw_round_robin(other_queues, needed, [])
        {primary_picked ++ extra, r_next}
      else
        {primary_picked, rng}
      end

    # Fallback 2: extra distinct-seed generated instances if still short and generators exist
    final_raw =
      if length(after_fallback1) < config.count do
        needed = config.count - length(after_fallback1)

        all_gens =
          Enum.flat_map(shuffled_topics, fn %Topic{} = topic ->
            Enum.map(topic.generators, &{:generated, topic, &1})
          end)

        if all_gens == [] do
          after_fallback1
        else
          {shuf_gens, _} = shuffle_deterministic(all_gens, rng)

          extra_gens =
            0..(needed - 1)
            |> Enum.map(fn i -> Enum.at(shuf_gens, rem(i, length(shuf_gens))) end)

          after_fallback1 ++ extra_gens
        end
      else
        after_fallback1
      end

    problems =
      final_raw
      |> Enum.with_index()
      |> Enum.map(fn {entry, idx} -> materialize_problem(entry, idx, config.seed) end)

    expected_sum =
      problems
      |> Enum.reduce(0, fn p, acc -> acc + max(p.exercise.minutes || 5, 1) end)
      |> max(1)

    total_minutes =
      case config.time_mode do
        :auto -> expected_sum
        :fixed -> config.minutes
      end

    %{
      id: exam_id(config),
      config: config,
      problems: problems,
      total_minutes: total_minutes,
      total_seconds: total_minutes * 60,
      expected_minutes_sum: expected_sum
    }
  end

  defp materialize_problem({:static, %Topic{} = topic, %Exercise{} = ex}, idx, _exam_seed) do
    %{
      index: idx,
      key: "p#{idx}:static:#{topic.slug}/#{ex.id}",
      kind: :static,
      topic_slug: topic.slug,
      topic_title: topic.title,
      generator_id: nil,
      seed: nil,
      exercise: ex
    }
  end

  defp materialize_problem(
         {:generated, %Topic{} = topic, %GeneratorSpec{} = spec},
         idx,
         exam_seed
       ) do
    prob_seed =
      :erlang.phash2({exam_seed, topic.slug, spec.id, idx + 1}, 999_999_998) + 1

    exercise = Generators.generate(spec, prob_seed)

    %{
      index: idx,
      key: "p#{idx}:gen:#{topic.slug}/#{spec.id}@#{prob_seed}",
      kind: :generated,
      topic_slug: topic.slug,
      topic_title: topic.title,
      generator_id: spec.id,
      seed: prob_seed,
      exercise: exercise
    }
  end

  defp draw_round_robin(_queues, 0, acc), do: Enum.reverse(acc)

  defp draw_round_robin(queues, remaining, acc) do
    {picked_round, next_queues, rem_after} =
      Enum.reduce(queues, {[], [], remaining}, fn
        {slug, []}, {p_acc, q_acc, r} ->
          {p_acc, q_acc ++ [{slug, []}], r}

        {slug, [head | tail]}, {p_acc, q_acc, r} when r > 0 ->
          {[head | p_acc], q_acc ++ [{slug, tail}], r - 1}

        {slug, items}, {p_acc, q_acc, 0} ->
          {p_acc, q_acc ++ [{slug, items}], 0}
      end)

    if picked_round == [] do
      Enum.reverse(acc)
    else
      draw_round_robin(next_queues, rem_after, picked_round ++ acc)
    end
  end

  defp interleave_lists([], bs), do: bs
  defp interleave_lists(as, []), do: as
  defp interleave_lists([a | as], [b | bs]), do: [a, b | interleave_lists(as, bs)]

  defp seed_rng(config) do
    topics_sig = Enum.join(config.topics, ",")
    s1 = :erlang.phash2({config.seed, config.count, topics_sig}, 1_000_000_007) + 1
    s2 = :erlang.phash2({topics_sig, config.seed * 17 + 3}, 1_000_000_007) + 1
    s3 = :erlang.phash2({config.seed, :exam_v1, 73_939}, 1_000_000_007) + 1
    :rand.seed_s(:exsss, {s1, s2, s3})
  end

  defp shuffle_deterministic(list, rng) do
    {keyed, next_rng} =
      Enum.map_reduce(list, rng, fn item, r ->
        {w, r2} = :rand.uniform_s(1_000_000_000, r)
        {{w, item}, r2}
      end)

    sorted = keyed |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))
    {sorted, next_rng}
  end

  # ==========================================================================
  # 3. Answer State Management & JSON Serialization (Reload Recovery)
  # ==========================================================================

  @doc """
  Initializes blank per-problem, per-part answer states for an exam.
  Shape: `%{problem_index => %{part_id => part_state}}`.
  """
  @spec initial_answers(t()) :: %{non_neg_integer() => %{String.t() => map()}}
  def initial_answers(%{problems: problems}) do
    Map.new(problems, fn prob ->
      part_map =
        Map.new(prob.exercise.parts, fn %Part{} = part ->
          {part.id, initial_part_state(part)}
        end)

      {prob.index, part_map}
    end)
  end

  @doc """
  Initializes a single part's input state matching `PracticeComponents.part_answer_form/1`.
  """
  @spec initial_part_state(Part.t()) :: map()
  def initial_part_state(%Part{answer: answer}) do
    base = %{
      result: nil,
      solution_unlocked?: false,
      hints_revealed: 0,
      attempts: 0
    }

    case answer.kind do
      kind when kind in [:number, :sequence, :set] ->
        Map.put(base, :value, "")

      :choice ->
        Map.put(base, :value, nil)

      :multi_choice ->
        Map.put(base, :value, MapSet.new())

      :table ->
        col_count = length(answer.columns || [])
        initial_rows = List.duplicate(List.duplicate("", col_count), 3)
        Map.put(base, :rows, initial_rows)

      :matrix ->
        expected = answer.value || []
        m = length(expected)
        n = expected |> List.first([]) |> length()
        initial_rows = List.duplicate(List.duplicate("", n), m)
        Map.put(base, :rows, initial_rows)

      :self_check ->
        Map.merge(base, %{
          notes: "",
          rubric_checked: MapSet.new(),
          revealed?: false
        })
    end
  end

  @doc """
  Applies HTML form change params to a `%Part{}` input state.
  """
  @spec apply_part_params(Part.t(), map(), map()) :: map()
  def apply_part_params(%Part{answer: %{kind: kind}} = part, state, params) do
    case kind do
      k when k in [:number, :sequence, :set] ->
        val =
          case Map.get(params, "value") do
            v when is_binary(v) -> v
            _ -> state.value
          end

        %{state | value: val}

      :choice ->
        val =
          case Map.get(params, "value") do
            v when is_binary(v) -> v
            nil -> state.value
            _ -> state.value
          end

        %{state | value: val}

      :multi_choice ->
        if Map.has_key?(params, "multi_present") do
          raw_map =
            case Map.get(params, "values") do
              m when is_map(m) -> m
              _ -> %{}
            end

          selected =
            Enum.reduce(raw_map, MapSet.new(), fn {k, v}, acc ->
              if is_binary(k) and v in ["true", true, "on", "1"],
                do: MapSet.put(acc, k),
                else: acc
            end)

          %{state | value: selected}
        else
          state
        end

      :table ->
        col_count = length(part.answer.columns || [])
        row_count = length(state.rows)

        case Map.get(params, "table") do
          grid when is_map(grid) ->
            rows = extract_grid_rows(grid, row_count, col_count, state.rows)
            %{state | rows: rows}

          _ ->
            state
        end

      :matrix ->
        expected = part.answer.value || []
        row_count = length(expected)
        col_count = expected |> List.first([]) |> length()

        case Map.get(params, "matrix") do
          grid when is_map(grid) ->
            rows = extract_grid_rows(grid, row_count, col_count, state.rows)
            %{state | rows: rows}

          _ ->
            state
        end

      :self_check ->
        notes =
          case Map.get(params, "notes") do
            v when is_binary(v) -> v
            _ -> state.notes
          end

        checked =
          if Map.has_key?(params, "rubric_present") do
            raw_rub =
              case Map.get(params, "rubric") do
                m when is_map(m) -> m
                _ -> %{}
              end

            Enum.reduce(raw_rub, MapSet.new(), fn {k, v}, acc ->
              with true <- is_binary(k) and v in ["true", true, "on", "1"],
                   {idx, ""} <- Integer.parse(k) do
                MapSet.put(acc, idx)
              else
                _ -> acc
              end
            end)
          else
            state.rubric_checked
          end

        %{state | notes: notes, rubric_checked: checked}
    end
  end

  defp extract_grid_rows(grid_map, row_count, col_count, fallback_rows) do
    if row_count == 0 or col_count == 0 do
      []
    else
      for r <- 0..(row_count - 1) do
        r_map =
          case Map.get(grid_map, Integer.to_string(r)) do
            m when is_map(m) -> m
            _ -> %{}
          end

        fb_row = Enum.at(fallback_rows, r, [])

        for c <- 0..(col_count - 1) do
          fallback = Enum.at(fb_row, c, "")

          case Map.fetch(r_map, Integer.to_string(c)) do
            {:ok, val} when is_binary(val) -> val
            _ -> fallback
          end
        end
      end
    end
  end

  @doc """
  Adds `count` blank rows to a `:table` part state (capped at `30` rows).
  """
  @spec add_table_rows(Part.t(), map(), pos_integer()) :: map()
  def add_table_rows(%Part{answer: %{kind: :table, columns: cols}}, state, count) do
    col_count = length(cols || [])
    can_add = max(0, min(count, @max_table_rows - length(state.rows)))

    if can_add > 0 do
      extra = List.duplicate(List.duplicate("", col_count), can_add)
      %{state | rows: state.rows ++ extra}
    else
      state
    end
  end

  def add_table_rows(_part, state, _count), do: state

  @doc """
  Removes the last row (or specific `row_idx`) from a `:table` part state while
  always keeping at least 1 row.
  """
  @spec remove_table_row(Part.t(), map(), non_neg_integer() | :last) :: map()
  def remove_table_row(%Part{answer: %{kind: :table}}, state, :last) do
    if length(state.rows) > 1, do: %{state | rows: Enum.drop(state.rows, -1)}, else: state
  end

  def remove_table_row(%Part{answer: %{kind: :table}}, state, r_idx)
      when is_integer(r_idx) and r_idx >= 0 do
    if length(state.rows) > 1 and r_idx < length(state.rows) do
      %{state | rows: List.delete_at(state.rows, r_idx)}
    else
      state
    end
  end

  def remove_table_row(_part, state, _idx), do: state

  @doc """
  Serializes exam answers into plain JSON-safe string-keyed maps for `localStorage`.
  """
  @spec serialize_answers(t(), map()) :: map()
  def serialize_answers(%{problems: problems}, answers) do
    Map.new(problems, fn prob ->
      p_answers = Map.get(answers, prob.index, %{})

      serialized_parts =
        Map.new(prob.exercise.parts, fn %Part{} = part ->
          st = Map.get(p_answers, part.id, initial_part_state(part))
          {part.id, serialize_part_state(part.answer.kind, st)}
        end)

      {Integer.to_string(prob.index), serialized_parts}
    end)
  end

  defp serialize_part_state(kind, st) when kind in [:number, :sequence, :set, :choice] do
    %{"value" => st.value}
  end

  defp serialize_part_state(:multi_choice, st) do
    %{"values" => st.value |> MapSet.to_list() |> Enum.sort()}
  end

  defp serialize_part_state(kind, st) when kind in [:table, :matrix] do
    %{"rows" => st.rows}
  end

  defp serialize_part_state(:self_check, st) do
    %{
      "notes" => st.notes,
      "rubric" => st.rubric_checked |> MapSet.to_list() |> Enum.sort()
    }
  end

  @doc """
  Restores JSON-decoded answers from `localStorage` back into typed part states,
  safely ignoring malformed or out-of-range fields.
  """
  @spec restore_answers(t(), term()) :: map()
  def restore_answers(exam, raw_answers) when is_map(raw_answers) do
    Map.new(exam.problems, fn prob ->
      raw_prob =
        Map.get(raw_answers, Integer.to_string(prob.index)) || Map.get(raw_answers, prob.index) ||
          %{}

      part_map =
        Map.new(prob.exercise.parts, fn %Part{} = part ->
          base = initial_part_state(part)
          raw_part = if is_map(raw_prob), do: Map.get(raw_prob, part.id), else: nil
          {part.id, restore_part_state(part, base, raw_part)}
        end)

      {prob.index, part_map}
    end)
  end

  def restore_answers(exam, _), do: initial_answers(exam)

  defp restore_part_state(_part, base, raw) when not is_map(raw), do: base

  defp restore_part_state(%Part{answer: %{kind: k}}, base, raw)
       when k in [:number, :sequence, :set] do
    val = Map.get(raw, "value")
    if is_binary(val), do: %{base | value: val}, else: base
  end

  defp restore_part_state(%Part{answer: %{kind: :choice}}, base, raw) do
    val = Map.get(raw, "value")
    if is_binary(val) or is_nil(val), do: %{base | value: val}, else: base
  end

  defp restore_part_state(%Part{answer: %{kind: :multi_choice}}, base, raw) do
    case Map.get(raw, "values") do
      list when is_list(list) ->
        set = list |> Enum.filter(&is_binary/1) |> MapSet.new()
        %{base | value: set}

      _ ->
        base
    end
  end

  defp restore_part_state(%Part{answer: %{kind: :table, columns: cols}}, base, raw) do
    col_count = length(cols || [])

    case Map.get(raw, "rows") do
      rows when is_list(rows) and rows != [] ->
        cleaned =
          rows
          |> Enum.take(@max_table_rows)
          |> Enum.map(fn
            row when is_list(row) ->
              padded = Enum.map(row, &safe_cell_string/1) ++ List.duplicate("", col_count)
              Enum.take(padded, col_count)

            _ ->
              List.duplicate("", col_count)
          end)

        %{base | rows: cleaned}

      _ ->
        base
    end
  end

  defp restore_part_state(%Part{answer: %{kind: :matrix, value: expected}}, base, raw) do
    m = length(expected || [])
    n = (expected || []) |> List.first([]) |> length()

    case Map.get(raw, "rows") do
      rows when is_list(rows) and length(rows) == m ->
        cleaned =
          Enum.map(rows, fn
            row when is_list(row) ->
              padded = Enum.map(row, &safe_cell_string/1) ++ List.duplicate("", n)
              Enum.take(padded, n)

            _ ->
              List.duplicate("", n)
          end)

        %{base | rows: cleaned}

      _ ->
        base
    end
  end

  defp restore_part_state(%Part{answer: %{kind: :self_check, rubric: rubric}}, base, raw) do
    max_idx = length(rubric || []) - 1
    notes = if is_binary(raw["notes"]), do: raw["notes"], else: base.notes

    checked =
      case raw["rubric"] do
        list when is_list(list) ->
          list
          |> Enum.filter(&(is_integer(&1) and &1 >= 0 and &1 <= max_idx))
          |> MapSet.new()

        _ ->
          base.rubric_checked
      end

    %{base | notes: notes, rubric_checked: checked}
  end

  @doc """
  Returns `true` if at least one part of `problem` has non-empty user input.
  """
  @spec problem_answered?(exam_problem(), map()) :: boolean()
  def problem_answered?(%{exercise: %Exercise{parts: parts}}, problem_answers)
      when is_map(problem_answers) do
    Enum.any?(parts, fn %Part{} = part ->
      part_answered?(part, Map.get(problem_answers, part.id))
    end)
  end

  def problem_answered?(_, _), do: false

  defp part_answered?(_part, nil), do: false

  defp part_answered?(%Part{answer: %{kind: k}}, %{value: v})
       when k in [:number, :sequence, :set] do
    is_binary(v) and String.trim(v) != ""
  end

  defp part_answered?(%Part{answer: %{kind: :choice}}, %{value: v}) do
    is_binary(v) and String.trim(v) != ""
  end

  defp part_answered?(%Part{answer: %{kind: :multi_choice}}, %{value: %MapSet{} = s}) do
    MapSet.size(s) > 0
  end

  defp part_answered?(%Part{answer: %{kind: k}}, %{rows: rows})
       when k in [:table, :matrix] and is_list(rows) do
    Enum.any?(rows, fn row ->
      Enum.any?(row, &(is_binary(&1) and String.trim(&1) != ""))
    end)
  end

  defp part_answered?(%Part{answer: %{kind: :self_check}}, %{notes: notes, rubric_checked: set}) do
    (is_binary(notes) and String.trim(notes) != "") or MapSet.size(set) > 0
  end

  defp part_answered?(_, _), do: false

  # ==========================================================================
  # 4. Silent Exam Grading & Solution Links
  # ==========================================================================

  @doc """
  Silently grades all problems in `exam` against `answers` and per-problem
  elapsed `problem_seconds` (`%{index => seconds}`).
  """
  @spec grade_exam(t(), map(), map()) :: map()
  def grade_exam(%{problems: problems}, answers, problem_seconds \\ %{}) do
    results =
      Enum.map(problems, fn prob ->
        p_ans = Map.get(answers, prob.index, %{})
        secs = Map.get(problem_seconds, prob.index, 0)
        grade_problem(prob, p_ans, secs)
      end)

    total_score =
      results
      |> Enum.reduce(0.0, &(&1.score + &2))
      |> Float.round(2)

    problem_count = length(problems)
    pct = if problem_count > 0, do: round(total_score / problem_count * 100), else: 0

    %{
      problems: results,
      problem_count: problem_count,
      total_score: total_score,
      score_pct: pct,
      correct_count: Enum.count(results, &(&1.status == :correct)),
      partial_count: Enum.count(results, &(&1.status == :partial)),
      wrong_count: Enum.count(results, &(&1.status == :wrong)),
      unanswered_count: Enum.count(results, &(&1.status == :unanswered)),
      self_check_pending_count: Enum.count(results, &(&1.status == :self_check_pending))
    }
  end

  @doc """
  Grades a single exam problem silently across all its parts.
  """
  @spec grade_problem(exam_problem(), map(), non_neg_integer()) :: map()
  def grade_problem(prob, p_ans, seconds) do
    parts = prob.exercise.parts
    answered? = problem_answered?(prob, p_ans)

    part_results =
      Map.new(parts, fn %Part{} = part ->
        st = Map.get(p_ans, part.id, initial_part_state(part))
        {part.id, grade_part(part, st)}
      end)

    scores =
      Enum.map(parts, fn %Part{id: pid} ->
        case Map.fetch!(part_results, pid) do
          {:ok, _} -> 1.0
          {:partial, d} -> Map.get(d, :score) || 0.0
          {:wrong, d} -> Map.get(d, :score) || 0.0
          {:self_check, d} -> Map.get(d, :score) || 0.0
        end
      end)

    score =
      if parts == [] do
        0.0
      else
        Float.round(Enum.sum(scores) / length(parts), 4)
      end

    has_unrated_self_check? =
      Enum.any?(parts, fn %Part{id: pid, answer: %{kind: kind}} ->
        kind == :self_check and
          MapSet.size(get_in(p_ans, [pid, :rubric_checked]) || MapSet.new()) == 0
      end)

    status =
      cond do
        score >= 0.9999 -> :correct
        has_unrated_self_check? -> :self_check_pending
        not answered? -> :unanswered
        score > 0.0 -> :partial
        true -> :wrong
      end

    %{
      index: prob.index,
      problem: prob,
      part_results: part_results,
      score: score,
      status: status,
      answered?: answered?,
      seconds: max(seconds, 0),
      expected_seconds: max(prob.exercise.minutes || 5, 1) * 60
    }
  end

  defp grade_part(%Part{answer: %{kind: :self_check}} = part, st) do
    checked = MapSet.to_list(st.rubric_checked)

    if checked == [] do
      Checking.check(part.answer, nil)
    else
      Checking.check(part.answer, %{checked: checked})
    end
  end

  defp grade_part(%Part{answer: %{kind: k}} = part, st) when k in [:table, :matrix] do
    Checking.check(part.answer, st.rows)
  end

  defp grade_part(%Part{answer: %{kind: :multi_choice}} = part, st) do
    Checking.check(part.answer, MapSet.to_list(st.value))
  end

  defp grade_part(%Part{} = part, st) do
    Checking.check(part.answer, st.value)
  end

  @doc """
  Returns the Practice route linking directly to the problem's full worked solution.
  """
  @spec solution_href(exam_problem(), String.t()) :: String.t()
  def solution_href(%{kind: :static, topic_slug: slug, exercise: %Exercise{id: id}}, locale) do
    "/topics/#{slug}/practice/#{id}?lang=#{locale}"
  end

  def solution_href(
        %{kind: :generated, topic_slug: slug, generator_id: gen_id, seed: seed},
        locale
      ) do
    "/topics/#{slug}/practice/gen/#{gen_id}?seed=#{seed}&lang=#{locale}"
  end

  defp safe_cell_string(v) when is_binary(v), do: v
  defp safe_cell_string(v) when is_integer(v), do: Integer.to_string(v)
  defp safe_cell_string(v) when is_float(v), do: Float.to_string(v)
  defp safe_cell_string(true), do: "true"
  defp safe_cell_string(false), do: "false"
  defp safe_cell_string(_), do: ""

  defp parse_bounded_int(val, min_v, max_v, default) when is_binary(val) do
    case Integer.parse(String.trim(val)) do
      {n, ""} when n >= min_v and n <= max_v -> n
      _ -> default
    end
  end

  defp parse_bounded_int(val, min_v, max_v, _default)
       when is_integer(val) and val >= min_v and val <= max_v,
       do: val

  defp parse_bounded_int(_, _min_v, _max_v, default), do: default
end
