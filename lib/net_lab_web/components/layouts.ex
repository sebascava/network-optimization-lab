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

          <div class="flex items-center gap-3">
            <.lang_switch locale={@locale} current_path={@current_path} />
            <.theme_toggle />
          </div>
        </div>
      </header>

      <main class="flex-1 px-4 py-8 sm:px-6 sm:py-12 lg:px-8">
        <div class="mx-auto max-w-5xl">
          {render_slot(@inner_block)}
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

  @doc """
  Renders the bilingual English / Spanish switcher.
  """
  attr :locale, :string, required: true
  attr :current_path, :string, default: "/"

  def lang_switch(assigns) do
    ~H"""
    <nav
      aria-label={gettext("Language selector")}
      class="inline-flex items-center rounded-lg border border-slate-200 bg-slate-100 p-0.5 text-xs font-semibold dark:border-slate-700 dark:bg-slate-800"
    >
      <.link
        id="lang-switch-en"
        navigate={NetLabWeb.Locale.switch_locale_path(@current_path, "en")}
        aria-current={if @locale == "en", do: "true", else: nil}
        aria-label={gettext("Switch to English")}
        class={[
          "rounded-md px-2.5 py-1 transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
          if(@locale == "en",
            do: "bg-white text-teal-800 shadow-2xs dark:bg-slate-900 dark:text-teal-300",
            else: "text-slate-600 hover:text-slate-900 dark:text-slate-400 dark:hover:text-slate-100"
          )
        ]}
      >
        EN
      </.link>
      <.link
        id="lang-switch-es"
        navigate={NetLabWeb.Locale.switch_locale_path(@current_path, "es")}
        aria-current={if @locale == "es", do: "true", else: nil}
        aria-label={gettext("Switch to Spanish")}
        class={[
          "rounded-md px-2.5 py-1 transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
          if(@locale == "es",
            do: "bg-white text-teal-800 shadow-2xs dark:bg-slate-900 dark:text-teal-300",
            else: "text-slate-600 hover:text-slate-900 dark:text-slate-400 dark:hover:text-slate-100"
          )
        ]}
      >
        ES
      </.link>
    </nav>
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
        class="rounded-md p-1.5 text-slate-600 transition-colors hover:text-slate-900 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-400 dark:hover:text-slate-100 dark:[[data-theme-source=user][data-theme=dark]_&]:bg-slate-900 dark:[[data-theme-source=user][data-theme=dark]_&]:text-teal-300"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4" />
      </button>
    </div>
    """
  end
end
