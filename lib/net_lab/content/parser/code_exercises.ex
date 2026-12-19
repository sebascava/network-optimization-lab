defmodule NetLab.Content.Parser.CodeExercises do
  @moduledoc """
  Loads and validates `content/code/<topic>/<exercise>/` Code Lab definitions
  (`exercise.yml`, `starter.py`, `solution.py`, `tests.py`).
  """

  import NetLab.Content.Parser.Primitives

  alias NetLab.Content.{CodeExercise, Markdown}

  @allowed_packages ~w(networkx numpy scipy matplotlib)

  # ---------- Code Lab Exercises ----------

  def load_code_exercises!(code_dir, repo_root, topic_order_map) do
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

    id = require_regex_string!(data, "id", slug_rx(), file, "id")

    if id != folder_name do
      fail!(file, "id", "id '#{id}' must match folder name '#{folder_name}'")
    end

    topic = require_regex_string!(data, "topic", slug_rx(), file, "topic")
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
end
