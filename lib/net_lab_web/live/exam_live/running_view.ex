defmodule NetLabWeb.ExamLive.RunningView do
  @moduledoc """
  Active timed-exam view component for `NetLabWeb.ExamLive`.
  """
  use NetLabWeb, :html

  alias NetLab.Exam
  import NetLabWeb.ExamLive.Formatters

  # ==========================================================================
  # Phase 2: Running Exam View (No Hints, No Solutions, Silent Tracking)
  # ==========================================================================

  def running_view(assigns) do
    prob = assigns.current_problem
    total = length(assigns.exam.problems)
    prob_answers = Map.get(assigns.answers, assigns.current_index, %{})
    prob_secs = Map.get(assigns.problem_seconds, assigns.current_index, 0)
    budget_secs = max(prob.exercise.minutes || 5, 1) * 60
    budget_pct = min(100, round(prob_secs / max(budget_secs, 1) * 100))

    assigns =
      assigns
      |> assign(:prob, prob)
      |> assign(:total, total)
      |> assign(:prob_answers, prob_answers)
      |> assign(:prob_secs, prob_secs)
      |> assign(:budget_secs, budget_secs)
      |> assign(:budget_pct, budget_pct)

    ~H"""
    <div id="exam-running-screen" class="space-y-6">
      <!-- Top Exam Status Bar: Global Countdown + Per-Problem Budget + Finish -->
      <section class="sticky top-16 z-20 rounded-2xl border border-slate-200 bg-white/95 p-4 shadow-sm backdrop-blur-md dark:border-slate-800 dark:bg-slate-900/95">
        <div class="flex flex-wrap items-center justify-between gap-4">
          <!-- Global Countdown -->
          <div
            id="exam-countdown-box"
            data-exam-countdown-box
            data-urgency={
              cond do
                @remaining_seconds <= 60 -> "critical"
                @remaining_seconds <= 300 -> "warning"
                true -> "normal"
              end
            }
            class="flex items-center gap-2.5 rounded-xl border border-slate-200 bg-slate-50 px-3.5 py-2 data-[urgency=warning]:border-amber-400 data-[urgency=warning]:bg-amber-50 data-[urgency=critical]:border-rose-500 data-[urgency=critical]:bg-rose-50 dark:border-slate-700 dark:bg-slate-800/80 dark:data-[urgency=warning]:bg-amber-950/50 dark:data-[urgency=critical]:bg-rose-950/60"
          >
            <.icon name="hero-clock-mini" class="size-5 text-teal-700 dark:text-teal-400" />
            <div>
              <p class="text-[10px] font-bold tracking-wider text-slate-500 uppercase dark:text-slate-400">
                {gettext("Time remaining")}
              </p>

              <p
                id="exam-countdown-display"
                data-exam-countdown
                class="nol-mono text-lg font-bold text-slate-900 dark:text-white"
              >
                {format_clock(@remaining_seconds)}
              </p>
            </div>
          </div>
          <!-- Per-Problem Time Budget -->
          <div id="exam-problem-budget" class="min-w-[12rem] flex-1 max-w-sm space-y-1.5">
            <div class="flex items-center justify-between text-xs">
              <span class="font-semibold text-slate-700 dark:text-slate-300">
                {gettext("Problem %{num} of %{total} · budget",
                  num: @current_index + 1,
                  total: @total
                )}
              </span>

              <span class="nol-mono font-semibold text-slate-600 dark:text-slate-400">
                <span data-exam-problem-elapsed>{format_clock(@prob_secs)}</span>
                <span> / {format_clock(@budget_secs)}</span>
              </span>
            </div>

            <div class="h-2 w-full overflow-hidden rounded-full bg-slate-200 dark:bg-slate-800">
              <div
                data-exam-budget-bar
                data-budget-state={
                  cond do
                    @prob_secs > @budget_secs -> "over"
                    @prob_secs >= @budget_secs * 0.8 -> "near"
                    true -> "ok"
                  end
                }
                class="h-full rounded-full bg-teal-600 transition-all data-[budget-state=near]:bg-amber-500 data-[budget-state=over]:bg-rose-600 dark:bg-teal-400"
                style={"width: #{@budget_pct}%"}
              />
            </div>
          </div>
          <!-- Finish Button -->
          <div class="flex items-center gap-2">
            <span class="nol-tabular hidden text-xs font-medium text-slate-500 sm:inline dark:text-slate-400">
              {gettext("%{answered}/%{total} answered",
                answered: @answered_count,
                total: @total
              )}
            </span>

            <button
              :if={not @confirm_finish?}
              id="btn-finish-exam"
              type="button"
              phx-click="request_finish"
              class="inline-flex items-center gap-1.5 rounded-lg bg-slate-900 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:bg-teal-600 dark:hover:bg-teal-500"
            >
              <.icon name="hero-flag-micro" class="size-4" /> <span>{gettext("Finish exam")}</span>
            </button>
          </div>
        </div>
        <!-- Inline Finish Confirmation -->
        <div
          :if={@confirm_finish?}
          id="exam-finish-confirm"
          class="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-300 bg-amber-50/90 px-4 py-3 dark:border-amber-800 dark:bg-amber-950/45"
        >
          <p class="text-xs font-semibold text-amber-950 sm:text-sm dark:text-amber-100">
            {gettext(
              "Finish and grade now? You have entered answers for %{answered} of %{total} problems.",
              answered: @answered_count,
              total: @total
            )}
          </p>

          <div class="flex flex-wrap items-center gap-2">
            <form id="exam-finish-form" phx-submit="confirm_finish_exam" class="inline">
              <input
                type="hidden"
                name="total_elapsed_seconds"
                value={@total_elapsed_seconds}
                data-exam-total-elapsed-input
              />
              <input
                type="hidden"
                name="problem_elapsed_seconds"
                value={@prob_secs}
                data-exam-problem-seconds-input
              />
              <input
                type="hidden"
                name="problem_seconds_json"
                value="{}"
                data-exam-problem-seconds-json-input
              />
              <button
                id="btn-confirm-finish"
                type="submit"
                class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-1.5 text-xs font-semibold text-white hover:bg-teal-800 dark:bg-teal-600"
              >
                {gettext("Yes, finish & review")}
              </button>
            </form>

            <button
              id="btn-cancel-finish"
              type="button"
              phx-click="cancel_finish"
              class="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              {gettext("Keep working")}
            </button>
          </div>
        </div>
      </section>
      <!-- Problem Navigation Stepper -->
      <nav
        id="exam-problem-nav"
        aria-label={gettext("Exam problems")}
        class="flex flex-wrap items-center gap-1.5"
      >
        <button
          :for={p <- @exam.problems}
          id={"exam-nav-btn-#{p.index}"}
          type="button"
          phx-click="select_problem"
          phx-value-index={p.index}
          aria-current={if(@current_index == p.index, do: "step")}
          data-answered={to_string(Exam.problem_answered?(p, Map.get(@answers, p.index, %{})))}
          class={[
            "nol-mono inline-flex size-9 items-center justify-center rounded-lg border text-xs font-bold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
            cond do
              @current_index == p.index ->
                "border-teal-700 bg-teal-700 text-white shadow-2xs dark:border-teal-500 dark:bg-teal-600"

              Exam.problem_answered?(p, Map.get(@answers, p.index, %{})) ->
                "border-emerald-300 bg-emerald-50 text-emerald-900 hover:border-teal-500 dark:border-emerald-800 dark:bg-emerald-950/50 dark:text-emerald-200"

              true ->
                "border-slate-200 bg-white text-slate-700 hover:border-teal-500 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300"
            end
          ]}
        >
          {p.index + 1}
        </button>
      </nav>
      <!-- Active Problem Sheet (Zero Hints, Zero Solutions) -->
      <div id={"exam-problem-sheet-#{@current_index}"} class="space-y-6">
        <section class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <div class="space-y-2.5 border-b border-slate-100 pb-5 dark:border-slate-800">
            <div class="flex flex-wrap items-center gap-2">
              <span class="nol-mono rounded-md bg-slate-100 px-2 py-0.5 text-xs font-bold text-slate-700 dark:bg-slate-800 dark:text-slate-200">
                {gettext("Problem %{num} / %{total}", num: @current_index + 1, total: @total)}
              </span>

              <span class="rounded-md bg-teal-50 px-2 py-0.5 text-xs font-semibold text-teal-800 dark:bg-teal-950 dark:text-teal-300">
                <.localized field={@prob.topic_title} locale={@locale} />
              </span>
              <.level_badge level={@prob.exercise.level} />
              <.minutes_badge minutes={@prob.exercise.minutes} />
              <.exercise_type_badge type={@prob.exercise.type} />
            </div>

            <h1 class="text-xl font-bold tracking-tight text-slate-900 sm:text-2xl dark:text-white">
              <.localized field={@prob.exercise.title} locale={@locale} />
            </h1>
          </div>

          <div class="mt-5 space-y-5">
            <.md
              id={"exam-statement-#{@current_index}-#{@prob.exercise.id}"}
              content={@prob.exercise.statement_html}
              locale={@locale}
              compact={false}
            />
            <%= if @prob.exercise.instance do %>
              <div id={"exam-instance-#{@current_index}"} class="pt-1">
                <%= case @prob.exercise.instance.kind do %>
                  <% :graph -> %>
                    <.graph_svg
                      id={"exam-graph-#{@current_index}-#{@prob.exercise.id}"}
                      graph={@prob.exercise.instance.graph}
                      caption={@prob.exercise.instance.caption}
                      locale={@locale}
                    />
                  <% :matrix -> %>
                    <.matrix
                      id={"exam-matrix-#{@current_index}-#{@prob.exercise.id}"}
                      rows={@prob.exercise.instance.rows}
                      cols={@prob.exercise.instance.cols}
                      cells={@prob.exercise.instance.cells}
                      caption={@prob.exercise.instance.caption}
                      locale={@locale}
                    />
                  <% :table -> %>
                    <.data_table
                      id={"exam-table-#{@current_index}-#{@prob.exercise.id}"}
                      columns={@prob.exercise.instance.cols}
                      rows={@prob.exercise.instance.cells}
                      caption={@prob.exercise.instance.caption}
                      locale={@locale}
                    />
                <% end %>
              </div>
            <% end %>

            <aside
              :if={@prob.exercise.rules_html}
              id={"exam-rules-#{@current_index}"}
              class="rounded-xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/70 p-4 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/35"
            >
              <div class="flex items-center gap-1.5 text-xs font-bold tracking-wide text-indigo-900 uppercase dark:text-indigo-300">
                <.icon name="hero-information-circle-mini" class="size-4 shrink-0" />
                <span>{gettext("Conventions & tie-breaking rules")}</span>
              </div>

              <.md
                id={"exam-rules-md-#{@current_index}-#{@prob.exercise.id}"}
                content={@prob.exercise.rules_html}
                locale={@locale}
                compact={true}
                class="mt-1.5 text-indigo-950 dark:text-indigo-100"
              />
            </aside>
          </div>
        </section>
        <!-- Silent Parts (No Hints, No Feedback, No Solutions) -->
        <section aria-label={gettext("Problem parts")} class="space-y-5">
          <%= for part <- @prob.exercise.parts do %>
            <% p_state = Map.get(@prob_answers, part.id, Exam.initial_part_state(part)) %>
            <article
              id={"exam-part-card-#{@current_index}-#{part.id}"}
              class="space-y-4 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs dark:border-slate-800 dark:bg-slate-900"
            >
              <div class="flex items-start gap-3">
                <span class="nol-mono mt-0.5 inline-flex size-7 shrink-0 items-center justify-center rounded-lg bg-teal-50 text-sm font-bold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950 dark:text-teal-300 dark:ring-teal-400/30">
                  ({part.id})
                </span>

                <.md
                  id={"exam-part-prompt-#{@current_index}-#{part.id}"}
                  content={part.prompt_html}
                  locale={@locale}
                  compact={true}
                  class="pt-0.5 font-medium text-slate-900 dark:text-slate-100"
                />
              </div>

              <.part_answer_form
                part={part}
                part_state={p_state}
                instance={@prob.exercise.instance}
                locale={@locale}
                elapsed_seconds={@total_elapsed_seconds}
                exam_mode={true}
                problem_index={@current_index}
              />
            </article>
          <% end %>
        </section>
        <!-- Bottom Problem Navigation -->
        <div class="flex flex-wrap items-center justify-between gap-3 border-t border-slate-200 pt-5 dark:border-slate-800">
          <button
            id="exam-prev-btn"
            type="button"
            phx-click="prev_problem"
            disabled={@current_index == 0}
            class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-4 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 disabled:cursor-not-allowed disabled:opacity-40 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
          >
            <.icon name="hero-chevron-left-micro" class="size-4" />
            <span>{gettext("Previous problem")}</span>
          </button>

          <%= if @current_index < @total - 1 do %>
            <button
              id="exam-next-btn"
              type="button"
              phx-click="next_problem"
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 dark:bg-teal-600 dark:hover:bg-teal-500"
            >
              <span>{gettext("Next problem")}</span>
              <.icon name="hero-chevron-right-micro" class="size-4" />
            </button>
          <% else %>
            <button
              id="exam-finish-bottom-btn"
              type="button"
              phx-click="request_finish"
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 dark:bg-teal-600 dark:hover:bg-teal-500"
            >
              <.icon name="hero-flag-micro" class="size-4" />
              <span>{gettext("Finish & review exam")}</span>
            </button>
          <% end %>
        </div>
      </div>
    </div>
    """
  end
end
