defmodule NetLabWeb.ProgressLive do
  @moduledoc """
  Browser-only Progress Dashboard (`/progress`, `docs/SPEC.md` §4.10):
    * Per-topic summary: exercises solved, average score, actual vs expected time,
      generated problem stats, and notation Leitner mastery.
    * Exam simulation history and Code Lab summary.
    * JSON export (download), JSON import (validated & migrated before replacing),
      and explicit two-step reset confirmation.
  """
  use NetLabWeb, :live_view

  alias NetLab.{Content, Progress}

  @impl true
  def mount(_params, _session, socket) do
    topics = Content.topics()
    summary = Progress.summarize(socket.assigns.progress, topics)

    socket =
      socket
      |> assign(:topics, topics)
      |> assign(:summary, summary)
      |> assign(:confirm_reset?, false)
      |> assign(:import_json_text, "")
      |> assign(:action_feedback, nil)

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    {:noreply, assign(socket, :page_title, gettext("Progress"))}
  end

  def on_progress_loaded(socket) do
    assign(socket, :summary, Progress.summarize(socket.assigns.progress, socket.assigns.topics))
  end

  @impl true
  def handle_event("export_progress", _params, socket) do
    json = Progress.export_json(socket.assigns.progress)
    filename = "nol-progress-#{Date.to_iso8601(Date.utc_today())}.json"

    socket =
      socket
      |> assign(:action_feedback, %{
        kind: :ok,
        message: gettext("Progress exported as %{file}.", file: filename)
      })
      |> then(fn s ->
        if connected?(s),
          do: push_event(s, "progress:export", %{json: json, filename: filename}),
          else: s
      end)

    {:noreply, socket}
  end

  def handle_event("import_progress", %{"json" => raw_json}, socket) do
    case Progress.import_json(raw_json, socket.assigns.locale) do
      {:ok, imported_doc, %{migrated?: migrated?}} ->
        summary = Progress.summarize(imported_doc, socket.assigns.topics)

        msg =
          if migrated? do
            gettext("Progress imported and migrated to version 1.")
          else
            gettext("Progress imported successfully.")
          end

        socket =
          socket
          |> assign(:progress, imported_doc)
          |> assign(:summary, summary)
          |> assign(:import_json_text, "")
          |> assign(:confirm_reset?, false)
          |> assign(:action_feedback, %{kind: :ok, message: msg})
          |> then(fn s ->
            if connected?(s), do: push_event(s, "progress:replace", %{doc: imported_doc}), else: s
          end)

        {:noreply, socket}

      {:error, reason} ->
        {:noreply,
         assign(socket, :action_feedback, %{
           kind: :error,
           message: import_error_message(reason)
         })}
    end
  end

  def handle_event("request_reset", _params, socket) do
    {:noreply, assign(socket, :confirm_reset?, true)}
  end

  def handle_event("cancel_reset", _params, socket) do
    {:noreply, assign(socket, :confirm_reset?, false)}
  end

  def handle_event("confirm_reset", _params, socket) do
    fresh = Progress.new(socket.assigns.locale)
    summary = Progress.summarize(fresh, socket.assigns.topics)

    socket =
      socket
      |> assign(:progress, fresh)
      |> assign(:summary, summary)
      |> assign(:confirm_reset?, false)
      |> assign(:action_feedback, %{
        kind: :ok,
        message: gettext("All browser progress has been reset.")
      })
      |> then(fn s ->
        if connected?(s), do: push_event(s, "progress:replace", %{doc: fresh}), else: s
      end)

    {:noreply, socket}
  end

  # ==========================================================================
  # Formatting Helpers
  # ==========================================================================

  defp import_error_message(:empty_json),
    do: gettext("Please choose a JSON file or paste a progress document before importing.")

  defp import_error_message(:corrupt_json),
    do: gettext("The provided file is not valid JSON. Existing progress was kept unchanged.")

  defp import_error_message(:not_an_object),
    do: gettext("Expected a JSON object for progress data. Existing progress was kept unchanged.")

  defp import_error_message(:missing_progress_fields),
    do: gettext("This JSON object does not look like a Network Optimization Lab progress export.")

  defp import_error_message(:unsupported_future_version),
    do: gettext("This progress file comes from a newer version and cannot be imported here.")

  defp import_error_message(_),
    do: gettext("Invalid progress structure. Existing progress was kept unchanged.")

  defp format_pct(nil), do: "—"
  defp format_pct(score) when is_number(score), do: "#{round(score * 100)}%"

  defp format_duration(0), do: "0m"

  defp format_duration(seconds) when is_integer(seconds) and seconds > 0 do
    mins = div(seconds, 60)
    rem_sec = rem(seconds, 60)

    cond do
      mins >= 60 ->
        hrs = div(mins, 60)
        rem_m = rem(mins, 60)
        "#{hrs}h #{rem_m}m"

      mins > 0 and rem_sec > 0 ->
        "#{mins}m #{rem_sec}s"

      mins > 0 ->
        "#{mins}m"

      true ->
        "#{rem_sec}s"
    end
  end

  defp format_duration(_), do: "0m"

  defp pace_label(actual, expected) when expected <= 0 or actual <= 0, do: nil

  defp pace_label(actual, expected) do
    ratio = actual / expected

    cond do
      ratio <= 1.0 -> {:on_pace, gettext("Within target")}
      ratio <= 1.25 -> {:slightly_over, gettext("Slightly over")}
      true -> {:over_time, gettext("Over target")}
    end
  end

  # ==========================================================================
  # Render
  # ==========================================================================

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div id="progress-dashboard" class="space-y-10">
        <!-- Header -->
        <header class="space-y-2">
          <p class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
            {gettext("Browser-only · Stored in localStorage")}
          </p>
          <div class="flex flex-wrap items-end justify-between gap-4">
            <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
              {gettext("Progress & Review")}
            </h1>
            <div class="flex flex-wrap items-center gap-2">
              <.link
                navigate={~p"/practice?sort=weak&lang=#{@locale}"}
                class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 dark:bg-teal-600 dark:hover:bg-teal-500"
              >
                <span>{gettext("Practise weak spots")}</span>
                <.icon name="hero-arrow-right-micro" class="size-4" />
              </.link>
              <.link
                navigate={~p"/flashcards?filter=due&lang=#{@locale}"}
                class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
              >
                <span>{gettext("Cards due today (%{count})", count: @summary.cards_due_today)}</span>
              </.link>
            </div>
          </div>
        </header>

        <!-- Action Feedback Alert -->
        <div
          :if={@action_feedback}
          id="progress-action-feedback"
          role="status"
          aria-live="polite"
          class={[
            "rounded-xl border border-l-4 px-4 py-3 text-xs font-semibold sm:text-sm",
            if(@action_feedback.kind == :ok,
              do:
                "border-emerald-300 border-l-emerald-600 bg-emerald-50 text-emerald-900 dark:border-emerald-800 dark:border-l-emerald-500 dark:bg-emerald-950/40 dark:text-emerald-200",
              else:
                "border-rose-300 border-l-rose-600 bg-rose-50 text-rose-900 dark:border-rose-800 dark:border-l-rose-500 dark:bg-rose-950/40 dark:text-rose-200"
            )
          ]}
        >
          {@action_feedback.message}
        </div>

        <!-- KPI Overview Cards -->
        <section
          aria-label={gettext("Overall summary")}
          class="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4"
        >
          <div class="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
            <p class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Exercises solved")}
            </p>
            <p
              id="kpi-exercises-solved"
              class="nol-mono mt-2 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {@summary.exercises_solved} / {@summary.exercises_total}
            </p>
            <p class="mt-1 text-xs text-slate-600 dark:text-slate-400">
              {gettext("Average score: %{avg}", avg: format_pct(@summary.avg_score))}
            </p>
          </div>

          <div class="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
            <p class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Time vs expected")}
            </p>
            <p
              id="kpi-time-vs-expected"
              class="nol-mono mt-2 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {format_duration(@summary.total_seconds)}
              <span class="text-sm font-medium text-slate-500 dark:text-slate-400">
                / {format_duration(@summary.expected_seconds_attempted)}
              </span>
            </p>
            <p class="mt-1 text-xs text-slate-600 dark:text-slate-400">
              {gettext("Across %{n} attempted exercises", n: @summary.exercises_attempted)}
            </p>
          </div>

          <div class="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
            <p class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Notation mastery")}
            </p>
            <p
              id="kpi-notation-mastery"
              class="nol-mono mt-2 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {@summary.notation_mastered} / {@summary.notation_total}
            </p>
            <p class="mt-1 text-xs text-slate-600 dark:text-slate-400">
              {gettext("Box 3+ · %{due} cards due today", due: @summary.cards_due_today)}
            </p>
          </div>

          <div class="rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
            <p class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Code Lab")}
            </p>
            <p
              id="kpi-code-lab"
              class="nol-mono mt-2 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {@summary.code_passed} / {@summary.code_total}
            </p>
            <p class="mt-1 text-xs text-slate-600 dark:text-slate-400">
              {gettext("Python exercises passed")}
            </p>
          </div>
        </section>

        <!-- Per-Topic Breakdown -->
        <section aria-labelledby="topic-progress-heading" class="space-y-4">
          <div class="flex items-baseline justify-between gap-4">
            <h2
              id="topic-progress-heading"
              class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100"
            >
              {gettext("Per-topic breakdown")}
            </h2>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {gettext("Notation mastery counts Leitner boxes 1–5")}
            </span>
          </div>

          <div class="nol-table-wrap">
            <table id="progress-topic-table" class="nol-table">
              <thead>
                <tr>
                  <th scope="col">{gettext("Topic")}</th>
                  <th scope="col">{gettext("Solved")}</th>
                  <th scope="col">{gettext("Avg. score")}</th>
                  <th scope="col">{gettext("Time vs expected")}</th>
                  <th scope="col">{gettext("Generated")}</th>
                  <th scope="col">{gettext("Notation mastery")}</th>
                  <th scope="col" class="text-right">{gettext("Action")}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={row <- @summary.topics} id={"progress-topic-#{row.slug}"}>
                  <td class="font-semibold text-slate-900 dark:text-slate-100">
                    <.link
                      navigate={~p"/topics/#{row.slug}/essentials?lang=#{@locale}"}
                      class="hover:text-teal-700 hover:underline dark:hover:text-teal-300"
                    >
                      <span class="nol-mono mr-1.5 text-xs text-slate-400">
                        {String.pad_leading(Integer.to_string(row.order), 2, "0")}
                      </span>
                      <.localized field={row.title} locale={@locale} />
                    </.link>
                  </td>
                  <td class="nol-mono whitespace-nowrap">
                    {row.exercises_solved} / {row.exercises_total}
                  </td>
                  <td class="nol-mono whitespace-nowrap">
                    {format_pct(row.avg_score)}
                  </td>
                  <td class="nol-mono whitespace-nowrap">
                    <%= if row.exercises_attempted > 0 do %>
                      <span>
                        {format_duration(row.actual_seconds)} / {format_duration(
                          row.expected_seconds_attempted
                        )}
                      </span>
                      <%= case pace_label(row.actual_seconds, row.expected_seconds_attempted) do %>
                        <% {:on_pace, label} -> %>
                          <span class="ml-1.5 rounded-full bg-emerald-50 px-2 py-0.5 font-sans text-[11px] font-semibold text-emerald-800 dark:bg-emerald-950/70 dark:text-emerald-300">
                            {label}
                          </span>
                        <% {:slightly_over, label} -> %>
                          <span class="ml-1.5 rounded-full bg-amber-50 px-2 py-0.5 font-sans text-[11px] font-semibold text-amber-800 dark:bg-amber-950/70 dark:text-amber-300">
                            {label}
                          </span>
                        <% {:over_time, label} -> %>
                          <span class="ml-1.5 rounded-full bg-rose-50 px-2 py-0.5 font-sans text-[11px] font-semibold text-rose-800 dark:bg-rose-950/70 dark:text-rose-300">
                            {label}
                          </span>
                        <% _ -> %>
                      <% end %>
                    <% else %>
                      <span class="text-slate-400">—</span>
                    <% end %>
                  </td>
                  <td class="nol-mono whitespace-nowrap">
                    {if row.gen_attempts > 0,
                      do: "#{row.gen_correct} / #{row.gen_attempts}",
                      else: "—"}
                  </td>
                  <td class="min-w-[9rem]">
                    <div class="flex items-center gap-2">
                      <div class="h-2 flex-1 overflow-hidden rounded-full bg-slate-200 dark:bg-slate-800">
                        <div
                          class="h-full rounded-full bg-teal-600 dark:bg-teal-400"
                          style={"width: #{row.notation_mastery_pct}%"}
                        />
                      </div>
                      <span class="nol-mono text-xs font-semibold text-slate-700 dark:text-slate-300">
                        {row.notation_mastery_pct}%
                      </span>
                    </div>
                  </td>
                  <td class="text-right whitespace-nowrap">
                    <.link
                      navigate={~p"/practice?topic=#{row.slug}&sort=weak&lang=#{@locale}"}
                      class="text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400"
                    >
                      {gettext("Practise")} →
                    </.link>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </section>

        <!-- Exam History -->
        <section aria-labelledby="exam-history-heading" class="space-y-4">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <h2
              id="exam-history-heading"
              class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100"
            >
              {gettext("Exam simulation history")}
            </h2>
            <.link
              id="progress-start-exam-link"
              navigate={~p"/exam?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              <span>{gettext("Start exam simulation")}</span>
              <.icon name="hero-arrow-right-micro" class="size-3.5" />
            </.link>
          </div>

          <%= if @summary.exams == [] do %>
            <p class="rounded-xl border border-slate-200 bg-white p-5 text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400">
              {gettext("No exam simulations recorded yet. Completed simulations will appear here.")}
            </p>
          <% else %>
            <div class="nol-table-wrap">
              <table id="exam-history-table" class="nol-table">
                <thead>
                  <tr>
                    <th scope="col">{gettext("Date")}</th>
                    <th scope="col">{gettext("Problems")}</th>
                    <th scope="col">{gettext("Score")}</th>
                    <th scope="col">{gettext("Duration")}</th>
                  </tr>
                </thead>
                <tbody>
                  <tr :for={exam <- @summary.exams}>
                    <td class="nol-mono">{exam["date"]}</td>
                    <td class="nol-mono">{exam["problems"]}</td>
                    <td class="nol-mono font-semibold">
                      {exam["score"]} / {exam["problems"]}
                    </td>
                    <td class="nol-mono">{format_duration(exam["seconds"])}</td>
                  </tr>
                </tbody>
              </table>
            </div>
          <% end %>
        </section>

        <!-- Export, Import, and Reset -->
        <section
          aria-labelledby="data-management-heading"
          class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs space-y-6 dark:border-slate-800 dark:bg-slate-900"
        >
          <div>
            <h2
              id="data-management-heading"
              class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100"
            >
              {gettext("Backup, restore & reset")}
            </h2>
            <p class="mt-1 text-xs text-slate-600 sm:text-sm dark:text-slate-400">
              {gettext(
                "Your progress never leaves your browser. Export a JSON backup to transfer devices or restore it later."
              )}
            </p>
          </div>

          <div class="grid gap-6 lg:grid-cols-2">
            <!-- Export & Reset -->
            <div class="space-y-4">
              <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 space-y-3 dark:border-slate-800 dark:bg-slate-950/40">
                <h3 class="text-sm font-semibold text-slate-900 dark:text-slate-100">
                  {gettext("Export progress")}
                </h3>
                <p class="text-xs text-slate-600 dark:text-slate-400">
                  {gettext("Download your full nol:progress:v1 document as a .json file.")}
                </p>
                <button
                  id="btn-export-progress"
                  type="button"
                  phx-click="export_progress"
                  class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:bg-teal-600 dark:hover:bg-teal-500"
                >
                  <.icon name="hero-arrow-down-tray-micro" class="size-4" />
                  <span>{gettext("Export JSON")}</span>
                </button>
              </div>

              <div class="rounded-xl border border-rose-200/80 bg-rose-50/40 p-4 space-y-3 dark:border-rose-900/60 dark:bg-rose-950/20">
                <h3 class="text-sm font-semibold text-rose-900 dark:text-rose-200">
                  {gettext("Reset progress")}
                </h3>
                <p class="text-xs text-rose-800/90 dark:text-rose-300/90">
                  {gettext("Clears all exercises, Leitner boxes, and exam history in this browser.")}
                </p>

                <%= if @confirm_reset? do %>
                  <div id="reset-confirm-panel" class="space-y-2.5 pt-1">
                    <p class="text-xs font-semibold text-rose-900 dark:text-rose-200">
                      {gettext("Are you sure? Export a backup first if you want to restore later.")}
                    </p>
                    <div class="flex flex-wrap items-center gap-2">
                      <button
                        id="btn-confirm-reset"
                        type="button"
                        phx-click="confirm_reset"
                        class="inline-flex items-center gap-1.5 rounded-lg bg-rose-600 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-rose-700 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-500"
                      >
                        {gettext("Yes, reset all progress")}
                      </button>
                      <button
                        id="btn-cancel-reset"
                        type="button"
                        phx-click="cancel_reset"
                        class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-300"
                      >
                        {gettext("Cancel")}
                      </button>
                    </div>
                  </div>
                <% else %>
                  <button
                    id="btn-request-reset"
                    type="button"
                    phx-click="request_reset"
                    class="inline-flex items-center gap-1.5 rounded-lg border border-rose-300 bg-white px-3.5 py-2 text-xs font-semibold text-rose-700 transition hover:bg-rose-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-500 dark:border-rose-800 dark:bg-slate-900 dark:text-rose-300 dark:hover:bg-rose-950/60"
                  >
                    <.icon name="hero-trash-micro" class="size-4" />
                    <span>{gettext("Reset progress")}</span>
                  </button>
                <% end %>
              </div>
            </div>

            <!-- Import JSON -->
            <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 space-y-4 dark:border-slate-800 dark:bg-slate-950/40">
              <div class="space-y-1">
                <h3 class="text-sm font-semibold text-slate-900 dark:text-slate-100">
                  {gettext("Import progress")}
                </h3>
                <p class="text-xs text-slate-600 dark:text-slate-400">
                  {gettext(
                    "Choose a previously exported .json file or paste its contents below. The file is validated before replacing your current progress."
                  )}
                </p>
              </div>

              <div>
                <label
                  for="progress-import-file"
                  class="mb-1.5 block text-xs font-semibold text-slate-700 dark:text-slate-300"
                >
                  {gettext("Upload JSON file")}
                </label>
                <input
                  id="progress-import-file"
                  type="file"
                  accept=".json,application/json"
                  phx-hook="ProgressImport"
                  class="block w-full text-xs text-slate-600 file:mr-3 file:rounded-lg file:border-0 file:bg-teal-700 file:px-3 file:py-1.5 file:text-xs file:font-semibold file:text-white hover:file:bg-teal-800 dark:text-slate-400 dark:file:bg-teal-600"
                />
              </div>

              <form id="progress-import-form" phx-submit="import_progress" class="space-y-2.5">
                <label
                  for="progress-import-textarea"
                  class="block text-xs font-semibold text-slate-700 dark:text-slate-300"
                >
                  {gettext("Or paste JSON directly")}
                </label>
                <textarea
                  id="progress-import-textarea"
                  name="json"
                  rows="4"
                  placeholder={~s({"version": 1, "exercises": { ... }})}
                  class="nol-input nol-mono w-full text-xs"
                >{@import_json_text}</textarea>
                <button
                  id="btn-import-progress"
                  type="submit"
                  class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-800 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
                >
                  <.icon name="hero-arrow-up-tray-micro" class="size-4" />
                  <span>{gettext("Validate & import JSON")}</span>
                </button>
              </form>
            </div>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
