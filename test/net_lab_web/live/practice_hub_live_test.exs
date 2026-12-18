defmodule NetLabWeb.PracticeHubLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "lists static exercises and generators in EN and ES and filters by topic, level, type, and status",
       %{conn: conn} do
    total_static = NetLab.Content.topics() |> Enum.map(&length(&1.exercises)) |> Enum.sum()
    total_gens = NetLab.Content.topics() |> Enum.map(&length(&1.generators)) |> Enum.sum()
    summary_label = "#{total_static} static · #{total_gens} generators"

    {:ok, view, html} = live(conn, ~p"/practice?lang=en")

    assert html =~ "Practice hub"
    assert html =~ summary_label
    assert has_element?(view, "#hub-item-shortest-paths-ex-courier-dijkstra")
    assert has_element?(view, "#hub-item-shortest-paths-gen-dijkstra-to-target")

    # Filter by topic = shortest-paths and level = 2
    view
    |> form("#practice-hub-filters", %{
      "topic" => "shortest-paths",
      "level" => "2",
      "type" => "trace",
      "status" => "all"
    })
    |> render_change()

    assert_patch(view, "/practice?lang=en&topic=shortest-paths&level=2&type=trace")
    filtered_html = render(view)
    assert filtered_html =~ "2 static · 2 generators"
    refute has_element?(view, "#hub-item-shortest-paths-ex-courier-dijkstra")
    assert has_element?(view, "#hub-item-shortest-paths-ex-parcel-all-distances")

    # Filter by status = solved (none solved yet -> empty state)
    view
    |> form("#practice-hub-filters", %{
      "topic" => "shortest-paths",
      "level" => "all",
      "type" => "all",
      "status" => "solved"
    })
    |> render_change()

    assert has_element?(view, "#practice-empty-state")

    # Reset filters
    view |> element("#reset-filters-btn") |> render_click()
    assert_patch(view, "/practice?lang=en")
    assert render(view) =~ summary_label

    # Spanish rendering
    {:ok, _view_es, html_es} = live(conn, ~p"/practice?topic=shortest-paths&lang=es")
    assert html_es =~ "Mensajero entre dos depósitos"
    assert html_es =~ "Caminos más cortos"
  end
end
