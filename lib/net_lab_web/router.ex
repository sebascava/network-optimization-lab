defmodule NetLabWeb.Router do
  @moduledoc """
  Phoenix router defining the LiveView routes, locale pipeline, and Content-Security-Policy headers.
  """
  use NetLabWeb, :router

  @csp Enum.join(
         [
           "default-src 'self'",
           "script-src 'self' 'wasm-unsafe-eval' https://cdn.jsdelivr.net",
           "style-src 'self' 'unsafe-inline'",
           "img-src 'self' data: blob:",
           "font-src 'self' data:",
           "connect-src 'self' ws: wss: https://cdn.jsdelivr.net",
           "worker-src 'self' blob:",
           "frame-src 'self'",
           "object-src 'none'",
           "base-uri 'self'"
         ],
         "; "
       )

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug NetLabWeb.Locale
    plug :fetch_live_flash
    plug :put_root_layout, html: {NetLabWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers, %{"content-security-policy" => @csp}
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", NetLabWeb do
    pipe_through :browser

    live_session :default, on_mount: [NetLabWeb.Locale, NetLabWeb.ProgressHook] do
      live "/", HomeLive, :index
      live "/practice", PracticeHubLive, :index
      live "/exam", ExamLive, :index
      live "/flashcards", FlashcardsLive, :index
      live "/code-lab", CodeLabHubLive, :index
      live "/code-lab/:topic/:id", CodeLabLive, :show
      live "/progress", ProgressLive, :index
      live "/topics/:slug/practice/gen/:generator_id", PracticeLive, :generated
      live "/topics/:slug/practice/:exercise_id", PracticeLive, :static
      live "/topics/:slug", TopicLive, :show
      live "/topics/:slug/:tab", TopicLive, :show
    end
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:network_optimization_lab, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: NetLabWeb.Telemetry
    end
  end
end
