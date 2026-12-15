defmodule NetLabWeb.Layouts do
  @moduledoc """
  Application root and LiveView layouts.
  """
  use NetLabWeb, :html

  embed_templates "layouts/*"

  @doc """
  Renders the main application shell with header, language switch, theme toggle,
  and main content area.
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :locale, :string, default: "en", doc: "active UI and content locale"
  attr :current_path, :string, default: "/", doc: "current request path for language switching"
  attr :progress_notice, :any, default: nil, doc: "migration or corruption reset banner state"

  attr :current_scope, :map,
    default: nil,
    doc: "the current scope"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <div class="min-h-screen flex flex-col">
      <header class="sticky top-0 z-30 border-b border-slate-200/80 bg-white/90 backdrop-blur-md dark:border-slate-800 dark:bg-slate-900/90">
        <div class="mx-auto flex max-w-5xl items-center justify-between gap-4 px-4 py-3 sm:px-6 lg:px-8">
          <.link
            navigate={~p"/?lang=#{@locale}"}
            class="group flex items-center gap-2.5 rounded-lg focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600"
          >
            <span
              aria-hidden="true"
              class="flex size-8 items-center justify-center rounded-lg bg-teal-700 text-white shadow-xs transition-transform group-hover:scale-105 dark:bg-teal-600"
            >
              <svg
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                stroke-width="2"
                class="size-4"
              >
                <circle cx="5" cy="12" r="2.5" />
                <circle cx="12" cy="5" r="2.5" />
                <circle cx="19" cy="12" r="2.5" />
                <circle cx="12" cy="19" r="2.5" />
                <path d="M7 10.5L10 6.5M14 6.5L17 10.5M7 13.5L10 17.5M14 17.5L17 13.5M7.5 12H16.5" />
              </svg>
            </span>
            <span class="text-sm font-semibold tracking-tight text-slate-900 sm:text-base dark:text-slate-100">
              {gettext("Network Optimization Lab")}
            </span>
          </.link>

          <div class="flex items-center gap-3 sm:gap-4">
            <nav aria-label={gettext("Main navigation")} class="flex items-center gap-1 sm:gap-2">
              <.link
                navigate={~p"/?lang=#{@locale}"}
                class="rounded-md px-2.5 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-100 hover:text-teal-800 sm:text-sm dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-teal-300"
              >
                {gettext("Topics")}
              </.link>
              <.link
                id="nav-practice-hub"
                navigate={~p"/practice?lang=#{@locale}"}
                class="rounded-md px-2.5 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-100 hover:text-teal-800 sm:text-sm dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-teal-300"
              >
                {gettext("Practice")}
              </.link>
              <.link
                id="nav-exam"
                navigate={~p"/exam?lang=#{@locale}"}
                class="rounded-md px-2.5 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-100 hover:text-teal-800 sm:text-sm dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-teal-300"
              >
                {gettext("Exam")}
              </.link>
              <.link
                id="nav-flashcards"
                navigate={~p"/flashcards?lang=#{@locale}"}
                class="rounded-md px-2.5 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-100 hover:text-teal-800 sm:text-sm dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-teal-300"
              >
                {gettext("Flashcards")}
              </.link>
              <.link
                id="nav-code-lab"
                navigate={~p"/code-lab?lang=#{@locale}"}
                class="rounded-md px-2.5 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-100 hover:text-teal-800 sm:text-sm dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-teal-300"
              >
                {gettext("Code Lab")}
              </.link>
              <.link
                id="nav-progress"
                navigate={~p"/progress?lang=#{@locale}"}
                class="rounded-md px-2.5 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-100 hover:text-teal-800 sm:text-sm dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-teal-300"
              >
                {gettext("Progress")}
              </.link>
            </nav>
            <.lang_switch locale={@locale} current_path={@current_path} />
            <.theme_toggle />
          </div>
        </div>
      </header>

      <div id="nol-progress-sync" phx-hook="Progress" class="hidden" aria-hidden="true"></div>

      <main class="flex-1 px-4 py-8 sm:px-6 sm:py-12 lg:px-8">
        <div class="mx-auto max-w-5xl space-y-6">
          <.progress_notice_banner :if={@progress_notice} notice={@progress_notice} />
          <div>
            {render_slot(@inner_block)}
          </div>
        </div>
      </main>

      <footer class="border-t border-slate-200/80 py-6 text-center text-xs text-slate-500 dark:border-slate-800/80 dark:text-slate-400">
        <div class="mx-auto max-w-5xl px-4 sm:px-6 lg:px-8">
          {gettext("Practice lab for network optimization and transportation models.")}
        </div>
      </footer>

      <.flash_group flash={@flash} />
    </div>
    """
  end

  attr :notice, :map, required: true

  defp progress_notice_banner(assigns) do
    ~H"""
    <div
      id="progress-notice-banner"
      role="status"
      aria-live="polite"
      class={[
        "flex items-start justify-between gap-4 rounded-xl border border-l-4 p-4 shadow-2xs",
        if(@notice.kind == :corrupt_reset,
          do:
            "border-amber-300/80 border-l-amber-600 bg-amber-50/90 text-amber-950 dark:border-amber-800/70 dark:border-l-amber-500 dark:bg-amber-950/45 dark:text-amber-100",
          else:
            "border-indigo-200 border-l-indigo-600 bg-indigo-50/80 text-indigo-950 dark:border-indigo-800/70 dark:border-l-indigo-400 dark:bg-indigo-950/45 dark:text-indigo-100"
        )
      ]}
    >
      <div class="flex items-start gap-3">
        <.icon
          name={
            if(@notice.kind == :corrupt_reset,
              do: "hero-exclamation-triangle-mini",
              else: "hero-arrow-path-mini"
            )
          }
          class={[
            "mt-0.5 size-5 shrink-0",
            if(@notice.kind == :corrupt_reset,
              do: "text-amber-700 dark:text-amber-400",
              else: "text-indigo-700 dark:text-indigo-400"
            )
          ]}
        />
        <div class="space-y-1 text-xs sm:text-sm">
          <p :if={@notice.kind == :corrupt_reset} class="font-semibold">
            {gettext("Stored progress data was corrupted and has been reset to a clean document.")}
          </p>
          <p
            :if={@notice.kind == :corrupt_reset && @notice.backup_key}
            class="text-amber-900/90 dark:text-amber-200/90"
          >
            {gettext("A backup copy of the raw data was saved in browser storage under key:")}
            <code class="nol-mono ml-1 rounded bg-amber-100 px-1.5 py-0.5 text-xs font-semibold dark:bg-amber-900/70">
              {@notice.backup_key}
            </code>
          </p>
          <p :if={@notice.kind == :migrated} class="font-semibold">
            {gettext(
              "Your saved progress was migrated from version %{ver} to the latest format (v1).",
              ver: @notice.from_version || 0
            )}
          </p>
        </div>
      </div>

      <button
        type="button"
        id="dismiss-progress-notice"
        phx-click="progress:dismiss_notice"
        aria-label={gettext("Dismiss notification")}
        class="rounded-lg p-1 text-current/70 transition hover:bg-black/5 hover:text-current focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:hover:bg-white/10"
      >
        <.icon name="hero-x-mark-mini" class="size-4" />
      </button>
    </div>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div
      role="group"
      aria-label={gettext("Color theme")}
      class="inline-flex items-center rounded-lg border border-slate-200 bg-slate-100 p-0.5 dark:border-slate-700 dark:bg-slate-800"
    >
      <button
        type="button"
        aria-label={gettext("System theme")}
        class="rounded-md p-1.5 text-slate-600 transition-colors hover:text-slate-900 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-400 dark:hover:text-slate-100 [[data-theme-source=system]_&]:bg-white [[data-theme-source=system]_&]:text-teal-800 [[data-theme-source=system]_&]:shadow-2xs dark:[[data-theme-source=system]_&]:bg-slate-900 dark:[[data-theme-source=system]_&]:text-teal-300"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4" />
      </button>

      <button
        type="button"
        aria-label={gettext("Light theme")}
        class="rounded-md p-1.5 text-slate-600 transition-colors hover:text-slate-900 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-400 dark:hover:text-slate-100 [[data-theme-source=user][data-theme=light]_&]:bg-white [[data-theme-source=user][data-theme=light]_&]:text-teal-800 [[data-theme-source=user][data-theme=light]_&]:shadow-2xs"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4" />
      </button>

      <button
        type="button"
        aria-label={gettext("Dark theme")}
        class="rounded-md p-1.5 text-slate-600 transition-colors hover:text-slate-900 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-400 dark:hover:text-slate-100 dark:[[data-theme-source=user][data-theme=dark]_&]:bg-slate-900 dark:[[data-theme-source=user][data-theme=dark]_&]:text-teal-300 dark:[[data-theme-source=user][data-theme=dark]_&]:shadow-2xs"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4" />
      </button>
    </div>
    """
  end
end
