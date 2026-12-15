defmodule NetLabWeb.HomeLive do
  @moduledoc """
  Home screen listing all topics from `content/topics/index.yml` in course order,
  showing status (`ready` / `coming_soon`), bilingual switching, and rendered LaTeX notation.
  """
  use NetLabWeb, :live_view

  alias NetLab.{Content, Progress}

  @impl true
  def mount(_params, _session, socket) do
    entries = Content.index()
    ready_topics = Content.topics()
    topics_by_slug = Map.new(ready_topics, &{&1.slug, &1})

    socket =
      socket
      |> assign(:entries, entries)
      |> assign(:ready_topics, ready_topics)
      |> assign(:topics_by_slug, topics_by_slug)
      |> refresh_home_progress()

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    socket =
      socket
      |> assign(:page_title, gettext("Topics"))
      |> refresh_home_progress()

    {:noreply, socket}
  end

  def on_progress_loaded(socket) do
    refresh_home_progress(socket)
  end

  defp refresh_home_progress(socket) do
    summary = Progress.summarize(socket.assigns.progress, socket.assigns.ready_topics)
    resume = Progress.resolve_last_visited(socket.assigns.progress, socket.assigns.locale)

    socket
    |> assign(:summary, summary)
    |> assign(:resume_target, resume)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div class="space-y-10">
        <section class="rounded-2xl border border-slate-200 bg-white p-6 shadow-xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <div class="grid gap-6 lg:grid-cols-[1.35fr_1fr] lg:items-center">
            <div class="space-y-3">
              <p class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
                {gettext("Interactive Practice")}
              </p>
              <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
                {gettext("Network Optimization & Transportation Models")}
              </h1>
              <p class="text-sm leading-relaxed text-slate-600 sm:text-base dark:text-slate-300">
                {gettext(
                  "Practise model formulations, step-by-step algorithm traces, notation drills, and browser-based Python exercises."
                )}
              </p>
              <div class="flex flex-wrap items-center gap-2.5 pt-1">
                <.link
                  id="home-practice-hub-cta"
                  navigate={~p"/practice?lang=#{@locale}"}
                  class="inline-flex items-center gap-2 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 sm:text-sm dark:bg-teal-600 dark:hover:bg-teal-500"
                >
                  <span>{gettext("Open Practice hub")}</span>
                  <.icon name="hero-arrow-right-micro" class="size-4" />
                </.link>
                <.link
                  id="home-code-lab-cta"
                  navigate={~p"/code-lab?lang=#{@locale}"}
                  class="inline-flex items-center gap-2 rounded-lg border border-slate-300 bg-white px-4 py-2 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 sm:text-sm dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:hover:border-teal-500"
                >
                  <.icon
                    name="hero-code-bracket-micro"
                    class="size-4 text-teal-600 dark:text-teal-400"
                  />
                  <span>{gettext("Code Lab")}</span>
                </.link>
              </div>
            </div>

            <div
              id="home-formula-showcase"
              phx-hook="Math"
              class="nol-formula-block"
            >
              <p class="mb-2 text-xs font-medium text-slate-500 dark:text-slate-400">
                {gettext("Standard network model notation")}
              </p>
              <div class="overflow-x-auto text-sm text-slate-900 dark:text-slate-100">
                {"$$L(W) = \\sum_{i=1}^{p-1} d_{v_i v_{i+1}}, \\qquad i \\in \\arg\\min\\{\\, d(k) : k \\in R \\,\\}$$"}
              </div>
            </div>
          </div>
        </section>

        <!-- Continue Where You Left Off + Quick Actions -->
        <section aria-label={gettext("Study quick actions")} class="space-y-4">
          <.link
            :if={@resume_target}
            id="home-continue-card"
            navigate={@resume_target.href}
            class="group flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-teal-200 bg-teal-50/70 p-5 shadow-2xs transition hover:border-teal-500 hover:bg-teal-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-teal-800/70 dark:bg-teal-950/35 dark:hover:border-teal-400"
          >
            <div class="space-y-1">
              <p class="text-xs font-bold tracking-wider text-teal-800 uppercase dark:text-teal-300">
                {gettext("Continue where you left off")}
              </p>
              <p class="text-base font-semibold text-slate-900 group-hover:text-teal-800 dark:text-white dark:group-hover:text-teal-200">
                <%= if @resume_target.item_title do %>
                  <.localized field={@resume_target.item_title} locale={@locale} />
                  <span class="font-normal text-slate-600 dark:text-slate-400">
                    · <.localized field={@resume_target.topic_title} locale={@locale} />
                  </span>
                <% else %>
                  <.localized field={@resume_target.topic_title} locale={@locale} />
                <% end %>
              </p>
            </div>
            <span class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition group-hover:bg-teal-800 dark:bg-teal-600">
              <span>{gettext("Resume")}</span>
              <.icon name="hero-arrow-right-micro" class="size-4" />
            </span>
          </.link>

          <div id="home-quick-actions" class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            <.link
              id="quick-action-weak-spots"
              navigate={~p"/practice?sort=weak&lang=#{@locale}"}
              class="group rounded-xl border border-slate-200 bg-white p-4 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
            >
              <p class="text-xs font-semibold text-amber-700 uppercase dark:text-amber-400">
                {gettext("Weak spots")}
              </p>
              <p class="mt-1 text-sm font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                {gettext("Practise weak spots")}
              </p>
              <p class="mt-1 text-xs text-slate-500 dark:text-slate-400">
                {if @summary.weak_count > 0,
                  do:
                    ngettext(
                      "%{count} exercise needs review",
                      "%{count} exercises need review",
                      @summary.weak_count
                    ),
                  else: gettext("Lowest score or unseen first")}
              </p>
            </.link>

            <.link
              id="quick-action-exam"
              navigate={~p"/exam?lang=#{@locale}"}
              class="group rounded-xl border border-slate-200 bg-white p-4 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
            >
              <p class="text-xs font-semibold text-rose-700 uppercase dark:text-rose-400">
                {gettext("Timed mode")}
              </p>
              <p class="mt-1 text-sm font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                {gettext("Start exam simulation")}
              </p>
              <p class="nol-tabular mt-1 text-xs text-slate-500 dark:text-slate-400">
                {if @summary.exams != [],
                  do:
                    ngettext(
                      "%{count} exam completed",
                      "%{count} exams completed",
                      length(@summary.exams)
                    ),
                  else: gettext("10 mixed problems · 60 min")}
              </p>
            </.link>

            <.link
              id="quick-action-due-cards"
              navigate={~p"/flashcards?filter=due&lang=#{@locale}"}
              class="group rounded-xl border border-slate-200 bg-white p-4 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
            >
              <p class="text-xs font-semibold text-teal-700 uppercase dark:text-teal-400">
                {gettext("Spaced repetition")}
              </p>
              <p class="mt-1 text-sm font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                {gettext("Cards due today")}
              </p>
              <p
                id="home-due-cards-count"
                class="nol-tabular mt-1 text-xs text-slate-500 dark:text-slate-400"
              >
                {gettext("%{due} of %{total} cards ready for review",
                  due: @summary.cards_due_today,
                  total: @summary.cards_total
                )}
              </p>
            </.link>

            <.link
              id="quick-action-progress"
              navigate={~p"/progress?lang=#{@locale}"}
              class="group rounded-xl border border-slate-200 bg-white p-4 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
            >
              <p class="text-xs font-semibold text-indigo-700 uppercase dark:text-indigo-400">
                {gettext("Overview")}
              </p>
              <p class="mt-1 text-sm font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                {gettext("Your progress")}
              </p>
              <p
                id="home-progress-summary"
                class="nol-tabular mt-1 text-xs text-slate-500 dark:text-slate-400"
              >
                {gettext("%{solved} of %{total} exercises solved",
                  solved: @summary.exercises_solved,
                  total: @summary.exercises_total
                )}
              </p>
            </.link>
          </div>
        </section>

        <section aria-labelledby="topics-heading" class="space-y-4">
          <div class="flex items-baseline justify-between gap-4">
            <h2
              id="topics-heading"
              class="text-lg font-semibold tracking-tight text-slate-900 sm:text-xl dark:text-slate-100"
            >
              {gettext("Topics")}
            </h2>
            <span class="nol-tabular text-xs font-medium text-slate-500 dark:text-slate-400">
              {gettext("%{ready} of %{total} ready",
                ready: map_size(@topics_by_slug),
                total: length(@entries)
              )}
            </span>
          </div>

          <ol class="grid gap-3 sm:grid-cols-2">
            <li :for={entry <- @entries} id={"topic-item-#{entry.slug}"}>
              <.topic_card
                entry={entry}
                topic={Map.get(@topics_by_slug, entry.slug)}
                topic_progress={Map.get(@summary.by_slug, entry.slug)}
                locale={@locale}
              />
            </li>
          </ol>
        </section>
      </div>
    </Layouts.app>
    """
  end

  attr :entry, NetLab.Content.TopicEntry, required: true
  attr :topic, NetLab.Content.Topic, default: nil
  attr :topic_progress, :map, default: nil
  attr :locale, :string, required: true

  defp topic_card(%{entry: %{status: :ready}} = assigns) do
    ~H"""
    <.link
      id={"topic-link-#{@entry.slug}"}
      navigate={~p"/topics/#{@entry.slug}/essentials?lang=#{@locale}"}
      class="group flex h-full flex-col justify-between rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500 dark:focus-visible:ring-teal-400 dark:focus-visible:ring-offset-slate-950"
    >
      <div class="space-y-2.5">
        <div class="flex items-center justify-between gap-2">
          <span class="nol-mono inline-flex size-6 items-center justify-center rounded-md bg-teal-50 text-xs font-bold text-teal-800 dark:bg-teal-950 dark:text-teal-300">
            {@entry.order}
          </span>
          <.status_badge status={:ready} />
        </div>

        <h3 class="text-base font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
          <.localized field={@entry.title} locale={@locale} />
        </h3>

        <.md
          :if={@topic}
          id={"topic-summary-#{@entry.slug}"}
          content={@topic.summary_html}
          locale={@locale}
          class="text-xs leading-relaxed text-slate-600 dark:text-slate-400"
        />
      </div>

      <div
        :if={@topic}
        class="mt-4 space-y-2.5 border-t border-slate-100 pt-3 text-xs text-slate-500 dark:border-slate-800 dark:text-slate-400"
      >
        <div
          :if={@topic_progress && @topic_progress.exercises_total > 0}
          class="flex items-center gap-2"
        >
          <div class="h-1.5 flex-1 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800">
            <div
              class="h-full rounded-full bg-teal-600 transition-all dark:bg-teal-400"
              style={
                "width: #{round(@topic_progress.exercises_solved / max(@topic_progress.exercises_total, 1) * 100)}%"
              }
            />
          </div>
          <span class="nol-mono text-[11px] font-semibold text-slate-600 dark:text-slate-300">
            {gettext("%{solved}/%{total} solved",
              solved: @topic_progress.exercises_solved,
              total: @topic_progress.exercises_total
            )}
          </span>
        </div>

        <div class="flex flex-wrap items-center gap-3">
          <span>
            {ngettext(
              "%{count} exercise",
              "%{count} exercises",
              length(@topic.exercises)
            )}
          </span>
          <span aria-hidden="true">·</span>
          <span>
            {ngettext(
              "%{count} notation item",
              "%{count} notation items",
              length(@topic.notation)
            )}
          </span>
          <span aria-hidden="true">·</span>
          <span>
            {ngettext(
              "%{count} flashcard",
              "%{count} flashcards",
              length(@topic.flashcards)
            )}
          </span>
        </div>
      </div>
    </.link>
    """
  end

  defp topic_card(assigns) do
    ~H"""
    <div class="flex h-full flex-col justify-between rounded-xl border border-slate-200/80 bg-slate-50/60 p-5 opacity-80 dark:border-slate-800/80 dark:bg-slate-900/40">
      <div class="space-y-2.5">
        <div class="flex items-center justify-between gap-2">
          <span class="nol-mono inline-flex size-6 items-center justify-center rounded-md bg-slate-200/70 text-xs font-semibold text-slate-600 dark:bg-slate-800 dark:text-slate-400">
            {@entry.order}
          </span>
          <.status_badge status={:coming_soon} />
        </div>

        <h3 class="text-base font-medium text-slate-700 dark:text-slate-300">
          <.localized field={@entry.title} locale={@locale} />
        </h3>
      </div>
    </div>
    """
  end
end
