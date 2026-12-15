defmodule NetLabWeb.PracticeLive do
  @moduledoc """
  Interactive practice screen for solving a single problem:
    * `:static` — `/topics/:slug/practice/:exercise_id`
    * `:generated` — `/topics/:slug/practice/gen/:generator_id?seed=...`

  Features:
    * Header with topic breadcrumb, level, expected time, problem type, stopwatch,
      one-click theory access, and (for generated problems) seed badge + "New instance"
    * Instance visualization (`graph_svg` or `matrix` / `data_table`) and tie-breaking rules
    * Multi-part checking (`NetLab.Checking`) across all 8 answer kinds, up to 3 graded
      hints per part (usage recorded), first-wrong row/cell feedback, and two-layer solutions
    * Mandatory "Why?" reasoning prompt with free-text box, model answer, and self-assessment
  """
  use NetLabWeb, :live_view

  alias NetLab.{Checking, Content, Generators, Progress}
  alias NetLab.Content.{Exercise, GeneratorSpec, Part, Topic}

  @default_seed 1
  @max_table_rows 30

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:topic, nil)
      |> assign(:mode, :static)
      |> assign(:exercise, nil)
      |> assign(:generator_spec, nil)
      |> assign(:seed, @default_seed)
      |> assign(:next_seed, Generators.next_seed(@default_seed))
      |> assign(:exercise_key, nil)
      |> assign(:part_states, %{})
      |> assign(:why_state, %{text: "", revealed?: false, rating: nil})
      |> assign(:elapsed_seconds, 0)
      |> assign(:total_hints_used, 0)
      |> assign(:attempt_recorded?, false)
      |> assign(:gen_solved_recorded?, false)
      |> assign(:synced_seconds, 0)

    {:ok, socket}
  end

  @impl true
  def handle_params(%{"slug" => slug} = params, _uri, socket) do
    topic =
      case Content.topic(slug) do
        {:ok, %Topic{} = t} -> t
        :error -> raise NetLabWeb.NotFoundError, "Topic not found: #{slug}"
      end

    case socket.assigns.live_action do
      :static ->
        ex_id = Map.get(params, "exercise_id", "")

        exercise =
          case Content.exercise(slug, ex_id) do
            {:ok, %Exercise{} = ex} -> ex
            :error -> raise NetLabWeb.NotFoundError, "Exercise not found: #{ex_id}"
          end

        key = "static:#{topic.slug}:#{exercise.id}"

        socket =
          socket
          |> assign(:topic, topic)
          |> assign(:mode, :static)
          |> assign(:generator_spec, nil)
          |> assign(:exercise, exercise)
          |> assign(:page_title, Content.t(exercise.title, socket.assigns.locale))
          |> maybe_init_exercise_state(key, exercise)

        {:noreply, socket}

      :generated ->
        gen_id = Map.get(params, "generator_id", "")

        spec =
          case Content.generator(slug, gen_id) do
            {:ok, %GeneratorSpec{} = g} -> g
            :error -> raise NetLabWeb.NotFoundError, "Generator not found: #{gen_id}"
          end

        seed = Generators.parse_seed(params["seed"], @default_seed)
        next_seed = Generators.next_seed(seed)
        key = "gen:#{topic.slug}:#{spec.id}:#{seed}"

        exercise =
          if socket.assigns.exercise_key == key and not is_nil(socket.assigns.exercise) do
            socket.assigns.exercise
          else
            Generators.generate(spec, seed)
          end

        socket =
          socket
          |> assign(:topic, topic)
          |> assign(:mode, :generated)
          |> assign(:generator_spec, spec)
          |> assign(:seed, seed)
          |> assign(:next_seed, next_seed)
          |> assign(:exercise, exercise)
          |> assign(:page_title, Content.t(spec.title, socket.assigns.locale))
          |> maybe_init_exercise_state(key, exercise)

        {:noreply, socket}
    end
  end

  defp maybe_init_exercise_state(socket, key, %Exercise{} = exercise) do
    if socket.assigns.exercise_key == key do
      socket
    else
      part_states =
        Map.new(exercise.parts, fn %Part{} = part ->
          {part.id, initial_part_state(part)}
        end)

      socket
      |> assign(:exercise_key, key)
      |> assign(:part_states, part_states)
      |> assign(:why_state, %{text: "", revealed?: false, rating: nil})
      |> assign(:elapsed_seconds, 0)
      |> assign(:total_hints_used, 0)
      |> assign(:attempt_recorded?, false)
      |> assign(:gen_solved_recorded?, false)
      |> assign(:synced_seconds, 0)
    end
  end

  defp initial_part_state(%Part{answer: answer}) do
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

  # ==========================================================================
  # Interactive Events
  # ==========================================================================

  @impl true
  def handle_event("part_change", %{"part_id" => part_id} = params, socket) do
    socket = sync_elapsed_seconds(socket, params)

    case find_part(socket.assigns.exercise, part_id) do
      nil ->
        {:noreply, socket}

      %Part{} = part ->
        current = Map.fetch!(socket.assigns.part_states, part.id)
        updated = apply_part_params(part, current, params)

        updated =
          if part.answer.kind == :self_check and updated.revealed? do
            res = Checking.check(part.answer, %{checked: MapSet.to_list(updated.rubric_checked)})
            %{updated | result: res}
          else
            updated
          end

        socket = put_part_state(socket, part.id, updated)

        socket =
          if part.answer.kind == :self_check and updated.revealed? do
            sync_practice_progress(socket)
          else
            socket
          end

        {:noreply, socket}
    end
  end

  def handle_event("part_check", %{"part_id" => part_id} = params, socket) do
    socket = sync_elapsed_seconds(socket, params)

    case find_part(socket.assigns.exercise, part_id) do
      nil ->
        {:noreply, socket}

      %Part{} = part ->
        current = Map.fetch!(socket.assigns.part_states, part.id)
        updated = apply_part_params(part, current, params)

        checked_state =
          case part.answer.kind do
            :self_check ->
              if not updated.revealed? do
                res = Checking.check(part.answer, nil)

                %{
                  updated
                  | revealed?: true,
                    result: res,
                    solution_unlocked?: true,
                    attempts: updated.attempts + 1
                }
              else
                res =
                  Checking.check(part.answer, %{
                    checked: MapSet.to_list(updated.rubric_checked)
                  })

                %{
                  updated
                  | result: res,
                    solution_unlocked?: true,
                    attempts: updated.attempts + 1
                }
              end

            kind when kind in [:table, :matrix] ->
              res = Checking.check(part.answer, updated.rows)

              %{
                updated
                | result: res,
                  solution_unlocked?: true,
                  attempts: updated.attempts + 1
              }

            :multi_choice ->
              res = Checking.check(part.answer, MapSet.to_list(updated.value))

              %{
                updated
                | result: res,
                  solution_unlocked?: true,
                  attempts: updated.attempts + 1
              }

            _scalar ->
              res = Checking.check(part.answer, updated.value)

              %{
                updated
                | result: res,
                  solution_unlocked?: true,
                  attempts: updated.attempts + 1
              }
          end

        socket =
          socket
          |> put_part_state(part.id, checked_state)
          |> sync_practice_progress()

        {:noreply, socket}
    end
  end

  def handle_event("reveal_hint", %{"part" => part_id}, socket) do
    case find_part(socket.assigns.exercise, part_id) do
      nil ->
        {:noreply, socket}

      %Part{} = part ->
        max_hints = min(3, length(part.hints_html))
        current = Map.fetch!(socket.assigns.part_states, part.id)

        if current.hints_revealed < max_hints do
          updated = %{current | hints_revealed: current.hints_revealed + 1}

          socket =
            socket
            |> put_part_state(part.id, updated)
            |> update(:total_hints_used, &(&1 + 1))

          socket =
            if socket.assigns.mode == :static and socket.assigns.attempt_recorded? do
              sync_practice_progress(socket)
            else
              socket
            end

          {:noreply, socket}
        else
          {:noreply, socket}
        end
    end
  end

  def handle_event("table_add_row", %{"part" => part_id}, socket) do
    {:noreply, add_table_rows(socket, part_id, 1)}
  end

  def handle_event("table_add_3_rows", %{"part" => part_id}, socket) do
    {:noreply, add_table_rows(socket, part_id, 3)}
  end

  def handle_event("table_remove_row", %{"part" => part_id}, socket) do
    case find_part(socket.assigns.exercise, part_id) do
      %Part{answer: %{kind: :table}} ->
        current = Map.fetch!(socket.assigns.part_states, part_id)

        if length(current.rows) > 1 do
          updated = %{current | rows: Enum.drop(current.rows, -1), result: nil}
          {:noreply, put_part_state(socket, part_id, updated)}
        else
          {:noreply, socket}
        end

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("table_delete_row", %{"part" => part_id, "row" => row_str}, socket) do
    with %Part{answer: %{kind: :table}} <- find_part(socket.assigns.exercise, part_id),
         {r_idx, ""} <- Integer.parse(row_str) do
      current = Map.fetch!(socket.assigns.part_states, part_id)

      if length(current.rows) > 1 and r_idx >= 0 and r_idx < length(current.rows) do
        updated = %{current | rows: List.delete_at(current.rows, r_idx), result: nil}
        {:noreply, put_part_state(socket, part_id, updated)}
      else
        {:noreply, socket}
      end
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("why_change", params, socket) do
    socket = sync_elapsed_seconds(socket, params)
    text = Map.get(params, "why_text", "")
    {:noreply, assign(socket, :why_state, %{socket.assigns.why_state | text: text})}
  end

  def handle_event("why_reveal", params, socket) do
    socket = sync_elapsed_seconds(socket, params)
    text = Map.get(params, "why_text", socket.assigns.why_state.text)

    {:noreply,
     assign(socket, :why_state, %{socket.assigns.why_state | text: text, revealed?: true})}
  end

  def handle_event("why_assess", %{"rating" => rating}, socket)
      when rating in ["correct", "partly", "wrong"] do
    socket =
      socket
      |> assign(:why_state, %{
        socket.assigns.why_state
        | revealed?: true,
          rating: rating
      })
      |> sync_practice_progress()

    {:noreply, socket}
  end

  def handle_event(_other, _params, socket), do: {:noreply, socket}

  # ==========================================================================
  # Form Param Extraction Helpers
  # ==========================================================================

  defp add_table_rows(socket, part_id, count) do
    case find_part(socket.assigns.exercise, part_id) do
      %Part{answer: %{kind: :table, columns: cols}} ->
        current = Map.fetch!(socket.assigns.part_states, part_id)
        col_count = length(cols || [])
        can_add = max(0, min(count, @max_table_rows - length(current.rows)))

        if can_add > 0 do
          extra = List.duplicate(List.duplicate("", col_count), can_add)
          updated = %{current | rows: current.rows ++ extra, result: nil}
          put_part_state(socket, part_id, updated)
        else
          socket
        end

      _ ->
        socket
    end
  end

  defp apply_part_params(%Part{answer: %{kind: kind}} = part, state, params) do
    case kind do
      k when k in [:number, :sequence, :set] ->
        %{state | value: Map.get(params, "value", state.value)}

      :choice ->
        %{state | value: Map.get(params, "value", state.value)}

      :multi_choice ->
        if Map.has_key?(params, "multi_present") do
          raw_map = Map.get(params, "values", %{})

          selected =
            Enum.reduce(raw_map, MapSet.new(), fn {k, v}, acc ->
              if v in ["true", true, "on", "1"], do: MapSet.put(acc, k), else: acc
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
        notes = Map.get(params, "notes", state.notes)

        checked =
          if Map.has_key?(params, "rubric_present") do
            raw_rub = Map.get(params, "rubric", %{})

            Enum.reduce(raw_rub, MapSet.new(), fn {k, v}, acc ->
              with true <- v in ["true", true, "on", "1"],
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
        r_map = Map.get(grid_map, Integer.to_string(r), %{})
        fb_row = Enum.at(fallback_rows, r, [])

        for c <- 0..(col_count - 1) do
          Map.get(r_map, Integer.to_string(c), Enum.at(fb_row, c, ""))
        end
      end
    end
  end

  defp sync_elapsed_seconds(socket, params) do
    case Map.get(params, "elapsed_seconds") do
      s when is_binary(s) ->
        case Integer.parse(s) do
          {n, ""} when n >= 0 -> assign(socket, :elapsed_seconds, n)
          _ -> socket
        end

      n when is_integer(n) and n >= 0 ->
        assign(socket, :elapsed_seconds, n)

      _ ->
        socket
    end
  end

  defp find_part(%Exercise{parts: parts}, part_id) do
    Enum.find(parts, &(&1.id == part_id))
  end

  defp put_part_state(socket, part_id, new_state) do
    assign(socket, :part_states, Map.put(socket.assigns.part_states, part_id, new_state))
  end

  defp sync_practice_progress(socket) do
    score = aggregate_exercise_score(socket.assigns.exercise, socket.assigns.part_states)
    elapsed = socket.assigns.elapsed_seconds
    sec_delta = max(0, elapsed - socket.assigns.synced_seconds)
    next_synced = max(socket.assigns.synced_seconds, elapsed)
    new_attempt? = not socket.assigns.attempt_recorded?

    {updated_doc, delta, gen_solved?} =
      case socket.assigns.mode do
        :static ->
          key = "#{socket.assigns.topic.slug}/#{socket.assigns.exercise.id}"

          {doc, d} =
            Progress.record_exercise(socket.assigns.progress, key, %{
              score: score,
              new_attempt?: new_attempt?,
              seconds_delta: sec_delta,
              hints: socket.assigns.total_hints_used,
              why: socket.assigns.why_state.rating
            })

          {doc, d, false}

        :generated ->
          key = "#{socket.assigns.topic.slug}/#{socket.assigns.generator_spec.id}"
          solved_now? = score >= 0.9999 and not socket.assigns.gen_solved_recorded?

          {doc, d} =
            Progress.record_generated(socket.assigns.progress, key, %{
              new_attempt?: new_attempt?,
              newly_solved?: solved_now?,
              seconds_delta: sec_delta
            })

          {doc, d, socket.assigns.gen_solved_recorded? or solved_now?}
      end

    socket =
      socket
      |> assign(:progress, updated_doc)
      |> assign(:attempt_recorded?, true)
      |> assign(:gen_solved_recorded?, gen_solved?)
      |> assign(:synced_seconds, next_synced)

    if connected?(socket) and delta != %{} do
      push_event(socket, "progress:save", delta)
    else
      socket
    end
  end

  defp aggregate_exercise_score(%Exercise{parts: []}, _states), do: 0.0

  defp aggregate_exercise_score(%Exercise{parts: parts}, part_states) do
    total =
      Enum.reduce(parts, 0.0, fn %Part{id: pid}, acc ->
        part_score =
          case get_in(part_states, [pid, :result]) do
            {:ok, _details} -> 1.0
            {:partial, details} -> Map.get(details, :score, 0.0)
            {:wrong, details} -> Map.get(details, :score, 0.0)
            _ -> 0.0
          end

        acc + part_score
      end)

    Float.round(total / length(parts), 4)
  end

  defp hint_stage_label(1), do: gettext("Hint 1 · Understand")
  defp hint_stage_label(2), do: gettext("Hint 2 · Structure")
  defp hint_stage_label(_), do: gettext("Hint 3 · Nudge")

  defp adjacent_exercises(%Topic{exercises: exercises}, current_id) do
    case Enum.find_index(exercises, &(&1.id == current_id)) do
      nil ->
        {nil, nil}

      idx ->
        prev = if idx > 0, do: Enum.at(exercises, idx - 1), else: nil
        next = Enum.at(exercises, idx + 1)
        {prev, next}
    end
  end

  # ==========================================================================
  # Template
  # ==========================================================================

  @impl true
  def render(assigns) do
    {prev_ex, next_ex} =
      if assigns.mode == :static do
        adjacent_exercises(assigns.topic, assigns.exercise.id)
      else
        {nil, nil}
      end

    assigns = assign(assigns, prev_ex: prev_ex, next_ex: next_ex)

    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div id={"practice-screen-#{@exercise.id}"} class="space-y-8">
        <!-- Breadcrumb & Quick Theory Bar -->
        <div class="flex flex-wrap items-center justify-between gap-3">
          <nav
            aria-label={gettext("Breadcrumb")}
            class="flex flex-wrap items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400"
          >
            <.link
              navigate={~p"/practice?lang=#{@locale}"}
              class="font-medium hover:text-teal-700 dark:hover:text-teal-300"
            >
              {gettext("Practice")}
            </.link>
            <span aria-hidden="true">/</span>
            <.link
              navigate={~p"/topics/#{@topic.slug}/practice?lang=#{@locale}"}
              class="font-medium hover:text-teal-700 dark:hover:text-teal-300"
            >
              <.localized field={@topic.title} locale={@locale} />
            </.link>
          </nav>

          <div class="flex flex-wrap items-center gap-2">
            <.link
              id="quick-theory-link"
              navigate={~p"/topics/#{@topic.slug}/essentials?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300 dark:hover:border-teal-500 dark:hover:text-teal-300"
            >
              <.icon name="hero-book-open-micro" class="size-3.5 text-teal-600 dark:text-teal-400" />
              <span>{gettext("Theory & essentials")}</span>
            </.link>
          </div>
        </div>

        <!-- Problem Header & Statement Sheet -->
        <section class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <div class="flex flex-wrap items-start justify-between gap-4 border-b border-slate-100 pb-5 dark:border-slate-800">
            <div class="space-y-2.5">
              <div class="flex flex-wrap items-center gap-2">
                <.level_badge level={@exercise.level} />
                <.minutes_badge minutes={@exercise.minutes} />
                <.exercise_type_badge type={@exercise.type} />
                <span
                  :if={@mode == :generated}
                  id="generator-seed-badge"
                  class="nol-mono inline-flex items-center gap-1 rounded-md bg-teal-50 px-2 py-0.5 text-xs font-semibold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950 dark:text-teal-300 dark:ring-teal-400/30"
                >
                  {gettext("Seed #%{seed}", seed: @seed)}
                </span>
                <span
                  :if={@total_hints_used > 0}
                  id="hints-used-badge"
                  class="nol-tabular inline-flex items-center gap-1 rounded-md bg-amber-50 px-2 py-0.5 text-xs font-semibold text-amber-800 ring-1 ring-amber-600/25 ring-inset dark:bg-amber-950/60 dark:text-amber-300"
                >
                  {ngettext(
                    "%{count} hint used",
                    "%{count} hints used",
                    @total_hints_used
                  )}
                </span>
              </div>

              <h1 class="text-xl font-bold tracking-tight text-slate-900 sm:text-2xl dark:text-white">
                <.localized field={@exercise.title} locale={@locale} />
              </h1>
            </div>

            <div class="flex flex-wrap items-center gap-2.5">
              <.stopwatch_bar
                exercise_key={@exercise_key}
                expected_minutes={@exercise.minutes}
                initial_seconds={@elapsed_seconds}
              />

              <.link
                :if={@mode == :generated}
                id="new-instance-btn"
                patch={
                  ~p"/topics/#{@topic.slug}/practice/gen/#{@generator_spec.id}?seed=#{@next_seed}&lang=#{@locale}"
                }
                class="inline-flex items-center gap-1.5 rounded-lg border border-teal-600/40 bg-teal-50 px-3.5 py-1.5 text-xs font-semibold text-teal-900 shadow-2xs transition hover:bg-teal-100 dark:border-teal-500/40 dark:bg-teal-950/70 dark:text-teal-200 dark:hover:bg-teal-900/70"
              >
                <.icon name="hero-arrow-path-micro" class="size-4" />
                <span>{gettext("New instance")}</span>
              </.link>
            </div>
          </div>

          <!-- Statement -->
          <div class="mt-5 space-y-5">
            <.md
              id={"statement-#{@exercise.id}"}
              content={@exercise.statement_html}
              locale={@locale}
              compact={false}
            />

            <!-- Instance Diagram or Matrix -->
            <%= if @exercise.instance do %>
              <div id={"instance-#{@exercise.id}"} class="pt-1">
                <%= case @exercise.instance.kind do %>
                  <% :graph -> %>
                    <.graph_svg
                      id={"practice-graph-#{@exercise.id}"}
                      graph={@exercise.instance.graph}
                      caption={@exercise.instance.caption}
                      locale={@locale}
                    />
                  <% :matrix -> %>
                    <.matrix
                      id={"practice-matrix-#{@exercise.id}"}
                      rows={@exercise.instance.rows}
                      cols={@exercise.instance.cols}
                      cells={@exercise.instance.cells}
                      caption={@exercise.instance.caption}
                      locale={@locale}
                    />
                  <% :table -> %>
                    <.data_table
                      id={"practice-table-#{@exercise.id}"}
                      columns={@exercise.instance.cols}
                      rows={@exercise.instance.cells}
                      caption={@exercise.instance.caption}
                      locale={@locale}
                    />
                <% end %>
              </div>
            <% end %>

            <!-- Tie-breaking & Conventions Callout -->
            <aside
              :if={@exercise.rules_html}
              id={"rules-#{@exercise.id}"}
              class="rounded-xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/70 p-4 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/35"
            >
              <div class="flex items-center gap-1.5 text-xs font-bold tracking-wide text-indigo-900 uppercase dark:text-indigo-300">
                <.icon name="hero-information-circle-mini" class="size-4 shrink-0" />
                <span>{gettext("Conventions & tie-breaking rules")}</span>
              </div>
              <.md
                id={"rules-md-#{@exercise.id}"}
                content={@exercise.rules_html}
                locale={@locale}
                compact={true}
                class="mt-1.5 text-indigo-950 dark:text-indigo-100"
              />
            </aside>
          </div>
        </section>

        <!-- Parts (a), (b), (c)... -->
        <section aria-label={gettext("Problem parts")} class="space-y-6">
          <%= for part <- @exercise.parts do %>
            <% p_state = Map.fetch!(@part_states, part.id) %>
            <% total_hints = min(3, length(part.hints_html)) %>
            <article
              id={"part-card-#{part.id}"}
              class="space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-7 dark:border-slate-800 dark:bg-slate-900"
            >
              <div class="flex flex-wrap items-start justify-between gap-3">
                <div class="flex items-start gap-3">
                  <span class="nol-mono mt-0.5 inline-flex size-7 shrink-0 items-center justify-center rounded-lg bg-teal-50 text-sm font-bold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950 dark:text-teal-300 dark:ring-teal-400/30">
                    ({part.id})
                  </span>
                  <.md
                    id={"part-prompt-#{@exercise.id}-#{part.id}"}
                    content={part.prompt_html}
                    locale={@locale}
                    compact={true}
                    class="pt-0.5 font-medium text-slate-900 dark:text-slate-100"
                  />
                </div>

                <button
                  :if={p_state.hints_revealed < total_hints}
                  type="button"
                  id={"hint-btn-#{part.id}"}
                  phx-click="reveal_hint"
                  phx-value-part={part.id}
                  class="inline-flex shrink-0 items-center gap-1 rounded-lg border border-amber-300 bg-amber-50 px-2.5 py-1 text-xs font-semibold text-amber-900 transition hover:bg-amber-100 dark:border-amber-700/70 dark:bg-amber-950/50 dark:text-amber-200 dark:hover:bg-amber-900/50"
                >
                  <.icon name="hero-light-bulb-micro" class="size-3.5" />
                  <span>
                    {gettext("Show hint (%{used}/%{total})",
                      used: p_state.hints_revealed,
                      total: total_hints
                    )}
                  </span>
                </button>
              </div>

              <!-- Revealed Graded Hints -->
              <div
                :if={p_state.hints_revealed > 0}
                id={"hints-box-#{part.id}"}
                class="space-y-2"
              >
                <%= for {hint_html, h_idx} <-
                      part.hints_html |> Enum.take(p_state.hints_revealed) |> Enum.with_index(1) do %>
                  <div class="rounded-lg border border-amber-200 bg-amber-50/70 px-4 py-2.5 text-sm dark:border-amber-800/60 dark:bg-amber-950/30">
                    <p class="text-[11px] font-bold tracking-wide text-amber-800 uppercase dark:text-amber-300">
                      {hint_stage_label(h_idx)}
                    </p>
                    <.md
                      id={"hint-md-#{@exercise.id}-#{part.id}-#{h_idx}"}
                      content={hint_html}
                      locale={@locale}
                      compact={true}
                      class="mt-1 text-amber-950 dark:text-amber-100"
                    />
                  </div>
                <% end %>
              </div>

              <!-- Answer Input & Check Button -->
              <.part_answer_form
                part={part}
                part_state={p_state}
                instance={@exercise.instance}
                locale={@locale}
                elapsed_seconds={@elapsed_seconds}
              />

              <!-- Feedback Banner -->
              <.part_feedback_banner
                :if={not is_nil(p_state.result)}
                part={part}
                result={p_state.result}
                instance={@exercise.instance}
              />

              <!-- Two-Layer Model Solution -->
              <.two_layer_solution
                :if={p_state.solution_unlocked?}
                part={part}
                instance={@exercise.instance}
                locale={@locale}
              />
            </article>
          <% end %>
        </section>

        <!-- Mandatory "Why?" Reasoning Section -->
        <section
          :if={@exercise.why_html}
          id="why-section"
          aria-labelledby="why-heading"
          class="space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
        >
          <div class="space-y-1 border-b border-slate-100 pb-4 dark:border-slate-800">
            <span class="text-xs font-bold tracking-wider text-teal-700 uppercase dark:text-teal-400">
              {gettext("Conceptual reasoning")}
            </span>
            <h2 id="why-heading" class="text-lg font-bold text-slate-900 dark:text-white">
              {gettext("Why does this work?")}
            </h2>
          </div>

          <.md
            id={"why-prompt-#{@exercise.id}"}
            content={@exercise.why_html.prompt}
            locale={@locale}
            compact={false}
          />

          <form id="why-form" phx-change="why_change" phx-submit="why_reveal" class="space-y-3">
            <input
              type="hidden"
              name="elapsed_seconds"
              value={@elapsed_seconds}
              data-stopwatch-input
            />
            <label
              for="why-textarea"
              class="block text-xs font-semibold tracking-wide text-slate-600 uppercase dark:text-slate-400"
            >
              {gettext("Your explanation")}
            </label>
            <textarea
              id="why-textarea"
              name="why_text"
              rows="3"
              placeholder={
                gettext(
                  "Explain the underlying mathematical reason in your own words before comparing..."
                )
              }
              class="block w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-2xs transition focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-900 dark:text-slate-100"
            >{@why_state.text}</textarea>

            <button
              :if={not @why_state.revealed?}
              type="submit"
              id="why-reveal-btn"
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-4 py-2 text-xs font-semibold text-slate-800 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:hover:border-teal-500"
            >
              <.icon name="hero-eye-micro" class="size-4" />
              <span>{gettext("Compare with model answer")}</span>
            </button>
          </form>

          <div
            :if={@why_state.revealed?}
            id="why-model-answer"
            class="space-y-4 rounded-xl border border-teal-200 bg-teal-50/50 p-5 dark:border-teal-800/60 dark:bg-teal-950/30"
          >
            <div class="space-y-1.5">
              <p class="text-xs font-bold tracking-wide text-teal-800 uppercase dark:text-teal-300">
                {gettext("Model explanation")}
              </p>
              <.md
                id={"why-answer-#{@exercise.id}"}
                content={@exercise.why_html.answer}
                locale={@locale}
                compact={false}
              />
            </div>

            <div class="space-y-2 border-t border-teal-200/70 pt-3 dark:border-teal-800/60">
              <p class="text-xs font-semibold text-slate-700 dark:text-slate-300">
                {gettext("Self-assessment — how well did your reasoning match?")}
              </p>
              <div
                class="flex flex-wrap items-center gap-2"
                role="group"
                aria-label={gettext("Self-assessment")}
              >
                <%= for {rating_key, rating_label, active_cls} <- [
                      {"correct", gettext("Correct"),
                       "border-emerald-600 bg-emerald-600 text-white dark:bg-emerald-600"},
                      {"partly", gettext("Partly"),
                       "border-amber-600 bg-amber-600 text-white dark:bg-amber-600"},
                      {"wrong", gettext("Wrong"),
                       "border-rose-600 bg-rose-600 text-white dark:bg-rose-600"}
                    ] do %>
                  <% active? = @why_state.rating == rating_key %>
                  <button
                    type="button"
                    id={"why-rate-#{rating_key}"}
                    phx-click="why_assess"
                    phx-value-rating={rating_key}
                    aria-pressed={to_string(active?)}
                    class={[
                      "rounded-lg border px-3 py-1.5 text-xs font-semibold transition",
                      if(active?,
                        do: active_cls,
                        else:
                          "border-slate-300 bg-white text-slate-700 hover:bg-slate-100 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:hover:bg-slate-700"
                      )
                    ]}
                  >
                    {rating_label}
                  </button>
                <% end %>
              </div>
            </div>
          </div>
        </section>

        <!-- Adjacent Static Exercises Footer Navigation -->
        <nav
          :if={@prev_ex || @next_ex}
          aria-label={gettext("Adjacent exercises")}
          class="flex flex-wrap items-center justify-between gap-4 border-t border-slate-200 pt-6 dark:border-slate-800"
        >
          <div>
            <.link
              :if={@prev_ex}
              navigate={~p"/topics/#{@topic.slug}/practice/#{@prev_ex.id}?lang=#{@locale}"}
              class="inline-flex items-center gap-2 rounded-lg border border-slate-200 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300 dark:hover:border-teal-500"
            >
              <.icon name="hero-arrow-left-micro" class="size-4" />
              <span><.localized field={@prev_ex.title} locale={@locale} /></span>
            </.link>
          </div>
          <div>
            <.link
              :if={@next_ex}
              navigate={~p"/topics/#{@topic.slug}/practice/#{@next_ex.id}?lang=#{@locale}"}
              class="inline-flex items-center gap-2 rounded-lg border border-slate-200 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300 dark:hover:border-teal-500"
            >
              <span><.localized field={@next_ex.title} locale={@locale} /></span>
              <.icon name="hero-arrow-right-micro" class="size-4" />
            </.link>
          </div>
        </nav>
      </div>
    </Layouts.app>
    """
  end
end
