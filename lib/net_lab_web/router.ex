defmodule NetLabWeb.Router do
  use NetLabWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug NetLabWeb.Locale
    plug :fetch_live_flash
    plug :put_root_layout, html: {NetLabWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", NetLabWeb do
    pipe_through :browser

    live_session :default, on_mount: [NetLabWeb.Locale] do
      live "/", HomeLive, :index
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
