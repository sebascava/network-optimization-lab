defmodule NetLabWeb.ExamLive.ReviewView do
  @moduledoc """
  Post-exam review and grading breakdown component for `NetLabWeb.ExamLive`.
  """
  use NetLabWeb, :html

  alias NetLab.Exam
  import NetLabWeb.ExamLive.Formatters

  # ==========================================================================
  # Phase 3: Review View (Results, Timings, Solutions, Self-Check Rubrics)
  # ==========================================================================

  def review_view(assigns) do
    ~H"""
    <div id="exam-review-screen" class="space-y-8">
      <!-- Review Summary Banner -->
      <section
        id="exam-review-banner"
        class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
      >
        <div class="flex flex-wrap items-start justify-between gap-4 border-b border-slate-100 pb-5 dark:border-slate-800">
          <div class="space-y-1.5">
            <span class={[
              "inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold",
              if(@finish_reason == :time_up,
                do: "bg-amber-100 text-amber-900 dark:bg-amber-950/70 dark:text-amber-300",
                else: "bg-teal-50 text-teal-800 dark:bg-teal-950/80 dark:text-teal-300"
              )
            ]}>
              {if @finish_reason == :time_up,
                do: gettext("Time expired — submitted automatically"),
                else: gettext("Exam simulation completed")}
            </span>

            <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
              {gettext("Exam review")}
            </h1>

            <p class="text-xs text-slate-600 sm:text-sm dark:text-slate-400">
              {gettext("This result has been saved to your browser progress history.")}
            </p>
          </div>

          <div class="flex flex-wrap items-center gap-2">
            <.link
              id="btn-review-progress"
              navigate={~p"/progress?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs hover:bg-teal-800 dark:bg-teal-600"
            >
              <span>{gettext("View exam history")}</span>
              <.icon name="hero-arrow-right-micro" class="size-4" />
            </.link>

            <button
              id="btn-retry-same-exam"
              type="button"
              phx-click="retry_same_exam"
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 hover:border-teal-500 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              {gettext("Retry same seed")}
            </button>

            <.link
              id="btn-new-exam-config"
              navigate={~p"/exam?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 hover:border-teal-500 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              {gettext("New exam")}
            </.link>
          </div>
        </div>
        <!-- Score & Timing KPI Strip -->
        <dl class="mt-5 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Total score")}
            </dt>

            <dd
              id="review-total-score"
              class="nol-mono mt-1 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {@graded.total_score} / {@graded.problem_count}
              <span class="ml-1 text-sm font-semibold text-teal-700 dark:text-teal-400">
                ({@graded.score_pct}%)
              </span>
            </dd>
          </div>

          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Time used")}
            </dt>

            <dd
              id="review-time-used"
              class="nol-mono mt-1 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {format_duration(@total_elapsed_seconds)}
              <span class="text-sm font-normal text-slate-500 dark:text-slate-400">
                / {@exam.total_minutes}m
              </span>
            </dd>
          </div>

          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Correct / Partial")}
            </dt>

            <dd class="nol-mono mt-1 text-2xl font-bold text-emerald-700 dark:text-emerald-400">
              {@graded.correct_count}
              <span class="text-base font-medium text-amber-700 dark:text-amber-400">
                / {@graded.partial_count}
              </span>
            </dd>
          </div>

          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Wrong / Unanswered")}
            </dt>

            <dd class="nol-mono mt-1 text-2xl font-bold text-rose-700 dark:text-rose-400">
              {@graded.wrong_count}
              <span class="text-base font-medium text-slate-500 dark:text-slate-400">
                / {@graded.unanswered_count}
              </span>
            </dd>

            <p
              :if={@graded.self_check_pending_count > 0}
              id="review-self-check-pending"
              class="mt-1 text-xs font-medium text-indigo-700 dark:text-indigo-300"
            >
              {ngettext(
                "%{count} pending self-check",
                "%{count} pending self-checks",
                @graded.self_check_pending_count
              )}
            </p>
          </div>
        </dl>
      </section>
      <!-- Per-Problem Review Cards -->
      <section aria-labelledby="review-problems-heading" class="space-y-4">
        <h2
          id="review-problems-heading"
          class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100"
        >
          {gettext("Per-problem breakdown & solutions")}
        </h2>

        <article
          :for={res <- @graded.problems}
          id={"exam-review-problem-#{res.index}"}
          class="space-y-4 rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs sm:p-6 dark:border-slate-800 dark:bg-slate-900"
        >
          <div class="flex flex-wrap items-start justify-between gap-3">
            <div class="space-y-1.5">
              <div class="flex flex-wrap items-center gap-2">
                <span class="nol-mono rounded-md bg-slate-100 px-2 py-0.5 text-xs font-bold text-slate-700 dark:bg-slate-800 dark:text-slate-200">
                  #{res.index + 1}
                </span>
                <.review_status_badge status={res.status} score={res.score} />
                <span class="text-xs font-semibold text-slate-500 dark:text-slate-400">
                  <.localized field={res.problem.topic_title} locale={@locale} />
                </span>

                <span class="nol-mono text-xs text-slate-500 dark:text-slate-400">
                  {format_duration(res.seconds)} / {div(res.expected_seconds, 60)}m
                </span>
              </div>

              <h3 class="text-base font-semibold text-slate-900 dark:text-white">
                <.localized field={res.problem.exercise.title} locale={@locale} />
              </h3>
            </div>

            <.link
              id={"review-solution-link-#{res.index}"}
              navigate={Exam.solution_href(res.problem, @locale)}
              class="inline-flex shrink-0 items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
            >
              <span>{gettext("Open full solution")}</span>
              <.icon name="hero-arrow-top-right-on-square-micro" class="size-3.5" />
            </.link>
          </div>

          <details open={res.status != :correct} class="space-y-4">
            <summary class="cursor-pointer text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400">
              {gettext("Inspect part results & model solutions")}
            </summary>

            <div class="mt-4 space-y-5 border-t border-slate-100 pt-4 dark:border-slate-800">
              <%= for part <- res.problem.exercise.parts do %>
                <% part_res = Map.fetch!(res.part_results, part.id) %> <% p_state =
                  get_in(@answers, [res.index, part.id]) || Exam.initial_part_state(part) %>
                <div class="space-y-3 rounded-xl border border-slate-200/80 bg-slate-50/50 p-4 dark:border-slate-800 dark:bg-slate-950/30">
                  <div class="flex items-start gap-2.5">
                    <span class="nol-mono inline-flex size-6 shrink-0 items-center justify-center rounded bg-teal-50 text-xs font-bold text-teal-800 dark:bg-teal-950 dark:text-teal-300">
                      ({part.id})
                    </span>

                    <.md
                      id={"review-part-prompt-#{res.index}-#{part.id}"}
                      content={part.prompt_html}
                      locale={@locale}
                      compact={true}
                      class="text-sm font-medium text-slate-900 dark:text-slate-100"
                    />
                  </div>

                  <.part_feedback_banner
                    part={part}
                    result={part_res}
                    instance={res.problem.exercise.instance}
                    id_prefix={"exam-#{res.index}"}
                  />
                  <!-- Interactive Self-Check Rubric on Review Screen -->
                  <form
                    :if={part.answer.kind == :self_check and is_list(part.answer.rubric_html)}
                    id={"review-rubric-form-#{res.index}-#{part.id}"}
                    phx-change="review_rubric_change"
                    class="space-y-2 rounded-lg border border-slate-200 bg-white p-3.5 dark:border-slate-800 dark:bg-slate-900"
                  >
                    <input type="hidden" name="problem_idx" value={res.index} />
                    <input type="hidden" name="part_id" value={part.id} />
                    <input type="hidden" name="rubric_present" value="1" />
                    <p class="text-xs font-semibold text-slate-700 uppercase dark:text-slate-300">
                      {gettext(
                        "Self-check rubric — tick items present in your formulation to update score:"
                      )}
                    </p>

                    <div class="space-y-1.5">
                      <%= for {item_html, r_idx} <- Enum.with_index(part.answer.rubric_html) do %>
                        <% checked? = MapSet.member?(p_state.rubric_checked, r_idx) %>
                        <label
                          for={"review-rubric-#{res.index}-#{part.id}-#{r_idx}"}
                          class="nol-rubric-item"
                        >
                          <input
                            type="checkbox"
                            id={"review-rubric-#{res.index}-#{part.id}-#{r_idx}"}
                            name={"rubric[#{r_idx}]"}
                            value="true"
                            checked={checked?}
                            class="mt-1 size-4 rounded border-slate-300 text-emerald-600 focus:ring-teal-600 dark:border-slate-600 dark:bg-slate-800"
                          />
                          <div class="min-w-0 flex-1">
                            <.md
                              id={"review-rubric-md-#{res.index}-#{part.id}-#{r_idx}"}
                              content={item_html}
                              locale={@locale}
                              compact={true}
                            />
                          </div>
                        </label>
                      <% end %>
                    </div>
                  </form>

                  <.two_layer_solution
                    part={part}
                    instance={res.problem.exercise.instance}
                    locale={@locale}
                    id_prefix={"exam-#{res.index}"}
                  />
                </div>
              <% end %>
            </div>
          </details>
        </article>
      </section>
    </div>
    """
  end

  attr :status, :atom, required: true
  attr :score, :float, required: true

  defp review_status_badge(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-xs font-semibold",
      case @status do
        :correct ->
          "bg-emerald-50 text-emerald-800 ring-1 ring-emerald-600/20 ring-inset dark:bg-emerald-950/70 dark:text-emerald-300"

        :partial ->
          "bg-amber-50 text-amber-800 ring-1 ring-amber-600/20 ring-inset dark:bg-amber-950/70 dark:text-amber-300"

        :self_check_pending ->
          "bg-indigo-50 text-indigo-800 ring-1 ring-indigo-600/20 ring-inset dark:bg-indigo-950/70 dark:text-indigo-300"

        :unanswered ->
          "bg-slate-100 text-slate-700 ring-1 ring-slate-300/70 ring-inset dark:bg-slate-800 dark:text-slate-300"

        _ ->
          "bg-rose-50 text-rose-800 ring-1 ring-rose-600/20 ring-inset dark:bg-rose-950/70 dark:text-rose-300"
      end
    ]}>
      <%= case @status do %>
        <% :correct -> %>
          {gettext("Correct")}
        <% :partial -> %>
          {gettext("Partial · %{pct}%", pct: round(@score * 100))}
        <% :self_check_pending -> %>
          {gettext("Self-check")}
        <% :unanswered -> %>
          {gettext("Unanswered")}
        <% _ -> %>
          {gettext("Incorrect")}
      <% end %>
    </span>
    """
  end
end
