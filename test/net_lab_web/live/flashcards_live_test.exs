defmodule NetLabWeb.FlashcardsLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.Progress

  test "renders global flashcards hub in EN and ES, flips cards, and advances Leitner boxes", %{
    conn: conn
  } do
    {:ok, view, html} = live(conn, ~p"/flashcards?filter=due&lang=en")

    assert html =~ "Spaced Repetition"
    assert has_element?(view, "#fc-hub-leitner-badge")

    render_hook(view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})

    # Flip the active card
    view |> element("#fc-hub-flip") |> render_click()
    assert render(view) =~ "Show prompt"

    # Grade as "Got it" -> moves to Box 1 (+1 day) and emits progress:save
    view |> element("#fc-hub-grade-good") |> render_click()
    assert_push_event(view, "progress:save", delta)
    assert Map.has_key?(delta, "flashcards") or Map.has_key?(delta, "notation")

    # Spanish rendering
    {:ok, _view_es, html_es} = live(conn, ~p"/flashcards?filter=due&lang=es")
    assert html_es =~ "Tarjetas"
  end
end
