defmodule NetLabWeb.HomeLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.Content

  describe "HomeLive rendering and topics list" do
    test "lists all topics from index.yml in English by default and renders Math hook formula", %{
      conn: conn
    } do
      {:ok, view, html} = live(conn, ~p"/")
      entries = Content.index()
      ready_count = Enum.count(entries, &(&1.status == :ready))
      total_count = length(entries)

      assert html =~ "Network Optimization &amp; Transportation Models"
      assert html =~ "#{ready_count} of #{total_count} ready"

      for entry <- entries do
        assert has_element?(view, "#topic-item-#{entry.slug}")
        assert html =~ entry.title.en

        if entry.status == :ready do
          assert has_element?(view, "#topic-link-#{entry.slug}")
        else
          refute has_element?(view, "#topic-link-#{entry.slug}")
        end
      end

      if Enum.any?(entries, &(&1.status == :coming_soon)) do
        assert html =~ "Coming soon"
      end

      assert has_element?(view, "#home-formula-showcase[phx-hook='Math']")
      assert html =~ "\\sum_{i=1}^{p-1} d_{v_i v_{i+1}}"
    end

    test "renders UI and all topics in Spanish when ?lang=es is given", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/?lang=es")
      entries = Content.index()
      ready_count = Enum.count(entries, &(&1.status == :ready))
      total_count = length(entries)

      assert html =~ "Optimización de redes y modelos de transporte"
      assert html =~ "#{ready_count} de #{total_count} disponibles"

      if ready_count > 0 do
        assert html =~ "Disponible"
      end

      if Enum.any?(entries, &(&1.status == :coming_soon)) do
        assert html =~ "Próximamente"
      end

      for entry <- entries do
        assert has_element?(view, "#topic-item-#{entry.slug}")
        assert html =~ Content.t(entry.title, "es")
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

    test "preserves existing query parameters in header language switcher links", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/?seed=42")

      assert has_element?(view, "#lang-switch-es[href='/?lang=es&seed=42']")
      assert has_element?(view, "#lang-switch-en[href='/?lang=en&seed=42']")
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

    test "client-persisted nol_locale cookie takes precedence over earlier session locale", %{
      conn: conn
    } do
      # 1. Initial visit without ?lang= sets session locale to English
      conn =
        conn
        |> put_req_header("accept-language", "en-US,en;q=0.9")
        |> get(~p"/")

      assert html_response(conn, 200) =~ "Shortest paths"

      # 2. User switches to Spanish in LiveView (JS sets nol_locale=es cookie without HTTP call)
      conn =
        conn
        |> recycle()
        |> put_req_cookie("nol_locale", "es")
        |> put_req_header("accept-language", "en-US,en;q=0.9")
        |> get(~p"/")

      assert html_response(conn, 200) =~ "Caminos más cortos"

      {:ok, _view, live_html} =
        conn
        |> recycle()
        |> put_req_cookie("nol_locale", "es")
        |> put_req_header("accept-language", "en-US,en;q=0.9")
        |> live(~p"/")

      assert live_html =~ "Caminos más cortos"
    end
  end

  describe "Content-Security-Policy header" do
    test "sets CSP compatible with KaTeX and Pyodide CDN without unsafe-inline scripts", %{
      conn: conn
    } do
      conn = get(conn, ~p"/")
      [csp] = get_resp_header(conn, "content-security-policy")

      assert csp =~ "default-src 'self'"
      assert csp =~ "script-src 'self' 'wasm-unsafe-eval' https://cdn.jsdelivr.net"
      refute csp =~ ~r/script-src[^;]*'unsafe-inline'/
      assert csp =~ "style-src 'self' 'unsafe-inline'"
      assert csp =~ "connect-src 'self' ws: wss: https://cdn.jsdelivr.net"
      assert csp =~ "worker-src 'self' blob:"

      body = html_response(conn, 200)
      refute body =~ ~r/<script(?![^>]*\bsrc=)[^>]*>/i
    end
  end

  describe "Accessibility and Spanish Gettext completeness" do
    test "sets html lang attribute for en and es and avoids aria-disabled on generic divs", %{
      conn: conn
    } do
      en_html = conn |> get(~p"/?lang=en") |> html_response(200)
      assert en_html =~ ~r/<html[^>]*\blang="en"/
      refute en_html =~ ~r/<div[^>]*\baria-disabled=/

      es_html = conn |> get(~p"/?lang=es") |> html_response(200)
      assert es_html =~ ~r/<html[^>]*\blang="es"/
    end

    test "Spanish default.po has no empty msgstr translations" do
      po_path = Path.expand("../../../priv/gettext/es/LC_MESSAGES/default.po", __DIR__)
      # Skip the PO header block (msgid "" / msgstr "") before checking entries
      [_header | entries] =
        po_path
        |> File.read!()
        |> String.split(~r/\r?\n\r?\n/, trim: true)

      for block <- entries, block =~ ~r/^msgid\s+"/m do
        refute block =~ ~r/^msgstr(?:\[\d+\])?\s+""\s*$/m,
               "Empty Spanish translation found in default.po:\n#{block}"
      end
    end
  end
end
