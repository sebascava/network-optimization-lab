defmodule NetLabWeb.CodeLabHubLive do
  @moduledoc """
  Code Lab Hub (`/code-lab`, `docs/CODE_LAB.md`, `docs/ROADMAP.md` F5) listing all
  browser-executed Python exercises across ready topics, with URL-persisted filters
  by topic, level (`use`, `complete`, `scale`), and completion status, plus direct
  Jupyter notebook (`.ipynb`) downloads.
  """
  use NetLabWeb, :live_view

  alias NetLab.Content

  @valid_levels ~w(all use complete scale)
  @valid_statuses ~w(all passed unsolved)

  @impl true
  def mount(_params, _session, socket) do
    topics = Content.topics()
    topics_by_slug = Map.new(topics, &{&1.slug, &1})
    topic_slugs = MapSet.new(topics, & &1.slug)
    exercises = Content.code_exercises()

    socket =
      socket
      |> assign(:topics, topics)
      |> assign(:topics_by_slug, topics_by_slug)
      |> assign(:topic_slugs, topic_slugs)
      |> assign(:exercises, exercises)
      |> assign(:filters, %{topic: "all", level: "all", status: "all"})
      |> assign(:filtered_exercises, exercises)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = %{
      topic: validate_topic(params["topic"], socket.assigns.topic_slugs),
      level: validate_enum(params["level"], @valid_levels, "all"),
      status: validate_enum(params["status"], @valid_statuses, "all")
    }

    filtered = apply_filters(socket.assigns.exercises, filters, socket.assigns.progress)

    socket =
      socket
      |> assign(:filters, filters)
      |> assign(:filtered_exercises, filtered)
      |> assign(:page_title, gettext("Code Lab"))

    {:noreply, socket}
  end

  def on_progress_loaded(socket) do
    filtered =
      apply_filters(socket.assigns.exercises, socket.assigns.filters, socket.assigns.progress)

    assign(socket, :filtered_exercises, filtered)
  end

  @impl true
  def handle_event("filter_change", params, socket) do
    filters = %{
      topic: validate_topic(params["topic"], socket.assigns.topic_slugs),
      level: validate_enum(params["level"], @valid_levels, "all"),
      status: validate_enum(params["status"], @valid_statuses, "all")
    }

    query =
      [{"lang", socket.assigns.locale}]
      |> maybe_put("topic", filters.topic)
      |> maybe_put("level", filters.level)
      |> maybe_put("status", filters.status)
      |> URI.encode_query()

    {:noreply, push_patch(socket, to: "/code-lab?#{query}")}
  end

  def handle_event("reset_filters", _params, socket) do
    {:noreply, push_patch(socket, to: ~p"/code-lab?lang=#{socket.assigns.locale}")}
  end

  # ==========================================================================
  # Helpers
  # ==========================================================================

  defp apply_filters(exercises, filters, progress) do
    Enum.filter(exercises, fn ex ->
      passed? = passed?(progress, ex)

      (filters.topic == "all" or ex.topic == filters.topic) and
        (filters.level == "all" or Atom.to_string(ex.level) == filters.level) and
        (filters.status == "all" or
           (filters.status == "passed" and passed?) or
           (filters.status == "unsolved" and not passed?))
    end)
  end

  defp passed?(progress, ex) do
    get_in(progress, ["code_lab", "#{ex.topic}/#{ex.id}", "passed"]) == true
  end

  defp solution_viewed?(progress, ex) do
    get_in(progress, ["code_lab", "#{ex.topic}/#{ex.id}", "solution_viewed"]) == true
  end

  defp validate_topic(slug, valid_set) when is_binary(slug) do
    if slug == "all" or MapSet.member?(valid_set, slug), do: slug, else: "all"
  end

  defp validate_topic(_, _), do: "all"

  defp validate_enum(val, allowed, fallback) when is_binary(val) do
    if val in allowed, do: val, else: fallback
  end

  defp validate_enum(_, _, fallback), do: fallback

  defp maybe_put(acc, _k, "all"), do: acc
  defp maybe_put(acc, k, v), do: acc ++ [{k, v}]

  defp level_label(:use), do: gettext("Use library")
  defp level_label(:complete), do: gettext("Implement")
  defp level_label(:scale), do: gettext("Scale & compare")
  defp level_label(other), do: to_string(other)

  # ==========================================================================
  # Render
  # ==========================================================================

  @impl true
  def render(assigns) do
    passed_total = Enum.count(assigns.exercises, &passed?(assigns.progress, &1))

    has_filter? =
      assigns.filters.topic != "all" or assigns.filters.level != "all" or
        assigns.filters.status != "all"

    assigns =
      assigns
      |> assign(:passed_total, passed_total)
      |> assign(:has_filter?, has_filter?)

    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div id="code-lab-hub-screen" class="space-y-8">
        <!-- Header & Filters -->
        <section class="space-y-6 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <div class="flex flex-wrap items-start justify-between gap-4">
            <div class="space-y-1.5">
              <p class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
                {gettext("Browser Python · Pyodide Web Worker")}
              </p>
              <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
                {gettext("Code Lab")}
              </h1>
              <p class="max-w-2xl text-sm text-slate-600 dark:text-slate-300">
                {gettext(
                  "Optional Python exercises that run entirely in your browser. Every exercise starts with a runnable worked example and exports to a Jupyter notebook."
                )}
              </p>
            </div>

            <div class="rounded-xl border border-slate-200 bg-slate-50 px-4 py-2.5 text-right dark:border-slate-800 dark:bg-slate-950/50">
              <p class="text-[11px] font-semibold tracking-wide text-slate-500 uppercase dark:text-slate-400">
                {gettext("Completed")}
              </p>
              <p
                id="code-lab-hub-passed"
                class="nol-mono text-lg font-bold text-teal-700 dark:text-teal-400"
              >
                {@passed_total} / {length(@exercises)}
              </p>
            </div>
          </div>

          <form
            id="code-lab-hub-filters"
            phx-change="filter_change"
            class="grid gap-3 sm:grid-cols-3"
          >
            <div>
              <label
                for="code-filter-topic"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Topic")}
              </label>
              <select
                id="code-filter-topic"
                name="topic"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="all" selected={@filters.topic == "all"}>
                  {gettext("All ready topics")}
                </option>
                <option :for={t <- @topics} value={t.slug} selected={@filters.topic == t.slug}>
                  {t.order}. {Content.t(t.title, @locale)}
                </option>
              </select>
            </div>

            <div>
              <label
                for="code-filter-level"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Level")}
              </label>
              <select
                id="code-filter-level"
                name="level"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="all" selected={@filters.level == "all"}>
                  {gettext("All levels")}
                </option>
                <option value="use" selected={@filters.level == "use"}>
                  {gettext("Use library")}
                </option>
                <option value="complete" selected={@filters.level == "complete"}>
                  {gettext("Implement")}
                </option>
                <option value="scale" selected={@filters.level == "scale"}>
                  {gettext("Scale & compare")}
                </option>
              </select>
            </div>

            <div>
              <label
                for="code-filter-status"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Status")}
              </label>
              <select
                id="code-filter-status"
                name="status"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="all" selected={@filters.status == "all"}>
                  {gettext("All statuses")}
                </option>
                <option value="unsolved" selected={@filters.status == "unsolved"}>
                  {gettext("Not yet passed")}
                </option>
                <option value="passed" selected={@filters.status == "passed"}>
                  {gettext("Passed")}
                </option>
              </select>
            </div>
          </form>

          <div :if={@has_filter?} class="flex items-center justify-end">
            <button
              id="code-reset-filters-btn"
              type="button"
              phx-click="reset_filters"
              class="inline-flex items-center gap-1 text-xs font-semibold text-teal-700 hover:text-teal-900 dark:text-teal-300"
            >
              <.icon name="hero-x-mark-micro" class="size-4" />
              <span>{gettext("Clear filters")}</span>
            </button>
          </div>
        </section>

        <!-- Exercise Cards Grid -->
        <%= if @filtered_exercises == [] do %>
          <div
            id="code-lab-empty"
            class="rounded-2xl border border-slate-200 bg-white p-8 text-center text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400"
          >
            {gettext("No Code Lab exercises match the selected filters.")}
          </div>
        <% else %>
          <div class="grid gap-4 sm:grid-cols-2">
            <%= for ex <- @filtered_exercises do %>
              <% topic = Map.get(@topics_by_slug, ex.topic) %>
              <% is_passed? = passed?(@progress, ex) %>
              <% viewed_sol? = solution_viewed?(@progress, ex) %>
              <article
                id={"code-card-#{ex.topic}-#{ex.id}"}
                class="flex flex-col justify-between rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
              >
                <div class="space-y-2.5">
                  <div class="flex flex-wrap items-center justify-between gap-2">
                    <span :if={topic} class="text-xs font-semibold text-slate-500 dark:text-slate-400">
                      {topic.order}. <.localized field={topic.title} locale={@locale} />
                    </span>
                    <div class="flex flex-wrap items-center gap-1.5">
                      <span
                        :if={is_passed?}
                        class="inline-flex items-center gap-1 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-semibold text-emerald-800 ring-1 ring-emerald-600/20 ring-inset dark:bg-emerald-950/70 dark:text-emerald-300"
                      >
                        <.icon name="hero-check-circle-micro" class="size-3" />
                        <span>{gettext("Passed")}</span>
                      </span>
                      <span
                        :if={viewed_sol? and not is_passed?}
                        class="inline-flex items-center rounded-full bg-amber-50 px-2 py-0.5 text-[11px] font-semibold text-amber-800 dark:bg-amber-950/70 dark:text-amber-300"
                      >
                        {gettext("Solution viewed")}
                      </span>
                    </div>
                  </div>

                  <.link
                    id={"code-link-#{ex.topic}-#{ex.id}"}
                    navigate={~p"/code-lab/#{ex.topic}/#{ex.id}?lang=#{@locale}"}
                    class="block text-base font-semibold text-slate-900 hover:text-teal-700 focus:outline-none focus-visible:underline dark:text-slate-100 dark:hover:text-teal-300"
                  >
                    <.localized field={ex.title} locale={@locale} />
                  </.link>

                  <.md
                    id={"code-goal-preview-#{ex.topic}-#{ex.id}"}
                    content={ex.goal_html}
                    locale={@locale}
                    compact={true}
                    class="text-xs text-slate-600 dark:text-slate-400"
                  />
                </div>

                <div class="mt-4 flex flex-wrap items-center justify-between gap-2 border-t border-slate-100 pt-3 dark:border-slate-800">
                  <div class="flex flex-wrap items-center gap-1.5">
                    <span class="rounded-full bg-indigo-50 px-2.5 py-0.5 text-xs font-semibold text-indigo-800 dark:bg-indigo-950/70 dark:text-indigo-300">
                      {level_label(ex.level)}
                    </span>
                    <.minutes_badge minutes={ex.minutes} />
                    <span
                      :for={pkg <- ex.packages}
                      class="nol-mono rounded bg-slate-100 px-1.5 py-0.5 text-[11px] font-medium text-slate-700 dark:bg-slate-800 dark:text-slate-300"
                    >
                      {pkg}
                    </span>
                  </div>

                  <div class="flex items-center gap-2">
                    <a
                      href={Content.notebook_path(ex, @locale)}
                      download
                      title={gettext("Download Jupyter notebook (.ipynb)")}
                      class="inline-flex items-center gap-1 rounded-md border border-slate-200 bg-slate-50 px-2 py-1 text-[11px] font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300"
                    >
                      <.icon name="hero-arrow-down-tray-micro" class="size-3.5" />
                      <span>.ipynb</span>
                    </a>
                    <.link
                      navigate={~p"/code-lab/#{ex.topic}/#{ex.id}?lang=#{@locale}"}
                      class="inline-flex items-center gap-1 text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400"
                    >
                      <span>{gettext("Open")}</span>
                      <.icon name="hero-arrow-right-micro" class="size-3.5" />
                    </.link>
                  </div>
                </div>
              </article>
            <% end %>
          </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
