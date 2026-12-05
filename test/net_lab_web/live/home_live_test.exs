defmodule NetLabWeb.HomeLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.Content

  describe "HomeLive rendering and topics list" do
    test "lists all topics from index.yml in English by default and renders Math hook formula", %{
      conn: conn
    } do
      {:ok, view, html} = live(conn, ~p"/")

      assert html =~ "Network Optimization &amp; Transportation Models"
      assert html =~ "1 of 11 ready"

      for entry <- Content.index() do
        assert has_element?(view, "#topic-item-#{entry.slug}")
        assert html =~ entry.title.en
      end

      assert has_element?(view, "#topic-link-shortest-paths")
      assert has_element?(view, "#home-formula-showcase[phx-hook='Math']")
      assert html =~ "\\sum_{i=1}^{p-1} d_{v_i v_{i+1}}"
    end

    test "renders UI and all topics in Spanish when ?lang=es is given", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/?lang=es")

      assert html =~ "Optimización de redes y modelos de transporte"
      assert html =~ "1 de 11 disponibles"
      assert html =~ "Disponible"
      assert html =~ "Próximamente"

      for entry <- Content.index() do
        assert has_element?(view, "#topic-item-#{entry.slug}")
        assert html =~ entry.title.es
      end
    end

    test "switches language interactively via header toggle", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")

      {:ok, view_es, html_es} =
        view
        |> element("#lang-switch-es")
        |> render_click()
        |> follow_redirect(conn, "/?lang=es")

      assert_push_event(view_es, "locale:changed", %{locale: "es"})
      assert html_es =~ "Caminos más cortos"
      assert html_es =~ "Temas"
      assert html_es =~ "Laboratorio de Optimización de Redes"

      {:ok, view_en, html_en} =
        view_es
        |> element("#lang-switch-en")
        |> render_click()
        |> follow_redirect(conn, "/?lang=en")

      assert_push_event(view_en, "locale:changed", %{locale: "en"})
      assert html_en =~ "Shortest paths"
      assert html_en =~ "Topics"
      assert html_en =~ "Network Optimization Lab"
    end
  end

  describe "Locale plug precedence (?lang= -> stored choice -> Accept-Language -> en)" do
    test "respects Accept-Language header when no explicit param or stored choice exists", %{
      conn: conn
    } do
      conn =
        conn
        |> put_req_header("accept-language", "es-ES,es;q=0.9,en;q=0.8")
        |> get(~p"/")

      assert html_response(conn, 200) =~ "Caminos más cortos"
    end

    test "stored choice takes precedence over Accept-Language, and ?lang= overrides stored choice",
         %{conn: conn} do
      # 1. Explicit ?lang=es stores the choice in cookie and session
      conn =
        conn
        |> put_req_header("accept-language", "en-US,en;q=0.9")
        |> get(~p"/?lang=es")

      assert conn.resp_cookies["nol_locale"].value == "es"
      assert html_response(conn, 200) =~ "Caminos más cortos"

      # 2. Next request without ?lang= keeps Spanish despite English Accept-Language
      conn =
        conn
        |> recycle()
        |> put_req_header("accept-language", "en-US,en;q=0.9")
        |> get(~p"/")

      assert html_response(conn, 200) =~ "Caminos más cortos"

      # 3. Explicit ?lang=en overrides the stored choice
      conn =
        conn
        |> recycle()
        |> get(~p"/?lang=en")

      assert conn.resp_cookies["nol_locale"].value == "en"
      assert html_response(conn, 200) =~ "Shortest paths"
    end

    test "ignores unsupported ?lang= values and falls back safely to English", %{conn: conn} do
      conn = get(conn, ~p"/?lang=fr")
      assert html_response(conn, 200) =~ "Shortest paths"
    end
  end
end
