defmodule NetLabWeb.PracticeHubLive do
  @moduledoc """
  Cross-topic Practice Hub (`/practice`) listing all static exercises and unlimited
  seeded problem generators across ready topics, with URL-persisted filters for:
    * `topic` (`"all"` or ready topic slug)
    * `level` (`"all"`, `"1"`, `"2"`, `"3"`)
    * `type` (`"all"`, `"formulation"`, `"trace"`, `"compute"`, `"concept"`)
    * `status` (`"all"`, `"new"`, `"failed"`, `"solved"`)
  """
  use NetLabWeb, :live_view

  alias NetLab.{Content, Progress}

  @valid_levels ~w(all 1 2 3)
  @valid_types ~w(all formulation trace compute concept)
  @valid_statuses ~w(all new failed solved)
  @valid_sorts ~w(course weak)

  @impl true
  def mount(_params, _session, socket) do
    topics = Content.topics()
    topic_slugs = MapSet.new(topics, & &1.slug)
    catalog = build_catalog(topics)

    socket =
      socket
      |> assign(:topics, topics)
      |> assign(:topic_slugs, topic_slugs)
      |> assign(:catalog, catalog)
      |> assign(:filters, %{
        topic: "all",
        level: "all",
        type: "all",
        status: "all",
        sort: "course"
      })
      |> assign(:filtered_items, catalog)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = %{
      topic: validate_topic_filter(params["topic"], socket.assigns.topic_slugs),
      level: validate_enum(params["level"], @valid_levels, "all"),
      type: validate_enum(params["type"], @valid_types, "all"),
      status: validate_enum(params["status"], @valid_statuses, "all"),
      sort: validate_enum(params["sort"], @valid_sorts, "course")
    }

    filtered = apply_filters(socket.assigns.catalog, filters, socket.assigns.progress)

    socket =
      socket
      |> assign(:filters, filters)
      |> assign(:filtered_items, filtered)
      |> assign(:page_title, gettext("Practice hub"))

    {:noreply, socket}
  end

  def on_progress_loaded(socket) do
    filtered =
      apply_filters(socket.assigns.catalog, socket.assigns.filters, socket.assigns.progress)

    assign(socket, :filtered_items, filtered)
  end

  @impl true
  def handle_event("filter_change", params, socket) do
    filters = %{
      topic: validate_topic_filter(params["topic"], socket.assigns.topic_slugs),
      level: validate_enum(params["level"], @valid_levels, "all"),
      type: validate_enum(params["type"], @valid_types, "all"),
      status: validate_enum(params["status"], @valid_statuses, "all"),
      sort: validate_enum(params["sort"], @valid_sorts, socket.assigns.filters.sort)
    }

    query = build_filter_query(filters, socket.assigns.locale)
    {:noreply, push_patch(socket, to: "/practice?" <> URI.encode_query(query))}
  end

  def handle_event("reset_filters", _params, socket) do
    {:noreply, push_patch(socket, to: ~p"/practice?lang=#{socket.assigns.locale}")}
  end

  # ==========================================================================
  # Catalog & Filtering Helpers
  # ==========================================================================

  defp build_catalog(topics) do
    Enum.flat_map(topics, fn topic ->
      static_items =
        Enum.map(topic.exercises, fn ex ->
          %{
            key: "#{topic.slug}/#{ex.id}",
            kind: :static,
            id: ex.id,
            topic_slug: topic.slug,
            topic_order: topic.order,
            topic_title: topic.title,
            title: ex.title,
            type: ex.type,
            type_str: Atom.to_string(ex.type),
            level: ex.level,
            level_str: Integer.to_string(ex.level),
            minutes: ex.minutes,
            parts_count: length(ex.parts)
          }
        end)

      gen_items =
        Enum.map(topic.generators, fn gen ->
          %{
            key: "#{topic.slug}/#{gen.id}",
            kind: :generated,
            id: gen.id,
            topic_slug: topic.slug,
            topic_order: topic.order,
            topic_title: topic.title,
            title: gen.title,
            type: gen.type,
            type_str: Atom.to_string(gen.type),
            level: gen.level,
            level_str: Integer.to_string(gen.level),
            minutes: gen.minutes,
            parts_count: length(gen.parts)
          }
        end)

      static_items ++ gen_items
    end)
  end

  defp apply_filters(catalog, filters, progress_doc) do
    filtered =
      Enum.filter(catalog, fn item ->
        info = Progress.item_status(progress_doc, item)

        (filters.topic == "all" or item.topic_slug == filters.topic) and
          (filters.level == "all" or item.level_str == filters.level) and
          (filters.type == "all" or item.type_str == filters.type) and
          (filters.status == "all" or info.status == filters.status)
      end)

    if filters.sort == "weak" do
      Progress.sort_weak_spots_first(filtered, progress_doc)
    else
      filtered
    end
  end

  defp validate_topic_filter(slug, valid_set) when is_binary(slug) do
    if slug == "all" or MapSet.member?(valid_set, slug), do: slug, else: "all"
  end

  defp validate_topic_filter(_, _), do: "all"

  defp validate_enum(val, allowed, fallback) when is_binary(val) do
    if val in allowed, do: val, else: fallback
  end

  defp validate_enum(_, _allowed, fallback), do: fallback

  defp build_filter_query(filters, locale) do
    [{"lang", locale}]
    |> maybe_put_q("topic", filters.topic)
    |> maybe_put_q("level", filters.level)
    |> maybe_put_q("type", filters.type)
    |> maybe_put_q("status", filters.status)
    |> maybe_put_sort(filters.sort)
  end

  defp maybe_put_q(acc, _k, "all"), do: acc
  defp maybe_put_q(acc, k, v), do: acc ++ [{k, v}]

  defp maybe_put_sort(acc, "course"), do: acc
  defp maybe_put_sort(acc, v), do: acc ++ [{"sort", v}]

  defp any_active_filter?(filters) do
    filters.topic != "all" or filters.level != "all" or filters.type != "all" or
      filters.status != "all" or filters.sort != "course"
  end

  defp item_href(%{kind: :static} = item, locale) do
    ~p"/topics/#{item.topic_slug}/practice/#{item.id}?lang=#{locale}"
  end

  defp item_href(%{kind: :generated} = item, locale) do
    ~p"/topics/#{item.topic_slug}/practice/gen/#{item.id}?seed=1&lang=#{locale}"
  end

  # ==========================================================================
  # Template
  # ==========================================================================

  @impl true
  def render(assigns) do
    static_count = Enum.count(assigns.filtered_items, &(&1.kind == :static))
    gen_count = Enum.count(assigns.filtered_items, &(&1.kind == :generated))

    assigns =
      assign(assigns,
        static_count: static_count,
        gen_count: gen_count,
        has_filter?: any_active_filter?(assigns.filters)
      )

    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div id="practice-hub-screen" class="space-y-8">
        <!-- Header & Filters Card -->
        <section class="space-y-6 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <div class="flex flex-wrap items-baseline justify-between gap-4">
            <div class="space-y-1">
              <p class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
                {gettext("Problem Bank & Random Generators")}
              </p>
              <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
                {gettext("Practice hub")}
              </h1>
            </div>

            <span class="nol-tabular text-xs font-medium text-slate-500 dark:text-slate-400">
              {gettext("%{static} static · %{gen} generators",
                static: @static_count,
                gen: @gen_count
              )}
            </span>
          </div>

          <form
            id="practice-hub-filters"
            phx-change="filter_change"
            class="grid gap-3 sm:grid-cols-2 lg:grid-cols-5"
          >
            <div>
              <label
                for="filter-topic"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Topic")}
              </label>
              <select
                id="filter-topic"
                name="topic"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="all" selected={@filters.topic == "all"}>
                  {gettext("All ready topics")}
                </option>
                <%= for t <- @topics do %>
                  <option value={t.slug} selected={@filters.topic == t.slug}>
                    {t.order}. {Content.t(t.title, @locale)}
                  </option>
                <% end %>
              </select>
            </div>

            <div>
              <label
                for="filter-level"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Level")}
              </label>
              <select
                id="filter-level"
                name="level"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="all" selected={@filters.level == "all"}>
                  {gettext("All levels")}
                </option>
                <option value="1" selected={@filters.level == "1"}>
                  1 · {gettext("Basic")}
                </option>
                <option value="2" selected={@filters.level == "2"}>
                  2 · {gettext("Exam level")}
                </option>
                <option value="3" selected={@filters.level == "3"}>
                  3 · {gettext("Challenge")}
                </option>
              </select>
            </div>

            <div>
              <label
                for="filter-type"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Problem type")}
              </label>
              <select
                id="filter-type"
                name="type"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="all" selected={@filters.type == "all"}>
                  {gettext("All types")}
                </option>
                <option value="formulation" selected={@filters.type == "formulation"}>
                  {gettext("Formulation")}
                </option>
                <option value="trace" selected={@filters.type == "trace"}>
                  {gettext("Algorithm trace")}
                </option>
                <option value="compute" selected={@filters.type == "compute"}>
                  {gettext("Computation")}
                </option>
                <option value="concept" selected={@filters.type == "concept"}>
                  {gettext("Concept")}
                </option>
              </select>
            </div>

            <div>
              <label
                for="filter-status"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Status")}
              </label>
              <select
                id="filter-status"
                name="status"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="all" selected={@filters.status == "all"}>
                  {gettext("All statuses")}
                </option>
                <option value="new" selected={@filters.status == "new"}>
                  {gettext("New")}
                </option>
                <option value="failed" selected={@filters.status == "failed"}>
                  {gettext("Needs review")}
                </option>
                <option value="solved" selected={@filters.status == "solved"}>
                  {gettext("Solved")}
                </option>
              </select>
            </div>

            <div>
              <label
                for="filter-sort"
                class="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-400"
              >
                {gettext("Order")}
              </label>
              <select
                id="filter-sort"
                name="sort"
                class="block w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 shadow-2xs focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-800 dark:text-slate-100"
              >
                <option value="course" selected={@filters.sort == "course"}>
                  {gettext("Course order")}
                </option>
                <option value="weak" selected={@filters.sort == "weak"}>
                  {gettext("Weak spots first")}
                </option>
              </select>
            </div>
          </form>

          <div :if={@has_filter?} class="flex items-center justify-end">
            <button
              type="button"
              id="reset-filters-btn"
              phx-click="reset_filters"
              class="inline-flex items-center gap-1 text-xs font-semibold text-teal-700 hover:text-teal-900 dark:text-teal-300 dark:hover:text-teal-200"
            >
              <.icon name="hero-x-mark-micro" class="size-4" />
              <span>{gettext("Clear filters")}</span>
            </button>
          </div>
        </section>

        <!-- Filtered Cards Grid -->
        <%= if @filtered_items == [] do %>
          <div
            id="practice-empty-state"
            class="rounded-2xl border border-slate-200 bg-white p-8 text-center text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400"
          >
            <p>{gettext("No problems match the selected filters.")}</p>
          </div>
        <% else %>
          <div class="grid gap-3.5 sm:grid-cols-2">
            <%= for item <- @filtered_items do %>
              <% status_info = Progress.item_status(@progress, item) %>
              <.link
                id={"hub-item-#{item.topic_slug}-#{item.id}"}
                navigate={item_href(item, @locale)}
                class="group flex h-full flex-col justify-between rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500 dark:focus-visible:ring-teal-400 dark:focus-visible:ring-offset-slate-950"
              >
                <div class="space-y-2.5">
                  <div class="flex flex-wrap items-center justify-between gap-2">
                    <span class="text-xs font-semibold text-slate-500 dark:text-slate-400">
                      {item.topic_order}. <.localized field={item.topic_title} locale={@locale} />
                    </span>
                    <div class="flex flex-wrap items-center gap-1.5">
                      <span
                        :if={status_info.status == "solved"}
                        class="inline-flex items-center gap-1 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-semibold text-emerald-800 ring-1 ring-emerald-600/20 ring-inset dark:bg-emerald-950/70 dark:text-emerald-300"
                      >
                        <.icon name="hero-check-circle-micro" class="size-3" />
                        <span>{gettext("Solved")}</span>
                      </span>
                      <span
                        :if={status_info.status == "failed"}
                        class="inline-flex items-center gap-1 rounded-full bg-amber-50 px-2 py-0.5 text-[11px] font-semibold text-amber-800 ring-1 ring-amber-600/20 ring-inset dark:bg-amber-950/70 dark:text-amber-300"
                      >
                        <span>
                          {gettext("Needs review · %{pct}%",
                            pct: round((status_info.score || 0.0) * 100)
                          )}
                        </span>
                      </span>
                      <span
                        :if={item.kind == :generated}
                        class="inline-flex items-center gap-1 rounded-full bg-teal-50 px-2 py-0.5 text-[11px] font-bold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950 dark:text-teal-300 dark:ring-teal-400/30"
                      >
                        <.icon name="hero-sparkles-micro" class="size-3" />
                        <span>{gettext("Generator")}</span>
                      </span>
                    </div>
                  </div>

                  <h2 class="text-base font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                    <.localized field={item.title} locale={@locale} />
                  </h2>
                </div>

                <div class="mt-4 flex flex-wrap items-center gap-2 border-t border-slate-100 pt-3 dark:border-slate-800">
                  <.level_badge level={item.level} />
                  <.minutes_badge minutes={item.minutes} />
                  <.exercise_type_badge type={item.type} />
                </div>
              </.link>
            <% end %>
          </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
