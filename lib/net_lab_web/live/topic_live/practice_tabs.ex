defmodule NetLabWeb.TopicLive.PracticeTabs do
  @moduledoc """
  Function components for the practice and Code Lab tabs of `NetLabWeb.TopicLive`:
  `practice_tab/1` and `code_lab_tab/1`.
  """
  use NetLabWeb, :html

  alias NetLab.Content

  # ==========================================================================
  # Tab 6: Practice (Static Exercises & Seeded Generators)
  # ==========================================================================

  def practice_tab(assigns) do
    ~H"""
    <div id="panel-practice" class="space-y-8">
      <div class="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100">
            {gettext("Practice exercises & random generators")}
          </h2>

          <p class="text-xs text-slate-600 dark:text-slate-400">
            {gettext("Solve fixed exam-style problems or generate unlimited seeded instances.")}
          </p>
        </div>

        <.link
          id="topic-open-practice-hub"
          navigate={~p"/practice?topic=#{@topic.slug}&lang=#{@locale}"}
          class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:hover:border-teal-500"
        >
          <span>{gettext("Filter in Practice hub")}</span>
          <.icon name="hero-arrow-right-micro" class="size-4" />
        </.link>
      </div>
      <!-- Static Exercises -->
      <section :if={@topic.exercises != []} class="space-y-3">
        <h3 class="text-sm font-bold tracking-wide text-slate-700 uppercase dark:text-slate-300">
          {gettext("Static exercises")}
        </h3>

        <div class="grid gap-3.5 sm:grid-cols-2">
          <.link
            :for={ex <- @topic.exercises}
            id={"topic-practice-ex-#{ex.id}"}
            navigate={~p"/topics/#{@topic.slug}/practice/#{ex.id}?lang=#{@locale}"}
            class="group flex flex-col justify-between gap-3 rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
          >
            <div class="space-y-2">
              <div class="flex flex-wrap items-center gap-2">
                <.level_badge level={ex.level} /> <.minutes_badge minutes={ex.minutes} />
                <.exercise_type_badge type={ex.type} />
              </div>

              <h4 class="text-base font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                <.localized field={ex.title} locale={@locale} />
              </h4>
            </div>
          </.link>
        </div>
      </section>
      <!-- Random Generators -->
      <section :if={@topic.generators != []} class="space-y-3">
        <h3 class="text-sm font-bold tracking-wide text-slate-700 uppercase dark:text-slate-300">
          {gettext("Unlimited random generators")}
        </h3>

        <div class="grid gap-3.5 sm:grid-cols-2">
          <.link
            :for={gen <- @topic.generators}
            id={"topic-practice-gen-#{gen.id}"}
            navigate={~p"/topics/#{@topic.slug}/practice/gen/#{gen.id}?seed=1&lang=#{@locale}"}
            class="group flex flex-col justify-between gap-3 rounded-xl border border-teal-200 bg-teal-50/30 p-5 shadow-2xs transition hover:border-teal-500 hover:bg-teal-50/60 dark:border-teal-800/60 dark:bg-teal-950/20 dark:hover:border-teal-500"
          >
            <div class="space-y-2">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <div class="flex flex-wrap items-center gap-2">
                  <.level_badge level={gen.level} /> <.minutes_badge minutes={gen.minutes} />
                  <.exercise_type_badge type={gen.type} />
                </div>

                <span class="inline-flex items-center gap-1 rounded-full bg-teal-100 px-2 py-0.5 text-[11px] font-bold text-teal-800 dark:bg-teal-900/70 dark:text-teal-200">
                  <.icon name="hero-sparkles-micro" class="size-3" />
                  <span>{gettext("Generator")}</span>
                </span>
              </div>

              <h4 class="text-base font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                <.localized field={gen.title} locale={@locale} />
              </h4>
            </div>
          </.link>
        </div>
      </section>
    </div>
    """
  end

  # ==========================================================================
  # Tab 8: Code Lab Links for Topic
  # ==========================================================================

  def code_lab_tab(assigns) do
    code_exercises = Content.code_exercises(assigns.topic.slug)
    assigns = assign(assigns, :code_exercises, code_exercises)

    ~H"""
    <div id="panel-code-lab" class="space-y-6">
      <div class="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100">
            {gettext("Python Code Lab for this topic")}
          </h2>

          <p class="text-xs text-slate-600 dark:text-slate-400">
            {gettext(
              "Optional browser-only Python exercises with worked examples, automated tests, and Jupyter notebook export."
            )}
          </p>
        </div>

        <.link
          id="topic-open-code-lab-hub"
          navigate={~p"/code-lab?topic=#{@topic.slug}&lang=#{@locale}"}
          class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
        >
          <span>{gettext("Open Code Lab hub")}</span>
          <.icon name="hero-arrow-right-micro" class="size-4" />
        </.link>
      </div>

      <p
        :if={@code_exercises == []}
        class="rounded-xl border border-slate-200 bg-white p-6 text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400"
      >
        {gettext("No Code Lab exercises are published for this topic yet.")}
      </p>

      <div :if={@code_exercises != []} class="grid gap-3.5 sm:grid-cols-2">
        <%= for ex <- @code_exercises do %>
          <% passed? = get_in(@progress, ["code_lab", "#{ex.topic}/#{ex.id}", "passed"]) == true %>
          <article
            id={"topic-code-ex-#{ex.id}"}
            class="flex flex-col justify-between gap-3 rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
          >
            <div class="space-y-2">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <div class="flex flex-wrap items-center gap-1.5">
                  <.minutes_badge minutes={ex.minutes} />
                  <span
                    :for={pkg <- ex.packages}
                    class="nol-mono rounded bg-slate-100 px-1.5 py-0.5 text-[11px] font-medium text-slate-700 dark:bg-slate-800 dark:text-slate-300"
                  >
                    {pkg}
                  </span>
                </div>

                <span
                  :if={passed?}
                  class="inline-flex items-center gap-1 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-semibold text-emerald-800 dark:bg-emerald-950/70 dark:text-emerald-300"
                >
                  <.icon name="hero-check-circle-micro" class="size-3" />
                  <span>{gettext("Passed")}</span>
                </span>
              </div>

              <.link
                id={"topic-code-link-#{ex.id}"}
                navigate={~p"/code-lab/#{ex.topic}/#{ex.id}?lang=#{@locale}"}
                class="block text-base font-semibold text-slate-900 hover:text-teal-700 dark:text-slate-100 dark:hover:text-teal-300"
              >
                <.localized field={ex.title} locale={@locale} />
              </.link>

              <.md
                id={"topic-code-goal-#{ex.id}"}
                content={ex.goal_html}
                locale={@locale}
                compact={true}
                class="text-xs text-slate-600 dark:text-slate-400"
              />
            </div>

            <div class="flex items-center justify-between border-t border-slate-100 pt-3 dark:border-slate-800">
              <a
                href={Content.notebook_path(ex, @locale)}
                download
                class="inline-flex items-center gap-1 text-xs font-semibold text-slate-600 hover:text-teal-700 dark:text-slate-400 dark:hover:text-teal-300"
              >
                <.icon name="hero-arrow-down-tray-micro" class="size-3.5" /> <span>.ipynb</span>
              </a>

              <.link
                navigate={~p"/code-lab/#{ex.topic}/#{ex.id}?lang=#{@locale}"}
                class="inline-flex items-center gap-1 text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400"
              >
                <span>{gettext("Open exercise")}</span>
                <.icon name="hero-arrow-right-micro" class="size-3.5" />
              </.link>
            </div>
          </article>
        <% end %>
      </div>
    </div>
    """
  end
end
