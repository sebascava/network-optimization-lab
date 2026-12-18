defmodule NetLabWeb.ExamLive.ConfigView do
  @moduledoc """
  Configuration phase view component for `NetLabWeb.ExamLive`.
  """
  use NetLabWeb, :html

  import NetLabWeb.ExamLive.Formatters

  # ==========================================================================
  # Phase 1: Configuration View
  # ==========================================================================

  def config_view(assigns) do
    selected_set = MapSet.new(assigns.config.topics)
    assigns = assign(assigns, :selected_set, selected_set)

    ~H"""
    <div id="exam-config-screen" class="space-y-8">
      <header class="space-y-2">
        <p class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
          {gettext("Timed Exam Simulation")}
        </p>

        <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
          {gettext("Exam simulation")}
        </h1>

        <p class="max-w-2xl text-sm text-slate-600 dark:text-slate-300">
          {gettext(
            "Practise under real exam conditions: mixed level-2 and generated problems across topics, one global countdown, per-problem time budgets, and no hints or solutions until you finish."
          )}
        </p>
      </header>
      <!-- Resume In-Progress Exam Banner -->
      <div
        :if={@active_saved_exam}
        id="exam-resume-banner"
        class="flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-amber-300/80 border-l-4 border-l-amber-600 bg-amber-50/80 p-5 dark:border-amber-800/70 dark:border-l-amber-500 dark:bg-amber-950/35"
      >
        <div class="space-y-1">
          <p class="text-xs font-bold tracking-wider text-amber-900 uppercase dark:text-amber-300">
            {gettext("Exam in progress")}
          </p>

          <p class="text-sm font-medium text-amber-950 dark:text-amber-100">
            {gettext("You have an unfinished simulation with %{time} remaining.",
              time: format_clock(@active_saved_exam.remaining_seconds)
            )}
          </p>
        </div>

        <div class="flex flex-wrap items-center gap-2">
          <.link
            id="btn-resume-saved-exam"
            navigate={@active_saved_exam.url}
            class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 dark:bg-teal-600"
          >
            <span>{gettext("Resume exam")}</span>
            <.icon name="hero-arrow-right-micro" class="size-4" />
          </.link>

          <button
            id="btn-discard-saved-exam"
            type="button"
            phx-click="discard_active_exam"
            class="inline-flex items-center gap-1 rounded-lg border border-amber-400 bg-white px-3 py-2 text-xs font-semibold text-amber-900 transition hover:bg-amber-100 dark:border-amber-700 dark:bg-slate-900 dark:text-amber-200"
          >
            {gettext("Discard")}
          </button>
        </div>
      </div>

      <form
        id="exam-config-form"
        phx-change="config_change"
        phx-submit="start_exam"
        class="grid gap-6 lg:grid-cols-[1.35fr_1fr] lg:items-start"
      >
        <!-- Left Column: Settings -->
        <div class="space-y-6 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-7 dark:border-slate-800 dark:bg-slate-900">
          <!-- Problem Count & Seed -->
          <div class="grid gap-4 sm:grid-cols-2">
            <div>
              <label
                for="exam-count-input"
                class="mb-1.5 block text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300"
              >
                {gettext("Number of problems")}
              </label>

              <input
                id="exam-count-input"
                type="number"
                name="count"
                min="1"
                max="15"
                value={@config.count}
                class="nol-input nol-mono w-full"
              />
              <p class="mt-1 text-xs text-slate-500 dark:text-slate-400">
                {gettext("Default: 10 problems (max 15)")}
              </p>
            </div>

            <div>
              <label
                for="exam-seed-input"
                class="mb-1.5 block text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300"
              >
                {gettext("Exam seed")}
              </label>

              <div class="flex items-center gap-2">
                <input
                  id="exam-seed-input"
                  type="number"
                  name="seed"
                  min="1"
                  max="999999999"
                  value={@config.seed}
                  class="nol-input nol-mono flex-1"
                />
                <button
                  id="btn-new-exam-seed"
                  type="button"
                  phx-click="new_exam_seed"
                  title={gettext("Generate a fresh random seed")}
                  class="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
                >
                  <.icon name="hero-arrow-path-micro" class="size-4" /> <span>{gettext("New")}</span>
                </button>
              </div>

              <p class="mt-1 text-xs text-slate-500 dark:text-slate-400">
                {gettext("Same seed and settings reproduce the exact same exam URL.")}
              </p>
            </div>
          </div>
          <!-- Total Time Configuration -->
          <fieldset class="space-y-3 border-t border-slate-100 pt-5 dark:border-slate-800">
            <legend class="text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300">
              {gettext("Total exam duration")}
            </legend>

            <div class="grid gap-3 sm:grid-cols-2">
              <label
                for="time-mode-fixed"
                class={[
                  "flex cursor-pointer items-start gap-3 rounded-xl border p-3.5 transition",
                  if(@config.time_mode == :fixed,
                    do: "border-teal-500 bg-teal-50/50 dark:border-teal-500 dark:bg-teal-950/30",
                    else: "border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900"
                  )
                ]}
              >
                <input
                  id="time-mode-fixed"
                  type="radio"
                  name="time_mode"
                  value="fixed"
                  checked={@config.time_mode == :fixed}
                  class="mt-1 size-4 text-teal-700 focus:ring-teal-600"
                />
                <div class="flex-1 space-y-2">
                  <span class="block text-sm font-semibold text-slate-900 dark:text-slate-100">
                    {gettext("Fixed duration")}
                  </span>

                  <div class="flex items-center gap-2">
                    <input
                      id="exam-minutes-input"
                      type="number"
                      name="minutes"
                      min="5"
                      max="180"
                      value={@config.minutes}
                      aria-label={gettext("Minutes")}
                      class="nol-input nol-mono w-24 py-1 text-sm"
                    />
                    <span class="text-xs text-slate-600 dark:text-slate-400">
                      {gettext("minutes")}
                    </span>
                  </div>
                </div>
              </label>

              <label
                for="time-mode-auto"
                class={[
                  "flex cursor-pointer items-start gap-3 rounded-xl border p-3.5 transition",
                  if(@config.time_mode == :auto,
                    do: "border-teal-500 bg-teal-50/50 dark:border-teal-500 dark:bg-teal-950/30",
                    else: "border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900"
                  )
                ]}
              >
                <input
                  id="time-mode-auto"
                  type="radio"
                  name="time_mode"
                  value="auto"
                  checked={@config.time_mode == :auto}
                  class="mt-1 size-4 text-teal-700 focus:ring-teal-600"
                />
                <div class="space-y-1">
                  <span class="block text-sm font-semibold text-slate-900 dark:text-slate-100">
                    {gettext("Sum of expected minutes")}
                  </span>

                  <p class="nol-tabular text-xs text-slate-600 dark:text-slate-400">
                    {gettext("Currently %{min} min for this selection",
                      min: @preview_exam.expected_minutes_sum
                    )}
                  </p>
                </div>
              </label>
            </div>
          </fieldset>
          <!-- Topic Selection -->
          <fieldset class="space-y-3 border-t border-slate-100 pt-5 dark:border-slate-800">
            <div class="flex items-center justify-between gap-2">
              <legend class="text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300">
                {gettext("Included topics")}
              </legend>

              <button
                type="button"
                id="btn-select-all-topics"
                phx-click="select_all_topics"
                class="text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400"
              >
                {gettext("Select all")}
              </button>
            </div>
            <input type="hidden" name="topics_present" value="1" />
            <div class="grid gap-2 sm:grid-cols-2">
              <label
                :for={topic <- @ready_topics}
                for={"exam-topic-#{topic.slug}"}
                class="flex cursor-pointer items-start gap-2.5 rounded-xl border border-slate-200 bg-slate-50/60 p-3 transition hover:border-teal-500 dark:border-slate-800 dark:bg-slate-950/40"
              >
                <input
                  id={"exam-topic-#{topic.slug}"}
                  type="checkbox"
                  name={"topics[#{topic.slug}]"}
                  value="true"
                  checked={MapSet.member?(@selected_set, topic.slug)}
                  class="mt-0.5 size-4 rounded border-slate-300 text-teal-700 focus:ring-teal-600 dark:border-slate-600 dark:bg-slate-800"
                />
                <span class="text-xs font-medium text-slate-800 dark:text-slate-200">
                  <span class="nol-mono mr-1 text-slate-400">{topic.order}.</span>
                  <.localized field={topic.title} locale={@locale} />
                </span>
              </label>
            </div>
          </fieldset>
        </div>
        <!-- Right Column: Live Summary & Start CTA -->
        <aside class="space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
          <h2 class="text-base font-bold text-slate-900 dark:text-white">
            {gettext("Simulation summary")}
          </h2>

          <dl class="space-y-3 text-sm">
            <div class="flex items-center justify-between border-b border-slate-100 pb-2 dark:border-slate-800">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Problems selected")}</dt>

              <dd id="preview-problem-count" class="nol-mono font-bold text-slate-900 dark:text-white">
                {length(@preview_exam.problems)}
              </dd>
            </div>

            <div class="flex items-center justify-between border-b border-slate-100 pb-2 dark:border-slate-800">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Topics covered")}</dt>

              <dd class="nol-mono font-bold text-slate-900 dark:text-white">
                {length(@config.topics)} / {length(@ready_topics)}
              </dd>
            </div>

            <div class="flex items-center justify-between border-b border-slate-100 pb-2 dark:border-slate-800">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Countdown")}</dt>

              <dd
                id="preview-total-minutes"
                class="nol-mono font-bold text-teal-700 dark:text-teal-400"
              >
                {gettext("%{min} min", min: @preview_exam.total_minutes)}
              </dd>
            </div>

            <div class="flex items-center justify-between">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Expected sum")}</dt>

              <dd class="nol-mono text-slate-700 dark:text-slate-300">
                {gettext("%{min} min", min: @preview_exam.expected_minutes_sum)}
              </dd>
            </div>
          </dl>

          <div class="rounded-xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/70 p-3.5 text-xs text-indigo-950 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/35 dark:text-indigo-100">
            <p class="font-bold uppercase tracking-wide text-indigo-900 dark:text-indigo-300">
              {gettext("Exam rules")}
            </p>

            <ul class="mt-1.5 list-disc space-y-1 pl-4">
              <li>{gettext("No hints and no solutions are shown while the clock is running.")}</li>

              <li>{gettext("Answers are saved in your browser so reloading will not lose work.")}</li>

              <li>{gettext("When time expires, your answers are submitted automatically.")}</li>
            </ul>
          </div>

          <button
            id="btn-start-exam"
            type="submit"
            class="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-teal-700 px-5 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:bg-teal-600 dark:hover:bg-teal-500"
          >
            <.icon name="hero-play-micro" class="size-4" />
            <span>{gettext("Start exam simulation")}</span>
          </button>
        </aside>
      </form>
    </div>
    """
  end
end
