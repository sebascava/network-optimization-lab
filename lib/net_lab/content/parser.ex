defmodule NetLab.Content.Parser do
  @moduledoc """
  Parses and validates `content/` YAML and Markdown files into `NetLab.Content.*` structs.
  Raises `NetLab.Content.Error` naming the exact file and field on any invalid input.
  """

  import NetLab.Content.Parser.{CodeExercises, Exercises, Instances, Primitives}

  alias NetLab.Content.{
    Algorithm,
    CodeExercise,
    Flashcard,
    Markdown,
    NotationItem,
    Topic,
    TopicEntry,
    WorkedExample
  }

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

        slug = require_regex_string!(item, "slug", slug_rx(), file, "#{field}.slug")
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

    slug = require_regex_string!(data, "slug", slug_rx(), file, "slug")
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

    id = require_regex_string!(item, "id", id_rx(), file, "#{field}.id")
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

    id = require_regex_string!(item, "id", id_rx(), file, "#{field}.id")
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

    id = require_regex_string!(item, "id", id_rx(), file, "#{field}.id")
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

  defp parse_flashcard!(item, file, idx, ready?) do
    field = "flashcards[#{idx}]"
    expect_map!(item, file, field)
    check_allowed_keys!(item, ["id", "front", "back"], file, field)

    id = require_regex_string!(item, "id", id_rx(), file, "#{field}.id")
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
end
