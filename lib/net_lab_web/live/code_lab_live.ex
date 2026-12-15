defmodule NetLabWeb.CodeLabLive do
  @moduledoc """
  Interactive Browser-Only Python Code Lab workspace (`/code-lab/:topic/:id`,
  `docs/CODE_LAB.md`, `docs/ROADMAP.md` F5).

  Renders the four mandatory Code Lab blocks in order:
    1. Goal
    2. Worked example with side-by-side explanation (runnable & editable)
    3. Task, signature, graded hints, CodeMirror 6 editor, Run / Test / Stop / Reset /
       Show Solution (two-step confirmation), and Matplotlib PNG / console output
    4. Explore further (optional) + Jupyter notebook `.ipynb` download

  The server NEVER executes user Python code; all execution happens in the browser
  inside a dedicated Pyodide Web Worker (`assets/js/pyodide_worker.js`).
  """
  use NetLabWeb, :live_view

  alias NetLab.{Content, Progress}
  alias NetLab.Content.{CodeExercise, Topic}

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:topic, nil)
      |> assign(:exercise, nil)
      |> assign(:exercise_key, nil)
      |> assign(:hints_revealed, 0)
      |> assign(:confirm_solution?, false)
      |> assign(:solution_revealed?, false)
      |> assign(:last_test_summary, nil)

    {:ok, socket}
  end

  @impl true
  def handle_params(%{"topic" => topic_slug, "id" => ex_id}, _uri, socket) do
    exercise =
      case Content.code_exercise(topic_slug, ex_id) do
        {:ok, %CodeExercise{} = ex} ->
          ex

        :error ->
          raise NetLabWeb.NotFoundError, "Code Lab exercise not found: #{topic_slug}/#{ex_id}"
      end

    topic =
      case Content.topic(topic_slug) do
        {:ok, %Topic{} = t} -> t
        :error -> nil
      end

    key = "#{exercise.topic}/#{exercise.id}"
    same_exercise? = socket.assigns.exercise_key == key

    socket =
      socket
      |> assign(:topic, topic)
      |> assign(:exercise, exercise)
      |> assign(:exercise_key, key)
      |> assign(:page_title, Content.t(exercise.title, socket.assigns.locale))

    socket =
      if same_exercise? do
        socket
      else
        socket
        |> assign(:hints_revealed, 0)
        |> assign(:confirm_solution?, false)
        |> assign(:solution_revealed?, false)
        |> assign(:last_test_summary, nil)
      end

    {:noreply, socket}
  end

  # ==========================================================================
  # Interactive Events
  # ==========================================================================

  @impl true
  def handle_event("reveal_hint", _params, socket) do
    max_hints = min(3, length(socket.assigns.exercise.hints_html))

    if socket.assigns.hints_revealed < max_hints do
      {:noreply, update(socket, :hints_revealed, &(&1 + 1))}
    else
      {:noreply, socket}
    end
  end

  def handle_event("request_solution", _params, socket) do
    {:noreply, assign(socket, :confirm_solution?, true)}
  end

  def handle_event("cancel_solution", _params, socket) do
    {:noreply, assign(socket, :confirm_solution?, false)}
  end

  def handle_event("confirm_solution", _params, socket) do
    key = socket.assigns.exercise_key

    {updated_progress, delta} =
      Progress.record_code_lab_solution_viewed(socket.assigns.progress, key)

    socket =
      socket
      |> assign(:confirm_solution?, false)
      |> assign(:solution_revealed?, true)
      |> assign(:progress, updated_progress)
      |> then(fn s ->
        if connected?(s), do: push_event(s, "progress:save", delta), else: s
      end)

    {:noreply, socket}
  end

  def handle_event("load_solution_into_editor", _params, socket) do
    if socket.assigns.solution_revealed? and connected?(socket) do
      {:noreply,
       push_event(socket, "code_lab:load_solution", %{code: socket.assigns.exercise.solution_code})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("code_lab:test_result", params, socket) when is_map(params) do
    passed? = params["passed"] == true
    passed_count = parse_non_neg_int(params["passed_count"], 0)
    total_count = parse_non_neg_int(params["total_count"], 0)
    duration_ms = parse_non_neg_int(params["duration_ms"], 0)

    key = socket.assigns.exercise_key

    {updated_progress, delta} =
      Progress.record_code_lab(socket.assigns.progress, key, passed?)

    socket =
      socket
      |> assign(:progress, updated_progress)
      |> assign(:last_test_summary, %{
        passed?: passed?,
        passed_count: passed_count,
        total_count: total_count,
        duration_ms: duration_ms
      })
      |> then(fn s ->
        if connected?(s), do: push_event(s, "progress:save", delta), else: s
      end)

    {:noreply, socket}
  end

  # ==========================================================================
  # Helpers
  # ==========================================================================

  defp adjacent_code_exercises(%CodeExercise{topic: topic_slug, id: id}) do
    list = Content.code_exercises(topic_slug)

    case Enum.find_index(list, &(&1.id == id)) do
      nil ->
        {nil, nil}

      idx ->
        prev = if idx > 0, do: Enum.at(list, idx - 1), else: nil
        next = Enum.at(list, idx + 1)
        {prev, next}
    end
  end

  defp level_label(:use), do: gettext("Use library")
  defp level_label(:complete), do: gettext("Implement")
  defp level_label(:scale), do: gettext("Scale & compare")
  defp level_label(other), do: to_string(other)

  defp hint_stage_label(1), do: gettext("Hint 1 · Understand")
  defp hint_stage_label(2), do: gettext("Hint 2 · Structure")
  defp hint_stage_label(_), do: gettext("Hint 3 · Nudge")

  defp build_hook_payload(%CodeExercise{} = ex) do
    %{
      exercise_key: "#{ex.topic}/#{ex.id}",
      packages: ex.packages,
      example_code: ex.worked_example.code,
      starter_code: ex.starter_code,
      tests_code: ex.tests_code,
      labels: %{
        ready: gettext("Ready"),
        starting: gettext("Starting Python runtime…"),
        loading_runtime: gettext("Loading Pyodide from CDN (first visit)…"),
        loading_packages: gettext("Loading packages:"),
        running: gettext("Running Python…"),
        running_tests: gettext("Running test suite…"),
        restarted: gettext("Worker restarted"),
        all_tests_passed: gettext("All tests passed"),
        some_tests_failed: gettext("Tests failed"),
        finished_no_output: gettext("Completed with no console output."),
        draft_saved: gettext("Draft saved in browser"),
        draft_reset: gettext("Reset to starter code"),
        stopped_by_user: gettext("Execution stopped by user. Python worker restarted."),
        worker_error: gettext("Python worker error"),
        figure_alt: gettext("Matplotlib figure"),
        example_editor_label: gettext("Worked example Python editor"),
        task_editor_label: gettext("Task Python editor"),
        load_timeout:
          gettext("Loading Pyodide took too long. Check your connection and try again."),
        timeout_message:
          gettext(
            "Time limit exceeded (20 s). Execution was stopped and the Python worker was restarted."
          )
      }
    }
  end

  defp parse_non_neg_int(n, _fb) when is_integer(n) and n >= 0, do: n

  defp parse_non_neg_int(s, fb) when is_binary(s) do
    case Integer.parse(String.trim(s)) do
      {n, ""} when n >= 0 -> n
      _ -> fb
    end
  end

  defp parse_non_neg_int(_, fb), do: fb

  # ==========================================================================
  # Render
  # ==========================================================================

  @impl true
  def render(assigns) do
    ex = assigns.exercise
    progress_entry = get_in(assigns.progress, ["code_lab", assigns.exercise_key])
    passed? = is_map(progress_entry) and progress_entry["passed"] == true
    {prev_ex, next_ex} = adjacent_code_exercises(ex)
    total_hints = min(3, length(ex.hints_html))
    notebook_href = Content.notebook_path(ex, assigns.locale)
    payload_json = ex |> build_hook_payload() |> Jason.encode!()

    assigns =
      assigns
      |> assign(:passed?, passed?)
      |> assign(:prev_ex, prev_ex)
      |> assign(:next_ex, next_ex)
      |> assign(:total_hints, total_hints)
      |> assign(:notebook_href, notebook_href)
      |> assign(:payload_json, payload_json)

    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div
        id={"code-lab-workspace-#{@exercise.topic}-#{@exercise.id}"}
        phx-hook="CodeLab"
        data-payload={@payload_json}
        class="space-y-8"
      >
        <!-- Breadcrumb & Quick Links -->
        <div class="flex flex-wrap items-center justify-between gap-3">
          <nav
            aria-label={gettext("Breadcrumb")}
            class="flex flex-wrap items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400"
          >
            <.link
              navigate={~p"/code-lab?lang=#{@locale}"}
              class="font-medium hover:text-teal-700 dark:hover:text-teal-300"
            >
              {gettext("Code Lab")}
            </.link>
            <span aria-hidden="true">/</span>
            <.link
              :if={@topic}
              navigate={~p"/topics/#{@topic.slug}/essentials?lang=#{@locale}"}
              class="font-medium hover:text-teal-700 dark:hover:text-teal-300"
            >
              <.localized field={@topic.title} locale={@locale} />
            </.link>
          </nav>

          <div class="flex flex-wrap items-center gap-2">
            <a
              id="btn-download-notebook"
              href={@notebook_href}
              download
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              <.icon
                name="hero-arrow-down-tray-micro"
                class="size-3.5 text-teal-600 dark:text-teal-400"
              />
              <span>{gettext("Download notebook (.ipynb)")}</span>
            </a>
            <.link
              :if={@topic}
              navigate={~p"/topics/#{@topic.slug}/essentials?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300"
            >
              <.icon name="hero-book-open-micro" class="size-3.5 text-teal-600 dark:text-teal-400" />
              <span>{gettext("Theory & essentials")}</span>
            </.link>
          </div>
        </div>

        <!-- Block 1: Header & Goal -->
        <section
          id="code-lab-goal"
          class="space-y-4 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
        >
          <div class="flex flex-wrap items-start justify-between gap-4 border-b border-slate-100 pb-5 dark:border-slate-800">
            <div class="space-y-2.5">
              <div class="flex flex-wrap items-center gap-2">
                <span class="rounded-full bg-indigo-50 px-2.5 py-0.5 text-xs font-semibold text-indigo-800 dark:bg-indigo-950/70 dark:text-indigo-300">
                  {level_label(@exercise.level)}
                </span>
                <.minutes_badge minutes={@exercise.minutes} />
                <span
                  :for={pkg <- @exercise.packages}
                  class="nol-mono rounded bg-slate-100 px-2 py-0.5 text-xs font-semibold text-slate-700 dark:bg-slate-800 dark:text-slate-300"
                >
                  {pkg}
                </span>
                <span
                  :if={@passed?}
                  id="code-lab-passed-badge"
                  class="inline-flex items-center gap-1 rounded-full bg-emerald-50 px-2.5 py-0.5 text-xs font-semibold text-emerald-800 ring-1 ring-emerald-600/20 ring-inset dark:bg-emerald-950/70 dark:text-emerald-300"
                >
                  <.icon name="hero-check-circle-micro" class="size-3.5" />
                  <span>{gettext("Passed")}</span>
                </span>
              </div>

              <h1 class="text-xl font-bold tracking-tight text-slate-900 sm:text-2xl dark:text-white">
                <.localized field={@exercise.title} locale={@locale} />
              </h1>
            </div>

            <div class="inline-flex items-center gap-2 rounded-lg border border-slate-200 bg-slate-50 px-3 py-1.5 text-xs dark:border-slate-800 dark:bg-slate-950/50">
              <span class="size-2 rounded-full bg-teal-600 dark:bg-teal-400" aria-hidden="true" />
              <span class="font-semibold text-slate-600 dark:text-slate-400">Python:</span>
              <span
                id="code-lab-worker-status"
                data-code-lab-worker-status
                phx-update="ignore"
                class="font-medium text-slate-800 dark:text-slate-200"
              >
                {gettext("Ready")}
              </span>
            </div>
          </div>

          <div class="space-y-1.5">
            <h2 class="text-xs font-bold tracking-wider text-teal-700 uppercase dark:text-teal-400">
              {gettext("1. Goal")}
            </h2>
            <.md
              id={"code-goal-md-#{@exercise.id}"}
              content={@exercise.goal_html}
              locale={@locale}
              compact={false}
            />
          </div>
        </section>

        <!-- Block 2: Worked Example with Side-by-Side Explanation -->
        <section
          id="code-lab-worked-example"
          class="space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
        >
          <div class="flex flex-wrap items-baseline justify-between gap-2 border-b border-slate-100 pb-4 dark:border-slate-800">
            <div>
              <p class="text-xs font-bold tracking-wider text-teal-700 uppercase dark:text-teal-400">
                {gettext("2. Worked example")}
              </p>
              <h2 class="mt-0.5 text-lg font-bold text-slate-900 dark:text-white">
                {gettext("Read the explanation, then run or modify the example")}
              </h2>
            </div>
          </div>

          <div class="grid gap-6 lg:grid-cols-2 lg:items-start">
            <!-- Explanation -->
            <div class="space-y-4">
              <.md
                id={"code-example-expl-#{@exercise.id}"}
                content={@exercise.worked_example.explanation_html}
                locale={@locale}
                compact={true}
              />

              <details
                :if={@exercise.worked_example.expected_output}
                class="rounded-xl border border-slate-200 bg-slate-50/70 p-3.5 dark:border-slate-800 dark:bg-slate-950/40"
              >
                <summary class="cursor-pointer text-xs font-semibold text-slate-700 dark:text-slate-300">
                  {gettext("Expected output of the unmodified example")}
                </summary>
                <pre class="nol-mono mt-2.5 overflow-x-auto whitespace-pre-wrap rounded-lg bg-slate-950 p-3 text-xs text-slate-100">{@exercise.worked_example.expected_output}</pre>
              </details>
            </div>

            <!-- Runnable Worked Example Editor -->
            <div class="space-y-3">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <span class="nol-mono text-xs font-semibold text-slate-600 dark:text-slate-400">
                  example.py
                </span>
                <div class="flex flex-wrap items-center gap-2">
                  <button
                    id="btn-run-example"
                    type="button"
                    data-code-lab-action="run-example"
                    data-code-lab-run-btn
                    class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3 py-1.5 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 disabled:opacity-50 dark:bg-teal-600 dark:hover:bg-teal-500"
                  >
                    <.icon name="hero-play-micro" class="size-3.5" />
                    <span>{gettext("Run example")}</span>
                  </button>
                  <button
                    id="btn-example-stop"
                    type="button"
                    data-code-lab-action="stop"
                    data-code-lab-stop-btn
                    class="hidden inline-flex items-center gap-1.5 rounded-lg bg-rose-600 px-3 py-1.5 text-xs font-semibold text-white shadow-2xs transition hover:bg-rose-700"
                  >
                    <.icon name="hero-stop-micro" class="size-3.5" />
                    <span>{gettext("Stop")}</span>
                  </button>
                  <button
                    id="btn-reset-example"
                    type="button"
                    data-code-lab-action="reset-example"
                    class="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-semibold text-slate-700 hover:border-teal-500 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
                  >
                    {gettext("Reset")}
                  </button>
                </div>
              </div>

              <div
                id={"example-editor-#{@exercise.id}"}
                data-code-lab-example-editor
                phx-update="ignore"
                class="overflow-hidden rounded-xl border border-slate-300 dark:border-slate-700"
              >
                <pre class="nol-mono overflow-x-auto p-3 text-xs text-slate-800 dark:text-slate-200">{@exercise.worked_example.code}</pre>
              </div>

              <div
                id={"example-output-#{@exercise.id}"}
                data-code-lab-example-output
                phx-update="ignore"
                aria-live="polite"
                class="min-h-[2.5rem] rounded-xl border border-slate-200 bg-slate-50/70 p-3 dark:border-slate-800 dark:bg-slate-950/40"
              >
                <p class="text-xs text-slate-500 dark:text-slate-400">
                  {gettext("Click «Run example» (or press Ctrl+Enter) to execute in your browser.")}
                </p>
              </div>
            </div>
          </div>
        </section>

        <!-- Block 3: Task, Graded Hints, CodeMirror Editor & Test Runner -->
        <section
          id="code-lab-task"
          class="space-y-6 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
        >
          <div class="flex flex-wrap items-start justify-between gap-4 border-b border-slate-100 pb-4 dark:border-slate-800">
            <div class="space-y-1">
              <p class="text-xs font-bold tracking-wider text-teal-700 uppercase dark:text-teal-400">
                {gettext("3. Your task")}
              </p>
              <code class="nol-mono inline-block rounded-lg bg-slate-100 px-2.5 py-1 text-xs font-semibold text-slate-900 sm:text-sm dark:bg-slate-800 dark:text-slate-100">
                {@exercise.function.signature}
              </code>
            </div>

            <button
              :if={@hints_revealed < @total_hints}
              id="code-hint-btn"
              type="button"
              phx-click="reveal_hint"
              class="inline-flex shrink-0 items-center gap-1 rounded-lg border border-amber-300 bg-amber-50 px-3 py-1.5 text-xs font-semibold text-amber-900 transition hover:bg-amber-100 dark:border-amber-700/70 dark:bg-amber-950/50 dark:text-amber-200"
            >
              <.icon name="hero-light-bulb-micro" class="size-3.5" />
              <span>
                {gettext("Show hint (%{used}/%{total})",
                  used: @hints_revealed,
                  total: @total_hints
                )}
              </span>
            </button>
          </div>

          <.md
            id={"code-task-md-#{@exercise.id}"}
            content={@exercise.task_html}
            locale={@locale}
            compact={false}
          />

          <!-- Revealed Graded Hints -->
          <div :if={@hints_revealed > 0} id="code-hints-box" class="space-y-2">
            <%= for {hint_html, h_idx} <- @exercise.hints_html |> Enum.take(@hints_revealed) |> Enum.with_index(1) do %>
              <div class="rounded-lg border border-amber-200 bg-amber-50/70 px-4 py-2.5 text-sm dark:border-amber-800/60 dark:bg-amber-950/30">
                <p class="text-[11px] font-bold tracking-wide text-amber-800 uppercase dark:text-amber-300">
                  {hint_stage_label(h_idx)}
                </p>
                <.md
                  id={"code-hint-md-#{@exercise.id}-#{h_idx}"}
                  content={hint_html}
                  locale={@locale}
                  compact={true}
                  class="mt-1 text-amber-950 dark:text-amber-100"
                />
              </div>
            <% end %>
          </div>

          <!-- Editor Toolbar -->
          <div class="space-y-3">
            <div class="flex flex-wrap items-center justify-between gap-3">
              <div class="flex items-center gap-2.5">
                <span class="nol-mono text-xs font-semibold text-slate-700 dark:text-slate-300">
                  submission.py
                </span>
                <span
                  id={"draft-status-#{@exercise.id}"}
                  data-code-lab-draft-status
                  phx-update="ignore"
                  class="text-[11px] text-slate-500 dark:text-slate-400"
                >
                  {gettext("Saved automatically in localStorage")}
                </span>
              </div>

              <div class="flex flex-wrap items-center gap-2">
                <button
                  id="btn-code-run"
                  type="button"
                  data-code-lab-action="run-task"
                  data-code-lab-run-btn
                  class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-800 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 disabled:opacity-50 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
                >
                  <.icon name="hero-play-micro" class="size-3.5" />
                  <span>{gettext("Run")}</span>
                </button>

                <button
                  id="btn-code-test"
                  type="button"
                  data-code-lab-action="run-tests"
                  data-code-lab-run-btn
                  class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-1.5 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 disabled:opacity-50 dark:bg-teal-600 dark:hover:bg-teal-500"
                >
                  <.icon name="hero-beaker-micro" class="size-3.5" />
                  <span>{gettext("Run tests")}</span>
                </button>

                <button
                  id="btn-code-stop"
                  type="button"
                  data-code-lab-action="stop"
                  data-code-lab-stop-btn
                  class="hidden inline-flex items-center gap-1.5 rounded-lg bg-rose-600 px-3 py-1.5 text-xs font-semibold text-white shadow-2xs transition hover:bg-rose-700"
                >
                  <.icon name="hero-stop-micro" class="size-3.5" />
                  <span>{gettext("Stop")}</span>
                </button>

                <button
                  id="btn-code-reset"
                  type="button"
                  data-code-lab-action="reset-task"
                  class="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-semibold text-slate-700 hover:border-rose-400 hover:text-rose-700 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300"
                >
                  {gettext("Reset to starter")}
                </button>

                <button
                  :if={not @solution_revealed? and not @confirm_solution?}
                  id="btn-request-solution"
                  type="button"
                  phx-click="request_solution"
                  class="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-semibold text-slate-700 hover:border-amber-500 hover:text-amber-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300"
                >
                  {gettext("Show solution")}
                </button>
              </div>
            </div>

            <!-- Show Solution Confirmation Panel -->
            <div
              :if={@confirm_solution?}
              id="solution-confirm-panel"
              class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-300 bg-amber-50/90 px-4 py-3 dark:border-amber-800 dark:bg-amber-950/45"
            >
              <p class="text-xs font-semibold text-amber-950 dark:text-amber-100">
                {gettext(
                  "Reveal the reference solution? Viewing the solution is recorded in your progress."
                )}
              </p>
              <div class="flex flex-wrap items-center gap-2">
                <button
                  id="btn-confirm-solution"
                  type="button"
                  phx-click="confirm_solution"
                  class="rounded-lg bg-amber-700 px-3 py-1.5 text-xs font-semibold text-white hover:bg-amber-800"
                >
                  {gettext("Yes, show solution")}
                </button>
                <button
                  id="btn-cancel-solution"
                  type="button"
                  phx-click="cancel_solution"
                  class="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
                >
                  {gettext("Cancel")}
                </button>
              </div>
            </div>

            <!-- CodeMirror 6 Task Editor -->
            <div
              id={"task-editor-#{@exercise.id}"}
              data-code-lab-task-editor
              phx-update="ignore"
              class="overflow-hidden rounded-xl border border-slate-300 dark:border-slate-700"
            >
              <pre class="nol-mono overflow-x-auto p-3 text-xs text-slate-800 dark:text-slate-200">{@exercise.starter_code}</pre>
            </div>

            <!-- Output & Test Results -->
            <div class="space-y-2">
              <div class="flex items-center justify-between text-xs">
                <span class="font-semibold text-slate-600 dark:text-slate-400">
                  {gettext("Console output & tests (20 s time limit)")}
                </span>
                <span
                  :if={@last_test_summary}
                  id="code-lab-last-test-badge"
                  class={[
                    "nol-mono rounded-full px-2 py-0.5 text-[11px] font-semibold",
                    if(@last_test_summary.passed?,
                      do:
                        "bg-emerald-50 text-emerald-800 dark:bg-emerald-950/70 dark:text-emerald-300",
                      else: "bg-rose-50 text-rose-800 dark:bg-rose-950/70 dark:text-rose-300"
                    )
                  ]}
                >
                  {@last_test_summary.passed_count} / {@last_test_summary.total_count}
                </span>
              </div>

              <div
                id={"task-output-#{@exercise.id}"}
                data-code-lab-task-output
                phx-update="ignore"
                aria-live="polite"
                class="min-h-[3.5rem] rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40"
              >
                <p class="text-xs text-slate-500 dark:text-slate-400">
                  {gettext(
                    "Press Run (Ctrl+Enter) to execute your script, or Run tests (Ctrl+Shift+Enter) to verify against tests.py."
                  )}
                </p>
              </div>
            </div>

            <!-- Reference Solution (Only Rendered After Confirmation) -->
            <div
              :if={@solution_revealed?}
              id="code-solution-panel"
              class="space-y-3 rounded-xl border border-teal-200 bg-teal-50/40 p-4 dark:border-teal-800/70 dark:bg-teal-950/25"
            >
              <div class="flex flex-wrap items-center justify-between gap-2">
                <h3 class="text-xs font-bold tracking-wider text-teal-800 uppercase dark:text-teal-300">
                  {gettext("Reference solution (solution.py)")}
                </h3>
                <button
                  id="btn-load-solution"
                  type="button"
                  phx-click="load_solution_into_editor"
                  class="inline-flex items-center gap-1 rounded-lg border border-teal-400 bg-white px-2.5 py-1 text-xs font-semibold text-teal-800 hover:bg-teal-50 dark:border-teal-700 dark:bg-slate-900 dark:text-teal-300"
                >
                  {gettext("Load into editor")}
                </button>
              </div>
              <pre class="nol-mono overflow-x-auto rounded-lg bg-slate-950 p-3.5 text-xs leading-relaxed text-slate-100">{@exercise.solution_code}</pre>
            </div>
          </div>
        </section>

        <!-- Block 4: Explore Further (Optional) -->
        <section
          :if={@exercise.explore_html || (@exercise.notebook && @exercise.notebook.gurobi_variant)}
          id="code-lab-explore"
          class="space-y-3 rounded-2xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/60 p-6 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/30"
        >
          <h2 class="text-xs font-bold tracking-wider text-indigo-900 uppercase dark:text-indigo-300">
            {gettext("4. Explore further")}
          </h2>
          <.md
            :if={@exercise.explore_html}
            id={"code-explore-md-#{@exercise.id}"}
            content={@exercise.explore_html}
            locale={@locale}
            compact={false}
            class="text-indigo-950 dark:text-indigo-100"
          />
          <p
            :if={@exercise.notebook && @exercise.notebook.gurobi_variant}
            class="text-xs font-medium text-indigo-900 dark:text-indigo-200"
          >
            {gettext(
              "The downloadable Jupyter notebook for this exercise also includes an optional Gurobi (gurobipy) cell for running locally."
            )}
          </p>
        </section>

        <!-- Footer Navigation -->
        <nav
          aria-label={gettext("Adjacent Code Lab exercises")}
          class="flex flex-wrap items-center justify-between gap-4 border-t border-slate-200 pt-6 dark:border-slate-800"
        >
          <div>
            <.link
              :if={@prev_ex}
              navigate={~p"/code-lab/#{@prev_ex.topic}/#{@prev_ex.id}?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-700 hover:text-teal-700 dark:text-slate-300 dark:hover:text-teal-300"
            >
              <.icon name="hero-chevron-left-micro" class="size-4" />
              <span><.localized field={@prev_ex.title} locale={@locale} /></span>
            </.link>
          </div>
          <div>
            <.link
              :if={@next_ex}
              navigate={~p"/code-lab/#{@next_ex.topic}/#{@next_ex.id}?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-700 hover:text-teal-700 dark:text-slate-300 dark:hover:text-teal-300"
            >
              <span><.localized field={@next_ex.title} locale={@locale} /></span>
              <.icon name="hero-chevron-right-micro" class="size-4" />
            </.link>
          </div>
        </nav>
      </div>
    </Layouts.app>
    """
  end
end
