defmodule NetLab.Content.Parser do
  @moduledoc """
  Parses and validates `content/` YAML and Markdown files into `NetLab.Content.*` structs.
  Raises `NetLab.Content.Error` naming the exact file and field on any invalid input.
  """

  alias NetLab.Content.{
    Algorithm,
    Answer,
    CodeExercise,
    Error,
    Exercise,
    Flashcard,
    GeneratorSpec,
    Graph,
    Instance,
    Markdown,
    NotationItem,
    Part,
    Topic,
    TopicEntry,
    WorkedExample
  }

  @slug_rx ~r/^[a-z0-9]+(-[a-z0-9]+)*$/
  @id_rx ~r/^[a-z0-9]+([-_][a-z0-9]+)*$/
  @part_id_rx ~r/^[a-z]$/
  @allowed_packages ~w(networkx numpy scipy matplotlib)

  @doc """
  Loads and validates an entire `content/` directory tree.
  """
  @spec load_dir!(Path.t()) :: %{
          index: [TopicEntry.t()],
          topics: %{String.t() => Topic.t()},
          code_exercises: [CodeExercise.t()],
          files: [String.t()]
        }
  def load_dir!(content_dir) do
    repo_root = Path.dirname(content_dir)
    index_abs = Path.join([content_dir, "topics", "index.yml"])
    index_rel = rel_path(index_abs, repo_root)

    if not File.exists?(index_abs) do
      fail!(index_rel, "<file>", "missing index.yml")
    end

    raw_index = read_yaml!(index_abs, index_rel)
    entries = parse_index!(raw_index, index_rel)

    topic_folders = discover_topic_folders(Path.join(content_dir, "topics"))

    {topics_map, topic_files} =
      Enum.reduce(entries, {%{}, [index_abs]}, fn entry, {acc_topics, acc_files} ->
        case entry.status do
          :coming_soon ->
            {acc_topics, acc_files}

          :ready ->
            folder =
              case Map.fetch(topic_folders, entry.slug) do
                {:ok, path} ->
                  path

                :error ->
                  fail!(
                    index_rel,
                    "topics[#{entry.slug}].status",
                    "topic '#{entry.slug}' is marked ready but folder content/topics/NN-#{entry.slug}/ does not exist"
                  )
              end

            {topic, files} = load_ready_topic!(folder, entry, repo_root)
            {Map.put(acc_topics, entry.slug, topic), Enum.reverse(files) ++ acc_files}
        end
      end)

    topic_order_map = Map.new(entries, &{&1.slug, &1.order})

    {code_exercises, code_files} =
      load_code_exercises!(Path.join(content_dir, "code"), repo_root, topic_order_map)

    %{
      index: entries,
      topics: topics_map,
      code_exercises: code_exercises,
      files: Enum.reverse(code_files ++ topic_files) |> Enum.uniq()
    }
  end

  @doc """
  Returns the sorted list of all trackable files currently under `content_dir`
  so Mix can detect added or removed content files via `__mix_recompile__?/0`.
  """
  @spec list_content_files(Path.t()) :: [String.t()]
  def list_content_files(content_dir) do
    patterns = [
      Path.join([content_dir, "topics", "index.yml"]),
      Path.join([content_dir, "topics", "*", "*.{yml,yaml,md}"]),
      Path.join([content_dir, "code", "*", "*", "*.{yml,yaml,py}"])
    ]

    patterns
    |> Enum.flat_map(&Path.wildcard/1)
    |> Enum.sort()
  end

  # ---------- Index ----------

  defp parse_index!(data, file) when is_map(data) do
    check_allowed_keys!(data, ["topics"], file, "<root>")
    raw_topics = require_non_empty_list!(data, "topics", file, "topics")

    entries =
      raw_topics
      |> Enum.with_index()
      |> Enum.map(fn {item, idx} ->
        field = "topics[#{idx}]"
        expect_map!(item, file, field)
        check_allowed_keys!(item, ["slug", "order", "status", "title"], file, field)

        slug = require_regex_string!(item, "slug", @slug_rx, file, "#{field}.slug")
        order = require_pos_integer!(item, "order", file, "#{field}.order")
        status = parse_status!(Map.get(item, "status"), file, "#{field}.status")
        title = parse_localized!(Map.get(item, "title"), file, "#{field}.title", status == :ready)

        %TopicEntry{
          slug: slug,
          order: order,
          status: status,
          title: title
        }
      end)

    ensure_unique!(entries, & &1.slug, file, "topics.slug", "duplicate topic slug")
    ensure_unique!(entries, & &1.order, file, "topics.order", "duplicate topic order")

    Enum.sort_by(entries, & &1.order)
  end

  defp parse_index!(_other, file), do: fail!(file, "<root>", "expected a YAML mapping")

  defp discover_topic_folders(topics_dir) do
    if File.dir?(topics_dir) do
      topics_dir
      |> File.ls!()
      |> Enum.reduce(%{}, fn name, acc ->
        full = Path.join(topics_dir, name)

        if File.dir?(full) do
          slug =
            case Regex.run(~r/^\d+-(.+)$/, name) do
              [_, rest] -> rest
              _ -> name
            end

          Map.put(acc, slug, full)
        else
          acc
        end
      end)
    else
      %{}
    end
  end

  # ---------- Ready Topic ----------

  defp load_ready_topic!(folder, %TopicEntry{} = entry, repo_root) do
    topic_yml_abs = Path.join(folder, "topic.yml")
    theory_en_abs = Path.join(folder, "theory.en.md")
    theory_es_abs = Path.join(folder, "theory.es.md")

    topic_rel = rel_path(topic_yml_abs, repo_root)
    theory_en_rel = rel_path(theory_en_abs, repo_root)
    theory_es_rel = rel_path(theory_es_abs, repo_root)

    if not File.exists?(topic_yml_abs) do
      fail!(topic_rel, "<file>", "missing topic.yml for ready topic '#{entry.slug}'")
    end

    if not File.exists?(theory_en_abs) do
      fail!(theory_en_rel, "<file>", "missing theory.en.md for ready topic '#{entry.slug}'")
    end

    if not File.exists?(theory_es_abs) do
      fail!(theory_es_rel, "<file>", "missing theory.es.md for ready topic '#{entry.slug}'")
    end

    theory_en = File.read!(theory_en_abs)
    theory_es = File.read!(theory_es_abs)
    validate_theory!(theory_en, theory_en_rel, theory_es, theory_es_rel)

    raw_topic = read_yaml!(topic_yml_abs, topic_rel)
    topic = parse_topic!(raw_topic, %{en: theory_en, es: theory_es}, entry, topic_rel)

    {topic, [topic_yml_abs, theory_en_abs, theory_es_abs]}
  end

  defp validate_theory!(en_text, en_rel, es_text, es_rel) do
    if not Markdown.dollars_balanced?(en_text) do
      fail!(en_rel, "theory", "unbalanced $ math delimiters")
    end

    if not Markdown.dollars_balanced?(es_text) do
      fail!(es_rel, "theory", "unbalanced $ math delimiters")
    end

    en_sections = count_h2_sections(en_text)
    es_sections = count_h2_sections(es_text)

    if en_sections != es_sections do
      fail!(
        es_rel,
        "theory",
        "section count mismatch: theory.en.md has #{en_sections} '##' sections, theory.es.md has #{es_sections}"
      )
    end
  end

  defp count_h2_sections(text) do
    text
    |> String.split(~r/\r?\n/)
    |> Enum.count(&String.starts_with?(&1, "## "))
  end

  defp parse_topic!(data, theory_map, %TopicEntry{} = entry, file) when is_map(data) do
    allowed = [
      "slug",
      "order",
      "status",
      "title",
      "summary",
      "prerequisites",
      "essentials",
      "notation",
      "algorithms",
      "worked_examples",
      "exercises",
      "generators",
      "flashcards",
      "mistakes"
    ]

    check_allowed_keys!(data, allowed, file, "<root>")

    slug = require_regex_string!(data, "slug", @slug_rx, file, "slug")
    order = require_pos_integer!(data, "order", file, "order")
    status = parse_status!(Map.get(data, "status"), file, "status")
    ready? = status == :ready

    if slug != entry.slug do
      fail!(file, "slug", "slug '#{slug}' does not match index.yml '#{entry.slug}'")
    end

    if order != entry.order do
      fail!(file, "order", "order #{order} does not match index.yml #{entry.order}")
    end

    if status != entry.status do
      fail!(file, "status", "status '#{status}' does not match index.yml '#{entry.status}'")
    end

    title = parse_localized!(Map.get(data, "title"), file, "title", ready?)

    if title.en != entry.title.en do
      fail!(
        file,
        "title.en",
        "English title '#{title.en}' differs from index.yml '#{entry.title.en}'"
      )
    end

    if entry.title.es && title.es != entry.title.es do
      fail!(
        file,
        "title.es",
        "Spanish title '#{title.es}' differs from index.yml '#{entry.title.es}'"
      )
    end

    summary = parse_localized!(Map.get(data, "summary"), file, "summary", ready?)
    prerequisites = parse_slug_list!(Map.get(data, "prerequisites") || [], file, "prerequisites")

    raw_essentials = require_non_empty_list!(data, "essentials", file, "essentials")
    essentials = parse_localized_list!(raw_essentials, file, "essentials", ready?)

    notation =
      parse_items!(Map.get(data, "notation") || [], &parse_notation_item!(&1, file, &2, ready?))

    algorithms =
      parse_items!(Map.get(data, "algorithms") || [], &parse_algorithm!(&1, file, &2, ready?))

    worked_examples =
      parse_items!(
        Map.get(data, "worked_examples") || [],
        &parse_worked_example!(&1, file, &2, ready?)
      )

    exercises =
      parse_items!(Map.get(data, "exercises") || [], &parse_exercise!(&1, file, &2, ready?))

    generators =
      parse_items!(Map.get(data, "generators") || [], &parse_generator!(&1, file, &2, ready?))

    flashcards =
      parse_items!(Map.get(data, "flashcards") || [], &parse_flashcard!(&1, file, &2, ready?))

    mistakes = parse_localized_list!(Map.get(data, "mistakes") || [], file, "mistakes", ready?)

    check_unique_topic_ids!(
      [
        {"notation", notation},
        {"algorithms", algorithms},
        {"worked_examples", worked_examples},
        {"exercises", exercises},
        {"generators", generators},
        {"flashcards", flashcards}
      ],
      file
    )

    {theory_en_html, theory_en_toc} = Markdown.to_html_with_toc(theory_map.en)
    {theory_es_html, theory_es_toc} = Markdown.to_html_with_toc(theory_map.es)

    %Topic{
      slug: slug,
      order: order,
      status: status,
      title: title,
      summary: summary,
      summary_html: Markdown.localized_to_html(summary),
      prerequisites: prerequisites,
      essentials: essentials,
      essentials_html: Enum.map(essentials, &Markdown.localized_to_html/1),
      theory: theory_map,
      theory_html: %{en: theory_en_html, es: theory_es_html},
      theory_toc: %{en: theory_en_toc, es: theory_es_toc},
      notation: notation,
      algorithms: algorithms,
      worked_examples: worked_examples,
      exercises: exercises,
      generators: generators,
      flashcards: flashcards,
      mistakes: mistakes,
      mistakes_html: Enum.map(mistakes, &Markdown.localized_to_html/1)
    }
  end

  defp parse_topic!(_other, _theory, _entry, file),
    do: fail!(file, "<root>", "expected a YAML mapping")

  defp check_unique_topic_ids!(sections, file) do
    Enum.reduce(sections, %{}, fn {section_name, items}, seen ->
      Enum.reduce(items, seen, fn item, acc ->
        case Map.fetch(acc, item.id) do
          {:ok, prev_section} ->
            fail!(
              file,
              "#{section_name}.id",
              "duplicate id '#{item.id}' (already used in #{prev_section})"
            )

          :error ->
            Map.put(acc, item.id, section_name)
        end
      end)
    end)
  end

  # ---------- Topic Sub-items ----------

  defp parse_notation_item!(item, file, idx, ready?) do
    field = "notation[#{idx}]"
    expect_map!(item, file, field)

    check_allowed_keys!(
      item,
      ["id", "symbol", "read", "meaning", "example", "distractors"],
      file,
      field
    )

    id = require_regex_string!(item, "id", @id_rx, file, "#{field}.id")
    symbol = require_non_empty_string!(item, "symbol", file, "#{field}.symbol")
    read = parse_localized!(Map.get(item, "read"), file, "#{field}.read", ready?)
    meaning = parse_localized!(Map.get(item, "meaning"), file, "#{field}.meaning", ready?)

    example =
      parse_optional_localized!(Map.get(item, "example"), file, "#{field}.example", ready?)

    distractors =
      parse_string_list!(Map.get(item, "distractors") || [], file, "#{field}.distractors")

    %NotationItem{
      id: id,
      symbol: symbol,
      read: read,
      meaning: meaning,
      meaning_html: Markdown.localized_to_html(meaning),
      example: example,
      example_html: Markdown.localized_to_html(example),
      distractors: distractors
    }
  end

  defp parse_algorithm!(item, file, idx, ready?) do
    field = "algorithms[#{idx}]"
    expect_map!(item, file, field)
    check_allowed_keys!(item, ["id", "name", "input", "steps", "stop", "pitfalls"], file, field)

    id = require_regex_string!(item, "id", @id_rx, file, "#{field}.id")
    name = parse_localized!(Map.get(item, "name"), file, "#{field}.name", ready?)
    input = parse_optional_localized!(Map.get(item, "input"), file, "#{field}.input", ready?)
    raw_steps = require_non_empty_list!(item, "steps", file, "#{field}.steps")
    steps = parse_localized_list!(raw_steps, file, "#{field}.steps", ready?)
    stop = parse_optional_localized!(Map.get(item, "stop"), file, "#{field}.stop", ready?)

    pitfalls =
      parse_localized_list!(Map.get(item, "pitfalls") || [], file, "#{field}.pitfalls", ready?)

    %Algorithm{
      id: id,
      name: name,
      input: input,
      input_html: Markdown.localized_to_html(input),
      steps: steps,
      steps_html: Enum.map(steps, &Markdown.localized_to_html/1),
      stop: stop,
      stop_html: Markdown.localized_to_html(stop),
      pitfalls: pitfalls,
      pitfalls_html: Enum.map(pitfalls, &Markdown.localized_to_html/1)
    }
  end

  defp parse_worked_example!(item, file, idx, ready?) do
    field = "worked_examples[#{idx}]"
    expect_map!(item, file, field)

    check_allowed_keys!(
      item,
      ["id", "title", "intro", "instance", "steps", "result"],
      file,
      field
    )

    id = require_regex_string!(item, "id", @id_rx, file, "#{field}.id")
    title = parse_localized!(Map.get(item, "title"), file, "#{field}.title", ready?)
    intro = parse_optional_localized!(Map.get(item, "intro"), file, "#{field}.intro", ready?)

    instance =
      parse_optional_instance!(Map.get(item, "instance"), file, "#{field}.instance", ready?)

    raw_steps = require_non_empty_list!(item, "steps", file, "#{field}.steps")

    steps =
      raw_steps
      |> Enum.with_index()
      |> Enum.map(fn {step, s_idx} ->
        s_field = "#{field}.steps[#{s_idx}]"
        expect_map!(step, file, s_field)
        check_allowed_keys!(step, ["title", "text", "highlight"], file, s_field)

        step_title =
          parse_optional_localized!(Map.get(step, "title"), file, "#{s_field}.title", ready?)

        step_text = parse_localized!(Map.get(step, "text"), file, "#{s_field}.text", ready?)

        highlight =
          parse_optional_highlight!(Map.get(step, "highlight"), file, "#{s_field}.highlight")

        %{
          title: step_title,
          text: step_text,
          text_html: Markdown.localized_to_html(step_text),
          highlight: highlight
        }
      end)

    result = parse_optional_localized!(Map.get(item, "result"), file, "#{field}.result", ready?)

    %WorkedExample{
      id: id,
      title: title,
      intro: intro,
      intro_html: Markdown.localized_to_html(intro),
      instance: instance,
      steps: steps,
      result: result,
      result_html: Markdown.localized_to_html(result)
    }
  end

  defp parse_optional_highlight!(nil, _file, _field), do: nil

  defp parse_optional_highlight!(hl, file, field) when is_map(hl) do
    check_allowed_keys!(hl, ["vertices", "edges"], file, field)
    vertices = parse_string_list!(Map.get(hl, "vertices") || [], file, "#{field}.vertices")

    edges =
      case Map.get(hl, "edges") || [] do
        list when is_list(list) ->
          Enum.with_index(list)
          |> Enum.map(fn
            {[u, v], _e_idx} when is_binary(u) and is_binary(v) ->
              [u, v]

            {_, e_idx} ->
              fail!(
                file,
                "#{field}.edges[#{e_idx}]",
                "expected a 2-element vertex id pair [u, v]"
              )
          end)

        _ ->
          fail!(file, "#{field}.edges", "expected a list of edge pairs")
      end

    %{vertices: vertices, edges: edges}
  end

  defp parse_optional_highlight!(_other, file, field),
    do: fail!(file, field, "expected a mapping for highlight")

  defp parse_exercise!(item, file, idx, ready?) do
    field = "exercises[#{idx}]"
    expect_map!(item, file, field)

    allowed = [
      "id",
      "type",
      "level",
      "minutes",
      "title",
      "statement",
      "instance",
      "rules",
      "parts",
      "why",
      "verify"
    ]

    check_allowed_keys!(item, allowed, file, field)

    id = require_regex_string!(item, "id", @id_rx, file, "#{field}.id")
    type = parse_exercise_type!(Map.get(item, "type"), file, "#{field}.type")
    level = parse_level!(Map.get(item, "level"), file, "#{field}.level")
    minutes = parse_int_range!(Map.get(item, "minutes"), 1, 20, file, "#{field}.minutes")
    title = parse_localized!(Map.get(item, "title"), file, "#{field}.title", ready?)
    statement = parse_localized!(Map.get(item, "statement"), file, "#{field}.statement", ready?)

    instance =
      parse_optional_instance!(Map.get(item, "instance"), file, "#{field}.instance", ready?)

    rules = parse_optional_localized!(Map.get(item, "rules"), file, "#{field}.rules", ready?)

    raw_parts = require_non_empty_list!(item, "parts", file, "#{field}.parts")
    parts = parse_items!(raw_parts, &parse_part!(&1, file, "#{field}.parts[#{&2}]", ready?))

    ensure_unique!(
      parts,
      & &1.id,
      file,
      "#{field}.parts.id",
      "duplicate part id in exercise '#{id}'"
    )

    why = parse_why!(Map.get(item, "why"), file, "#{field}.why", ready?)
    verify = parse_optional_verify!(Map.get(item, "verify"), file, "#{field}.verify")

    %Exercise{
      id: id,
      type: type,
      level: level,
      minutes: minutes,
      title: title,
      statement: statement,
      statement_html: Markdown.localized_to_html(statement),
      instance: instance,
      rules: rules,
      rules_html: Markdown.localized_to_html(rules),
      parts: parts,
      why: why,
      why_html: %{
        prompt: Markdown.localized_to_html(why.prompt),
        answer: Markdown.localized_to_html(why.answer)
      },
      verify: verify
    }
  end

  defp parse_part!(item, file, field, ready?) do
    expect_map!(item, file, field)
    check_allowed_keys!(item, ["id", "prompt", "answer", "hints", "solution"], file, field)

    id = require_regex_string!(item, "id", @part_id_rx, file, "#{field}.id")
    prompt = parse_localized!(Map.get(item, "prompt"), file, "#{field}.prompt", ready?)
    answer = parse_answer!(Map.get(item, "answer"), file, "#{field}.answer", ready?)

    raw_hints = Map.get(item, "hints") || []

    if is_list(raw_hints) and length(raw_hints) > 3 do
      fail!(file, "#{field}.hints", "at most 3 hints are allowed per part")
    end

    hints = parse_localized_list!(raw_hints, file, "#{field}.hints", ready?)
    solution = parse_solution!(Map.get(item, "solution"), file, "#{field}.solution", ready?)

    %Part{
      id: id,
      prompt: prompt,
      prompt_html: Markdown.localized_to_html(prompt),
      answer: answer,
      hints: hints,
      hints_html: Enum.map(hints, &Markdown.localized_to_html/1),
      solution: solution,
      solution_html: %{
        key: Markdown.localized_to_html(solution.key),
        full: Markdown.localized_to_html(solution.full)
      }
    }
  end

  defp parse_solution!(sol, file, field, ready?) when is_map(sol) do
    check_allowed_keys!(sol, ["key", "full"], file, field)
    key = parse_localized!(Map.get(sol, "key"), file, "#{field}.key", ready?)
    full = parse_localized!(Map.get(sol, "full"), file, "#{field}.full", ready?)
    %{key: key, full: full}
  end

  defp parse_solution!(_other, file, field, _ready?),
    do: fail!(file, field, "expected solution mapping with 'key' and 'full'")

  defp parse_why!(why, file, field, ready?) when is_map(why) do
    check_allowed_keys!(why, ["prompt", "answer"], file, field)
    prompt = parse_localized!(Map.get(why, "prompt"), file, "#{field}.prompt", ready?)
    answer = parse_localized!(Map.get(why, "answer"), file, "#{field}.answer", ready?)
    %{prompt: prompt, answer: answer}
  end

  defp parse_why!(_other, file, field, _ready?),
    do: fail!(file, field, "expected why mapping with 'prompt' and 'answer'")

  defp parse_optional_verify!(nil, _file, _field), do: nil

  defp parse_optional_verify!(verify, file, field) when is_map(verify) do
    check_allowed_keys!(verify, ["solver", "args", "parts"], file, field)
    solver = require_non_empty_string!(verify, "solver", file, "#{field}.solver")

    args =
      case Map.get(verify, "args") || %{} do
        m when is_map(m) -> m
        _ -> fail!(file, "#{field}.args", "expected a mapping")
      end

    parts = parse_string_list!(Map.get(verify, "parts") || [], file, "#{field}.parts")
    %{solver: solver, args: args, parts: parts}
  end

  defp parse_optional_verify!(_other, file, field),
    do: fail!(file, field, "expected a mapping for verify")

  defp parse_answer!(ans, file, field, ready?) when is_map(ans) do
    allowed = [
      "kind",
      "value",
      "tolerance",
      "options",
      "accept_reversed",
      "undirected_pairs",
      "columns",
      "column_types",
      "rubric"
    ]

    check_allowed_keys!(ans, allowed, file, field)
    kind = parse_answer_kind!(Map.get(ans, "kind"), file, "#{field}.kind")

    value =
      if kind == :self_check do
        Map.get(ans, "value")
      else
        if not Map.has_key?(ans, "value") do
          fail!(file, "#{field}.value", "missing required answer value for kind '#{kind}'")
        end

        Map.get(ans, "value")
      end

    options =
      if kind in [:choice, :multi_choice] do
        raw_opts = require_non_empty_list!(ans, "options", file, "#{field}.options")
        parsed_opts = parse_localized_list!(raw_opts, file, "#{field}.options", ready?)
        validate_choice_value!(kind, value, length(parsed_opts), file, "#{field}.value")
        parsed_opts
      else
        nil
      end

    {columns, column_types} =
      if kind == :table do
        cols =
          ans
          |> require_non_empty_list!("columns", file, "#{field}.columns")
          |> parse_string_list!(file, "#{field}.columns")

        types =
          ans
          |> require_non_empty_list!("column_types", file, "#{field}.column_types")
          |> parse_column_types!(file, "#{field}.column_types")

        if length(cols) != length(types) do
          fail!(file, "#{field}.column_types", "columns and column_types must have equal length")
        end

        validate_table_rows!(value, cols, types, file, "#{field}.value")
        {cols, types}
      else
        {nil, nil}
      end

    rubric =
      if kind == :self_check do
        raw_rubric = require_non_empty_list!(ans, "rubric", file, "#{field}.rubric")
        parse_localized_list!(raw_rubric, file, "#{field}.rubric", ready?)
      else
        nil
      end

    tolerance =
      case Map.get(ans, "tolerance") do
        nil -> nil
        n when is_number(n) and n >= 0 -> n
        _ -> fail!(file, "#{field}.tolerance", "expected a non-negative number")
      end

    %Answer{
      kind: kind,
      value: value,
      tolerance: tolerance,
      options: options,
      options_html: if(options, do: Enum.map(options, &Markdown.localized_to_html/1), else: nil),
      accept_reversed:
        parse_optional_bool!(Map.get(ans, "accept_reversed"), file, "#{field}.accept_reversed"),
      undirected_pairs:
        parse_optional_bool!(Map.get(ans, "undirected_pairs"), file, "#{field}.undirected_pairs"),
      columns: columns,
      column_types: column_types,
      rubric: rubric,
      rubric_html: if(rubric, do: Enum.map(rubric, &Markdown.localized_to_html/1), else: nil)
    }
  end

  defp parse_answer!(_other, file, field, _ready?),
    do: fail!(file, field, "expected an answer mapping")

  defp validate_choice_value!(:choice, val, n, file, field) do
    if not (is_integer(val) and val >= 0 and val < n) do
      fail!(file, field, "choice value must be an integer index in 0..#{n - 1}")
    end
  end

  defp validate_choice_value!(:multi_choice, vals, n, file, field) when is_list(vals) do
    if Enum.any?(vals, fn v -> not (is_integer(v) and v >= 0 and v < n) end) do
      fail!(file, field, "multi_choice values must be integer indices in 0..#{n - 1}")
    end
  end

  defp validate_choice_value!(:multi_choice, _vals, _n, file, field),
    do: fail!(file, field, "multi_choice value must be a list of option indices")

  defp validate_table_rows!(rows, cols, types, file, field) when is_list(rows) do
    expected_len = length(cols)

    rows
    |> Enum.with_index()
    |> Enum.each(fn
      {row, r_idx} when is_list(row) ->
        if length(row) != expected_len do
          fail!(
            file,
            "#{field}[#{r_idx}]",
            "row has #{length(row)} cells, expected #{expected_len}"
          )
        end

        row
        |> Enum.zip(Enum.zip(cols, types))
        |> Enum.each(fn {cell, {col_name, col_type}} ->
          validate_table_cell!(cell, col_type, col_name, r_idx, file, field)
        end)

      {_, r_idx} ->
        fail!(file, "#{field}[#{r_idx}]", "expected a list of cells")
    end)
  end

  defp validate_table_rows!(_other, _cols, _types, file, field),
    do: fail!(file, field, "expected table value to be a list of rows")

  defp validate_table_cell!(cell, :number, col_name, r_idx, file, field) do
    if not (is_number(cell) or cell in ["inf", "-"]) do
      fail!(
        file,
        "#{field}[#{r_idx}].#{col_name}",
        "expected a number, 'inf', or '-', got #{inspect(cell)}"
      )
    end
  end

  defp validate_table_cell!(cell, :set, col_name, r_idx, file, field) do
    if not (is_binary(cell) and String.starts_with?(cell, "{") and String.ends_with?(cell, "}")) do
      fail!(
        file,
        "#{field}[#{r_idx}].#{col_name}",
        "set cells must be written like '{1,2}' or '{}', got #{inspect(cell)}"
      )
    end
  end

  defp validate_table_cell!(cell, :token, col_name, r_idx, file, field) do
    if not (is_binary(cell) or is_number(cell)) do
      fail!(
        file,
        "#{field}[#{r_idx}].#{col_name}",
        "expected a token string or number, got #{inspect(cell)}"
      )
    end
  end

  defp parse_generator!(item, file, idx, ready?) do
    field = "generators[#{idx}]"
    expect_map!(item, file, field)

    allowed = [
      "id",
      "generator",
      "type",
      "level",
      "minutes",
      "title",
      "params",
      "statement",
      "rules",
      "parts",
      "why"
    ]

    check_allowed_keys!(item, allowed, file, field)

    id = require_regex_string!(item, "id", @id_rx, file, "#{field}.id")
    generator = require_non_empty_string!(item, "generator", file, "#{field}.generator")
    type = parse_exercise_type!(Map.get(item, "type"), file, "#{field}.type")
    level = parse_level!(Map.get(item, "level"), file, "#{field}.level")
    minutes = parse_int_range!(Map.get(item, "minutes"), 1, 20, file, "#{field}.minutes")
    title = parse_localized!(Map.get(item, "title"), file, "#{field}.title", ready?)

    params =
      case Map.get(item, "params") || %{} do
        m when is_map(m) -> m
        _ -> fail!(file, "#{field}.params", "expected a mapping")
      end

    statement = parse_localized!(Map.get(item, "statement"), file, "#{field}.statement", ready?)
    rules = parse_optional_localized!(Map.get(item, "rules"), file, "#{field}.rules", ready?)

    raw_parts = require_non_empty_list!(item, "parts", file, "#{field}.parts")

    parts =
      raw_parts
      |> Enum.with_index()
      |> Enum.map(fn {p, p_idx} ->
        p_field = "#{field}.parts[#{p_idx}]"
        expect_map!(p, file, p_field)

        check_allowed_keys!(
          p,
          [
            "id",
            "prompt",
            "answer_from",
            "kind",
            "columns",
            "column_types",
            "accept_reversed",
            "undirected_pairs"
          ],
          file,
          p_field
        )

        kind = parse_generator_part_kind!(Map.get(p, "kind"), file, "#{p_field}.kind")

        columns =
          if Map.has_key?(p, "columns") do
            parse_string_list!(Map.get(p, "columns"), file, "#{p_field}.columns")
          else
            nil
          end

        column_types =
          if Map.has_key?(p, "column_types") do
            parse_column_types!(Map.get(p, "column_types"), file, "#{p_field}.column_types")
          else
            nil
          end

        if columns && column_types && length(columns) != length(column_types) do
          fail!(
            file,
            "#{p_field}.column_types",
            "columns and column_types must have equal length"
          )
        end

        %{
          id: require_regex_string!(p, "id", @part_id_rx, file, "#{p_field}.id"),
          prompt: parse_localized!(Map.get(p, "prompt"), file, "#{p_field}.prompt", ready?),
          answer_from:
            require_non_empty_string!(p, "answer_from", file, "#{p_field}.answer_from"),
          kind: kind,
          columns: columns,
          column_types: column_types,
          accept_reversed:
            parse_optional_bool!(
              Map.get(p, "accept_reversed"),
              file,
              "#{p_field}.accept_reversed"
            ),
          undirected_pairs:
            parse_optional_bool!(
              Map.get(p, "undirected_pairs"),
              file,
              "#{p_field}.undirected_pairs"
            )
        }
      end)

    ensure_unique!(
      parts,
      & &1.id,
      file,
      "#{field}.parts.id",
      "duplicate part id in generator '#{id}'"
    )

    why =
      if Map.has_key?(item, "why") and Map.get(item, "why") != nil do
        parse_why!(Map.get(item, "why"), file, "#{field}.why", ready?)
      else
        nil
      end

    %GeneratorSpec{
      id: id,
      generator: generator,
      type: type,
      level: level,
      minutes: minutes,
      title: title,
      params: params,
      statement: statement,
      rules: rules,
      rules_html: Markdown.localized_to_html(rules),
      parts: parts,
      why: why,
      why_html:
        if(why,
          do: %{
            prompt: Markdown.localized_to_html(why.prompt),
            answer: Markdown.localized_to_html(why.answer)
          },
          else: nil
        )
    }
  end

  defp parse_flashcard!(item, file, idx, ready?) do
    field = "flashcards[#{idx}]"
    expect_map!(item, file, field)
    check_allowed_keys!(item, ["id", "front", "back"], file, field)

    id = require_regex_string!(item, "id", @id_rx, file, "#{field}.id")
    front = parse_localized!(Map.get(item, "front"), file, "#{field}.front", ready?)
    back = parse_localized!(Map.get(item, "back"), file, "#{field}.back", ready?)

    %Flashcard{
      id: id,
      front: front,
      front_html: Markdown.localized_to_html(front),
      back: back,
      back_html: Markdown.localized_to_html(back)
    }
  end

  # ---------- Instances & Graphs ----------

  defp parse_optional_instance!(nil, _file, _field, _ready?), do: nil

  defp parse_optional_instance!(inst, file, field, ready?) when is_map(inst) do
    check_allowed_keys!(inst, ["kind", "graph", "rows", "cols", "cells", "caption"], file, field)

    kind =
      case Map.get(inst, "kind") do
        "graph" -> :graph
        "matrix" -> :matrix
        "table" -> :table
        other -> fail!(file, "#{field}.kind", "invalid instance kind #{inspect(other)}")
      end

    caption =
      parse_optional_localized!(Map.get(inst, "caption"), file, "#{field}.caption", ready?)

    case kind do
      :graph ->
        graph = parse_graph!(Map.get(inst, "graph"), file, "#{field}.graph", ready?)
        %Instance{kind: :graph, graph: graph, caption: caption}

      matrix_or_table ->
        rows =
          inst
          |> require_list!("rows", file, "#{field}.rows")
          |> parse_string_list!(file, "#{field}.rows")

        cols =
          inst
          |> require_list!("cols", file, "#{field}.cols")
          |> parse_string_list!(file, "#{field}.cols")

        cells = require_list!(inst, "cells", file, "#{field}.cells")

        if length(cells) != length(rows) or
             Enum.any?(cells, &(not is_list(&1) or length(&1) != length(cols))) do
          fail!(file, "#{field}.cells", "matrix cells dimensions must match rows x cols")
        end

        %Instance{kind: matrix_or_table, rows: rows, cols: cols, cells: cells, caption: caption}
    end
  end

  defp parse_optional_instance!(_other, file, field, _ready?),
    do: fail!(file, field, "expected an instance mapping")

  defp parse_graph!(graph, file, field, ready?) when is_map(graph) do
    check_allowed_keys!(graph, ["directed", "vertices", "edges"], file, field)

    directed =
      case Map.get(graph, "directed") do
        b when is_boolean(b) -> b
        _ -> fail!(file, "#{field}.directed", "expected a boolean")
      end

    raw_vertices = require_non_empty_list!(graph, "vertices", file, "#{field}.vertices")

    vertices =
      raw_vertices
      |> Enum.with_index()
      |> Enum.map(fn {v, v_idx} ->
        v_field = "#{field}.vertices[#{v_idx}]"
        expect_map!(v, file, v_field)
        check_allowed_keys!(v, ["id", "label", "x", "y"], file, v_field)

        %{
          id: require_non_empty_string!(v, "id", file, "#{v_field}.id"),
          label: parse_optional_localized!(Map.get(v, "label"), file, "#{v_field}.label", ready?),
          x: parse_optional_number!(Map.get(v, "x"), file, "#{v_field}.x"),
          y: parse_optional_number!(Map.get(v, "y"), file, "#{v_field}.y")
        }
      end)

    ensure_unique!(vertices, & &1.id, file, "#{field}.vertices.id", "duplicate vertex id")
    vertex_ids = MapSet.new(vertices, & &1.id)

    raw_edges = require_list!(graph, "edges", file, "#{field}.edges")

    edges =
      raw_edges
      |> Enum.with_index()
      |> Enum.map(fn {e, e_idx} ->
        e_field = "#{field}.edges[#{e_idx}]"
        expect_map!(e, file, e_field)
        check_allowed_keys!(e, ["u", "v", "w", "l", "c", "x"], file, e_field)

        u = require_non_empty_string!(e, "u", file, "#{e_field}.u")
        v = require_non_empty_string!(e, "v", file, "#{e_field}.v")

        if not MapSet.member?(vertex_ids, u) do
          fail!(file, "#{e_field}.u", "edge endpoint '#{u}' is not a declared vertex")
        end

        if not MapSet.member?(vertex_ids, v) do
          fail!(file, "#{e_field}.v", "edge endpoint '#{v}' is not a declared vertex")
        end

        %{
          u: u,
          v: v,
          w: parse_optional_number!(Map.get(e, "w"), file, "#{e_field}.w"),
          l: parse_optional_number!(Map.get(e, "l"), file, "#{e_field}.l"),
          c: parse_optional_number!(Map.get(e, "c"), file, "#{e_field}.c"),
          x: parse_optional_number!(Map.get(e, "x"), file, "#{e_field}.x")
        }
      end)

    %Graph{directed: directed, vertices: vertices, edges: edges}
  end

  defp parse_graph!(_other, file, field, _ready?),
    do: fail!(file, field, "expected a graph mapping")

  # ---------- Code Lab Exercises ----------

  defp load_code_exercises!(code_dir, repo_root, topic_order_map) do
    if File.dir?(code_dir) do
      ex_ymls =
        Path.join([code_dir, "*", "*", "exercise.yml"])
        |> Path.wildcard()
        |> Enum.sort()

      {exercises, files} =
        Enum.reduce(ex_ymls, {[], []}, fn ex_yml_abs, {acc_ex, acc_files} ->
          {ex, ex_files} = load_code_exercise!(ex_yml_abs, repo_root)
          {[ex | acc_ex], Enum.reverse(ex_files) ++ acc_files}
        end)

      ensure_unique!(
        exercises,
        &"#{&1.topic}/#{&1.id}",
        rel_path(code_dir, repo_root),
        "id",
        "duplicate Code Lab exercise"
      )

      sorted =
        Enum.sort_by(exercises, fn ex ->
          {Map.get(topic_order_map, ex.topic, 999_999), ex.topic, ex.order, ex.id}
        end)

      {sorted, files}
    else
      {[], []}
    end
  end

  defp load_code_exercise!(ex_yml_abs, repo_root) do
    folder = Path.dirname(ex_yml_abs)
    folder_name = Path.basename(folder)
    file = rel_path(ex_yml_abs, repo_root)
    data = read_yaml!(ex_yml_abs, file)

    expect_map!(data, file, "<root>")

    allowed = [
      "id",
      "topic",
      "order",
      "level",
      "minutes",
      "title",
      "goal",
      "packages",
      "worked_example",
      "task",
      "function",
      "hints",
      "explore",
      "notebook"
    ]

    check_allowed_keys!(data, allowed, file, "<root>")

    id = require_regex_string!(data, "id", @slug_rx, file, "id")

    if id != folder_name do
      fail!(file, "id", "id '#{id}' must match folder name '#{folder_name}'")
    end

    topic = require_regex_string!(data, "topic", @slug_rx, file, "topic")
    order = require_pos_integer!(data, "order", file, "order")

    level =
      case Map.get(data, "level") do
        "use" ->
          :use

        "complete" ->
          :complete

        "scale" ->
          :scale

        other ->
          fail!(file, "level", "expected 'use', 'complete', or 'scale', got #{inspect(other)}")
      end

    minutes = parse_int_range!(Map.get(data, "minutes"), 5, 90, file, "minutes")
    title = parse_localized!(Map.get(data, "title"), file, "title", true)
    goal = parse_localized!(Map.get(data, "goal"), file, "goal", true)

    packages =
      data
      |> require_list!("packages", file, "packages")
      |> parse_string_list!(file, "packages")

    Enum.each(packages, fn pkg ->
      if pkg not in @allowed_packages do
        fail!(file, "packages", "unsupported Pyodide package '#{pkg}'")
      end
    end)

    we_raw = Map.get(data, "worked_example")
    expect_map!(we_raw, file, "worked_example")

    check_allowed_keys!(
      we_raw,
      ["explanation", "code", "expected_output"],
      file,
      "worked_example"
    )

    we_explanation =
      parse_localized!(Map.get(we_raw, "explanation"), file, "worked_example.explanation", true)

    we_code = require_non_empty_string!(we_raw, "code", file, "worked_example.code")

    we_expected =
      case Map.get(we_raw, "expected_output") do
        nil -> nil
        s when is_binary(s) -> s
        _ -> fail!(file, "worked_example.expected_output", "expected a string")
      end

    task = parse_localized!(Map.get(data, "task"), file, "task", true)

    fn_raw = Map.get(data, "function")
    expect_map!(fn_raw, file, "function")
    check_allowed_keys!(fn_raw, ["name", "signature"], file, "function")
    fn_name = require_non_empty_string!(fn_raw, "name", file, "function.name")
    fn_sig = require_non_empty_string!(fn_raw, "signature", file, "function.signature")

    raw_hints = Map.get(data, "hints") || []

    if is_list(raw_hints) and length(raw_hints) > 3 do
      fail!(file, "hints", "at most 3 hints are allowed per Code Lab exercise")
    end

    hints = parse_localized_list!(raw_hints, file, "hints", true)
    explore = parse_optional_localized!(Map.get(data, "explore"), file, "explore", true)

    notebook =
      case Map.get(data, "notebook") do
        nil ->
          nil

        nb when is_map(nb) ->
          check_allowed_keys!(nb, ["gurobi_variant"], file, "notebook")

          %{
            gurobi_variant:
              parse_optional_bool!(Map.get(nb, "gurobi_variant"), file, "notebook.gurobi_variant") ||
                false
          }

        _ ->
          fail!(file, "notebook", "expected a mapping")
      end

    starter_abs = Path.join(folder, "starter.py")
    solution_abs = Path.join(folder, "solution.py")
    tests_abs = Path.join(folder, "tests.py")

    for {py_abs, py_name} <- [
          {starter_abs, "starter.py"},
          {solution_abs, "solution.py"},
          {tests_abs, "tests.py"}
        ] do
      if not File.exists?(py_abs) do
        fail!(file, py_name, "missing required Python file #{py_name}")
      end
    end

    starter_code = File.read!(starter_abs)
    solution_code = File.read!(solution_abs)
    tests_code = File.read!(tests_abs)

    fn_def_rx = Regex.compile!("^\\s*(?:async\\s+)?def\\s+#{Regex.escape(fn_name)}\\s*\\(", "m")

    if not Regex.match?(fn_def_rx, starter_code) do
      fail!(
        rel_path(starter_abs, repo_root),
        "function.name",
        "function '#{fn_name}' is not defined in starter.py"
      )
    end

    if not Regex.match?(fn_def_rx, solution_code) do
      fail!(
        rel_path(solution_abs, repo_root),
        "function.name",
        "function '#{fn_name}' is not defined in solution.py"
      )
    end

    ex = %CodeExercise{
      id: id,
      topic: topic,
      order: order,
      level: level,
      minutes: minutes,
      title: title,
      goal: goal,
      goal_html: Markdown.localized_to_html(goal),
      packages: packages,
      worked_example: %{
        explanation: we_explanation,
        explanation_html: Markdown.localized_to_html(we_explanation),
        code: we_code,
        expected_output: we_expected
      },
      task: task,
      task_html: Markdown.localized_to_html(task),
      function: %{name: fn_name, signature: fn_sig},
      hints: hints,
      hints_html: Enum.map(hints, &Markdown.localized_to_html/1),
      explore: explore,
      explore_html: Markdown.localized_to_html(explore),
      notebook: notebook,
      starter_code: starter_code,
      solution_code: solution_code,
      tests_code: tests_code
    }

    {ex, [ex_yml_abs, starter_abs, solution_abs, tests_abs]}
  end

  # ---------- Primitive Validators ----------

  defp read_yaml!(abs_path, rel_file) do
    case YamlElixir.read_from_file(abs_path) do
      {:ok, data} ->
        data

      {:error, exc} ->
        fail!(rel_file, "<yaml>", Exception.message(exc))
    end
  end

  defp rel_path(abs_path, repo_root) do
    abs_path
    |> Path.relative_to(repo_root)
    |> String.replace("\\", "/")
  end

  defp expect_map!(val, _file, _field) when is_map(val), do: :ok
  defp expect_map!(_val, file, field), do: fail!(file, field, "expected a mapping")

  defp check_allowed_keys!(map, allowed, file, field) do
    unknown = Map.keys(map) -- allowed

    if unknown != [] do
      fail!(file, field, "unexpected keys #{inspect(unknown)}")
    end
  end

  defp require_list!(map, key, file, field) do
    case Map.get(map, key) do
      list when is_list(list) -> list
      nil -> fail!(file, field, "missing required list '#{key}'")
      _ -> fail!(file, field, "expected a list")
    end
  end

  defp require_non_empty_list!(map, key, file, field) do
    case require_list!(map, key, file, field) do
      [] -> fail!(file, field, "list must not be empty")
      list -> list
    end
  end

  defp require_non_empty_string!(map, key, file, field) do
    case Map.get(map, key) do
      s when is_binary(s) and byte_size(s) > 0 ->
        if String.trim(s) == "" do
          fail!(file, field, "must not be blank")
        else
          s
        end

      nil ->
        fail!(file, field, "missing required field")

      _ ->
        fail!(file, field, "expected a non-empty string")
    end
  end

  defp require_regex_string!(map, key, rx, file, field) do
    s = require_non_empty_string!(map, key, file, field)

    if Regex.match?(rx, s) do
      s
    else
      fail!(file, field, "invalid identifier '#{s}'")
    end
  end

  defp require_pos_integer!(map, key, file, field) do
    case Map.get(map, key) do
      n when is_integer(n) and n >= 1 -> n
      nil -> fail!(file, field, "missing required integer")
      other -> fail!(file, field, "expected a positive integer, got #{inspect(other)}")
    end
  end

  defp parse_int_range!(val, min_v, max_v, _file, _field)
       when is_integer(val) and val >= min_v and val <= max_v,
       do: val

  defp parse_int_range!(nil, min_v, max_v, file, field),
    do: fail!(file, field, "missing required integer (#{min_v}..#{max_v})")

  defp parse_int_range!(other, min_v, max_v, file, field),
    do: fail!(file, field, "expected an integer in #{min_v}..#{max_v}, got #{inspect(other)}")

  defp parse_optional_number!(nil, _file, _field), do: nil
  defp parse_optional_number!(n, _file, _field) when is_number(n), do: n

  defp parse_optional_number!(other, file, field),
    do: fail!(file, field, "expected a number, got #{inspect(other)}")

  defp parse_optional_bool!(nil, _file, _field), do: nil
  defp parse_optional_bool!(b, _file, _field) when is_boolean(b), do: b

  defp parse_optional_bool!(other, file, field),
    do: fail!(file, field, "expected a boolean, got #{inspect(other)}")

  defp parse_status!("ready", _file, _field), do: :ready
  defp parse_status!("coming_soon", _file, _field), do: :coming_soon

  defp parse_status!(other, file, field),
    do: fail!(file, field, "expected 'ready' or 'coming_soon', got #{inspect(other)}")

  defp parse_exercise_type!("formulation", _file, _field), do: :formulation
  defp parse_exercise_type!("trace", _file, _field), do: :trace
  defp parse_exercise_type!("compute", _file, _field), do: :compute
  defp parse_exercise_type!("concept", _file, _field), do: :concept

  defp parse_exercise_type!(other, file, field),
    do: fail!(file, field, "invalid exercise type #{inspect(other)}")

  defp parse_level!(lvl, _file, _field) when lvl in [1, 2, 3], do: lvl

  defp parse_level!(other, file, field),
    do: fail!(file, field, "expected level in 1..3, got #{inspect(other)}")

  defp parse_answer_kind!("number", _file, _field), do: :number
  defp parse_answer_kind!("choice", _file, _field), do: :choice
  defp parse_answer_kind!("multi_choice", _file, _field), do: :multi_choice
  defp parse_answer_kind!("sequence", _file, _field), do: :sequence
  defp parse_answer_kind!("set", _file, _field), do: :set
  defp parse_answer_kind!("table", _file, _field), do: :table
  defp parse_answer_kind!("matrix", _file, _field), do: :matrix
  defp parse_answer_kind!("self_check", _file, _field), do: :self_check

  defp parse_answer_kind!(other, file, field),
    do: fail!(file, field, "invalid answer kind #{inspect(other)}")

  defp parse_generator_part_kind!("number", _file, _field), do: :number
  defp parse_generator_part_kind!("sequence", _file, _field), do: :sequence
  defp parse_generator_part_kind!("set", _file, _field), do: :set
  defp parse_generator_part_kind!("table", _file, _field), do: :table
  defp parse_generator_part_kind!("matrix", _file, _field), do: :matrix

  defp parse_generator_part_kind!(other, file, field),
    do: fail!(file, field, "invalid generator part kind #{inspect(other)}")

  defp parse_column_types!(list, file, field) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn
      {"number", _} -> :number
      {"token", _} -> :token
      {"set", _} -> :set
      {other, idx} -> fail!(file, "#{field}[#{idx}]", "invalid column type #{inspect(other)}")
    end)
  end

  defp parse_column_types!(_other, file, field),
    do: fail!(file, field, "expected a list of column types")

  defp parse_optional_localized!(nil, _file, _field, _require_es?), do: nil

  defp parse_optional_localized!(val, file, field, require_es?),
    do: parse_localized!(val, file, field, require_es?)

  defp parse_localized!(map, file, field, require_es?) when is_map(map) do
    check_allowed_keys!(map, ["en", "es"], file, field)
    en = require_non_empty_string!(map, "en", file, "#{field}.en")

    if not Markdown.dollars_balanced?(en) do
      fail!(file, "#{field}.en", "unbalanced $ math delimiters")
    end

    es =
      case Map.get(map, "es") do
        nil ->
          if require_es? do
            fail!(file, "#{field}.es", "missing required Spanish translation")
          else
            nil
          end

        s when is_binary(s) ->
          if String.trim(s) == "" do
            fail!(file, "#{field}.es", "Spanish translation must not be blank")
          end

          if not Markdown.dollars_balanced?(s) do
            fail!(file, "#{field}.es", "unbalanced $ math delimiters")
          end

          s

        _ ->
          fail!(file, "#{field}.es", "expected a string")
      end

    %{en: en, es: es}
  end

  defp parse_localized!(nil, file, field, _require_es?),
    do: fail!(file, field, "missing required localised text")

  defp parse_localized!(_other, file, field, _require_es?),
    do: fail!(file, field, "expected localised mapping {en: ..., es: ...}")

  defp parse_localized_list!(list, file, field, require_es?) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn {entry, idx} ->
      parse_localized!(entry, file, "#{field}[#{idx}]", require_es?)
    end)
  end

  defp parse_localized_list!(_other, file, field, _require_es?),
    do: fail!(file, field, "expected a list of localised text mappings")

  defp parse_string_list!(list, file, field) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn
      {s, _idx} when is_binary(s) and byte_size(s) > 0 -> s
      {_, idx} -> fail!(file, "#{field}[#{idx}]", "expected a non-empty string")
    end)
  end

  defp parse_string_list!(_other, file, field),
    do: fail!(file, field, "expected a list of strings")

  defp parse_slug_list!(list, file, field) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn
      {s, idx} when is_binary(s) ->
        if Regex.match?(@slug_rx, s) do
          s
        else
          fail!(file, "#{field}[#{idx}]", "invalid topic slug '#{s}'")
        end

      {_, idx} ->
        fail!(file, "#{field}[#{idx}]", "expected a slug string")
    end)
  end

  defp parse_slug_list!(_other, file, field),
    do: fail!(file, field, "expected a list of slugs")

  defp parse_items!(list, parser_fun) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn {item, idx} -> parser_fun.(item, idx) end)
  end

  defp parse_items!(_other, _parser_fun), do: raise(ArgumentError, "expected list")

  defp ensure_unique!(items, key_fn, file, field, label) do
    Enum.reduce(items, MapSet.new(), fn item, seen ->
      k = key_fn.(item)

      if MapSet.member?(seen, k) do
        fail!(file, field, "#{label}: '#{k}'")
      else
        MapSet.put(seen, k)
      end
    end)
  end

  @spec fail!(String.t(), String.t(), String.t()) :: no_return()
  defp fail!(file, field, reason) do
    raise Error, file: file, field: field, reason: reason
  end
end
