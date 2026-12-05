defmodule NetLabWeb.HomeLive do
  @moduledoc """
  Home screen listing all topics from `content/topics/index.yml` in course order,
  showing status (`ready` / `coming_soon`), bilingual switching, and rendered LaTeX notation.
  """
  use NetLabWeb, :live_view

  alias NetLab.Content

  @impl true
  def mount(_params, _session, socket) do
    entries = Content.index()
    topics_by_slug = Map.new(Content.topics(), &{&1.slug, &1})

    socket =
      socket
      |> assign(:entries, entries)
      |> assign(:topics_by_slug, topics_by_slug)

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    {:noreply, assign(socket, :page_title, gettext("Topics"))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} locale={@locale} current_path={@current_path}>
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
            </div>

            <div
              id="home-formula-showcase"
              phx-hook="Math"
              class="rounded-xl border border-slate-200/90 bg-slate-50/90 p-4 sm:p-5 dark:border-slate-800 dark:bg-slate-950/70"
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

        <section aria-labelledby="topics-heading" class="space-y-4">
          <div class="flex items-baseline justify-between gap-4">
            <h2
              id="topics-heading"
              class="text-lg font-semibold tracking-tight text-slate-900 sm:text-xl dark:text-slate-100"
            >
              {gettext("Topics")}
            </h2>
            <span class="text-xs font-medium text-slate-500 dark:text-slate-400">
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
  attr :locale, :string, required: true

  defp topic_card(%{entry: %{status: :ready}} = assigns) do
    {title, fallback?} = Content.t_with_fallback(assigns.entry.title, assigns.locale)

    {summary_html, summary_fallback?} =
      if assigns.topic do
        Content.t_with_fallback(assigns.topic.summary_html, assigns.locale)
      else
        {nil, false}
      end

    assigns =
      assigns
      |> assign(:title_text, title)
      |> assign(:title_fallback?, fallback?)
      |> assign(:summary_html, summary_html)
      |> assign(:summary_fallback?, summary_fallback?)

    ~H"""
    <.link
      id={"topic-link-#{@entry.slug}"}
      patch={~p"/?lang=#{@locale}"}
      class="group flex h-full flex-col justify-between rounded-xl border border-teal-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-teal-900/70 dark:bg-slate-900 dark:hover:border-teal-500"
    >
      <div class="space-y-2.5">
        <div class="flex items-center justify-between gap-2">
          <span class="inline-flex size-6 items-center justify-center rounded-md bg-teal-50 text-xs font-bold text-teal-800 dark:bg-teal-950 dark:text-teal-300">
            {@entry.order}
          </span>
          <span class="inline-flex items-center gap-1 rounded-full bg-teal-50 px-2.5 py-0.5 text-xs font-semibold text-teal-800 dark:bg-teal-950 dark:text-teal-300">
            <span class="size-1.5 rounded-full bg-teal-600 dark:bg-teal-400" aria-hidden="true" />
            {gettext("Ready")}
          </span>
        </div>

        <h3 class="text-base font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
          {@title_text}
          <.en_fallback_badge :if={@title_fallback?} />
        </h3>

        <div
          :if={@summary_html}
          id={"topic-summary-#{@entry.slug}"}
          phx-hook="Math"
          class="text-xs leading-relaxed text-slate-600 dark:text-slate-400"
        >
          {raw(@summary_html)}
          <.en_fallback_badge :if={@summary_fallback?} />
        </div>
      </div>

      <div
        :if={@topic}
        class="mt-4 flex flex-wrap items-center gap-3 border-t border-slate-100 pt-3 text-xs text-slate-500 dark:border-slate-800 dark:text-slate-400"
      >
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
    </.link>
    """
  end

  defp topic_card(assigns) do
    {title, fallback?} = Content.t_with_fallback(assigns.entry.title, assigns.locale)

    assigns =
      assigns
      |> assign(:title_text, title)
      |> assign(:title_fallback?, fallback?)

    ~H"""
    <div
      aria-disabled="true"
      class="flex h-full flex-col justify-between rounded-xl border border-slate-200/80 bg-slate-50/60 p-5 opacity-80 dark:border-slate-800/80 dark:bg-slate-900/40"
    >
      <div class="space-y-2.5">
        <div class="flex items-center justify-between gap-2">
          <span class="inline-flex size-6 items-center justify-center rounded-md bg-slate-200/70 text-xs font-semibold text-slate-600 dark:bg-slate-800 dark:text-slate-400">
            {@entry.order}
          </span>
          <span class="inline-flex items-center rounded-full bg-slate-200/70 px-2.5 py-0.5 text-xs font-medium text-slate-600 dark:bg-slate-800 dark:text-slate-400">
            {gettext("Coming soon")}
          </span>
        </div>

        <h3 class="text-base font-medium text-slate-700 dark:text-slate-300">
          {@title_text}
          <.en_fallback_badge :if={@title_fallback?} />
        </h3>
      </div>
    </div>
    """
  end

  defp en_fallback_badge(assigns) do
    ~H"""
    <span
      title={gettext("Shown in English (Spanish translation pending)")}
      class="ml-1.5 inline-flex items-center rounded bg-amber-100 px-1.5 py-0.5 text-[10px] font-bold tracking-wide text-amber-800 uppercase dark:bg-amber-950 dark:text-amber-300"
    >
      EN
    </span>
    """
  end
end
