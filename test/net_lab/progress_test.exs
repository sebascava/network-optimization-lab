defmodule NetLab.ProgressTest do
  use ExUnit.Case, async: true

  alias NetLab.Progress

  describe "schema validation, migrations, and JSON export/import" do
    test "new/1 creates a clean v1 document and round-trips through export_json and import_json" do
      doc =
        Progress.new("es")
        |> elem_doc(
          &Progress.record_exercise(&1, "shortest-paths/ex-courier-dijkstra", %{
            score: 0.75,
            new_attempt?: true,
            seconds_delta: 210,
            hints: 1,
            why: "partly",
            today: ~D[2026-12-09]
          })
        )
        |> elem_doc(
          &Progress.record_generated(&1, "shortest-paths/gen-dijkstra-to-target", %{
            new_attempt?: true,
            newly_solved?: true,
            seconds_delta: 340,
            today: ~D[2026-12-09]
          })
        )
        |> elem_doc(
          &Progress.record_leitner_review(
            &1,
            "notation",
            "shortest-paths/label-d",
            true,
            ~D[2026-12-09]
          )
        )
        |> elem_doc(
          &Progress.record_leitner_review(
            &1,
            "flashcards",
            "shortest-paths/fc-label-final",
            true,
            ~D[2026-12-09]
          )
        )
        |> elem_doc(
          &Progress.record_last_visited(
            &1,
            "/topics/shortest-paths/practice/ex-courier-dijkstra?lang=es"
          )
        )

      exported = Progress.export_json(doc)
      assert {:ok, imported, %{migrated?: false}} = Progress.import_json(exported, "en")
      assert imported == doc
      assert imported["last_visited"] == "/topics/shortest-paths/practice/ex-courier-dijkstra"
    end

    test "migrates legacy v0 / unversioned documents cleanly to v1" do
      legacy_v0 = %{
        "version" => 0,
        "lang" => "es",
        "scores" => %{"shortest-paths/ex-courier-dijkstra" => 0.8},
        "notation" => %{"shortest-paths/label-d" => %{"box" => 3, "due" => "2026-12-12"}}
      }

      assert {:ok, migrated, %{migrated?: true, from_version: 0}} =
               Progress.validate_and_migrate(legacy_v0, "en")

      assert migrated["version"] == 1
      assert migrated["exercises"]["shortest-paths/ex-courier-dijkstra"]["best"] == 0.8
      assert migrated["notation"]["shortest-paths/label-d"]["box"] == 3
    end

    test "rejects corrupted JSON, non-object JSON, and unsupported future versions without crashing" do
      assert {:error, :empty_json} = Progress.import_json("   ")
      assert {:error, :corrupt_json} = Progress.import_json("{bad json")
      assert {:error, :not_an_object} = Progress.import_json("[1, 2, 3]")
      assert {:error, :missing_progress_fields} = Progress.import_json(~s({"hello": "world"}))

      assert {:error, :unsupported_future_version} =
               Progress.import_json(~s({"version": 99, "exercises": {}}))

      assert {:error, :invalid_exercises} =
               Progress.import_json(~s({"version": 0, "exercises": "corrupted"}))

      assert {:error, :invalid_exams} =
               Progress.import_json(~s({"exams": "not-a-list"}))
    end
  end

  describe "Leitner scheduling (boxes 1..5; intervals 1, 2, 4, 8, 16 days)" do
    test "advances boxes 1 -> 2 -> 3 -> 4 -> 5 on consecutive successes and resets to box 1 on failure" do
      today = ~D[2026-12-09]
      key = "shortest-paths/label-d"
      doc0 = Progress.new("en")

      # Unseen item is new and due
      st0 = Progress.card_leitner_state(doc0, :notation, key, today)
      assert st0.box == 0
      assert st0.due?
      assert st0.status == :new

      expected_schedule = [
        {1, ~D[2026-12-10]},
        {2, ~D[2026-12-11]},
        {3, ~D[2026-12-13]},
        {4, ~D[2026-12-17]},
        {5, ~D[2026-12-25]},
        {5, ~D[2026-12-25]}
      ]

      doc_box5 =
        Enum.reduce(expected_schedule, doc0, fn {exp_box, exp_due}, acc ->
          {next_doc, _delta} =
            Progress.record_leitner_review(acc, "notation", key, true, today)

          entry = next_doc["notation"][key]
          assert entry["box"] == exp_box
          assert entry["due"] == Date.to_iso8601(exp_due)
          next_doc
        end)

      # Not due on 2026-12-09 once scheduled for 2026-12-25
      st_scheduled = Progress.card_leitner_state(doc_box5, :notation, key, today)
      refute st_scheduled.due?
      assert st_scheduled.status == :scheduled

      # Becomes due on 2026-12-25
      st_due = Progress.card_leitner_state(doc_box5, :notation, key, ~D[2026-12-25])
      assert st_due.due?
      assert st_due.scheduled_due?
      assert st_due.status == :due

      # Missing the item resets it back to Box 1 (+1 day)
      {doc_reset, _} =
        Progress.record_leitner_review(doc_box5, "notation", key, false, today)

      assert doc_reset["notation"][key]["box"] == 1
      assert doc_reset["notation"][key]["due"] == "2026-12-10"
    end
  end

  describe "weak spots ordering and topic summary" do
    test "orders failed items (lowest score, oldest date) before unseen items before solved items" do
      items = [
        %{key: "t/solved-recent", kind: :static},
        %{key: "t/unseen", kind: :static},
        %{key: "t/failed-high", kind: :static},
        %{key: "t/solved-old", kind: :static},
        %{key: "t/failed-low", kind: :static}
      ]

      doc = %{
        Progress.new("en")
        | "exercises" => %{
            "t/solved-recent" => %{
              "attempts" => 1,
              "best" => 1.0,
              "last" => "2026-12-09",
              "seconds" => 100,
              "hints" => 0
            },
            "t/solved-old" => %{
              "attempts" => 1,
              "best" => 1.0,
              "last" => "2026-12-01",
              "seconds" => 100,
              "hints" => 0
            },
            "t/failed-high" => %{
              "attempts" => 2,
              "best" => 0.6,
              "last" => "2026-12-08",
              "seconds" => 200,
              "hints" => 1
            },
            "t/failed-low" => %{
              "attempts" => 1,
              "best" => 0.25,
              "last" => "2026-12-09",
              "seconds" => 150,
              "hints" => 0
            }
          }
      }

      ordered_keys =
        items
        |> Progress.sort_weak_spots_first(doc)
        |> Enum.map(& &1.key)

      assert ordered_keys == [
               "t/failed-low",
               "t/failed-high",
               "t/unseen",
               "t/solved-old",
               "t/solved-recent"
             ]
    end

    test "summarizes per-topic solved count, actual vs expected seconds, notation mastery, and resolves last_visited" do
      {doc, _} =
        Progress.new("en")
        |> Progress.record_exercise("shortest-paths/ex-courier-dijkstra", %{
          score: 1.0,
          new_attempt?: true,
          seconds_delta: 300,
          hints: 0,
          today: ~D[2026-12-09]
        })

      {doc, _} =
        Progress.record_last_visited(doc, "/topics/shortest-paths/practice/ex-courier-dijkstra")

      summary = Progress.summarize(doc, NetLab.Content.topics(), ~D[2026-12-09])
      sp = summary.by_slug["shortest-paths"]

      assert sp.exercises_solved == 1
      assert sp.actual_seconds == 300
      # ex-courier-dijkstra has expected 6 minutes = 360 seconds
      assert sp.expected_seconds_attempted == 360

      resolved = Progress.resolve_last_visited(doc, "es")
      assert resolved.kind == :exercise
      assert resolved.href == "/topics/shortest-paths/practice/ex-courier-dijkstra?lang=es"
    end
  end

  defp elem_doc(doc, fun) do
    {updated, _delta} = fun.(doc)
    updated
  end
end
