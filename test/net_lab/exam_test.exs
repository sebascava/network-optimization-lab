defmodule NetLab.ExamTest do
  use ExUnit.Case, async: true

  alias NetLab.Exam

  describe "configuration and deterministic seeded selection" do
    test "defaults to 10 problems, all ready topics, 60 minutes, mixed across topics with no repeats" do
      config = Exam.default_config()
      assert config.count == 10
      assert config.all_topics?
      assert config.time_mode == :fixed
      assert config.minutes == 60

      exam1 = Exam.build_exam(config)
      exam2 = Exam.build_exam(config)

      assert length(exam1.problems) == 10
      assert exam1.total_minutes == 60
      assert exam1.total_seconds == 3600

      # Deterministic for identical seed
      assert Enum.map(exam1.problems, & &1.key) == Enum.map(exam2.problems, & &1.key)

      # No duplicate static exercises or generator specs
      source_ids =
        Enum.map(exam1.problems, fn
          %{kind: :static, topic_slug: slug, exercise: ex} -> {:static, slug, ex.id}
          %{kind: :generated, topic_slug: slug, generator_id: gid} -> {:gen, slug, gid}
        end)

      assert length(Enum.uniq(source_ids)) == 10

      # Covers all 8 ready topics before repeating any topic
      distinct_topics = exam1.problems |> Enum.map(& &1.topic_slug) |> Enum.uniq()
      assert length(distinct_topics) == length(NetLab.Content.topics())

      # Includes both level-2 static exercises and generated problems
      assert Enum.any?(exam1.problems, &(&1.kind == :static and &1.exercise.level == 2))
      assert Enum.any?(exam1.problems, &(&1.kind == :generated))
    end

    test "supports auto total time equal to the sum of expected minutes and subset topic selection" do
      config =
        Exam.parse_config(%{
          "n" => "6",
          "topics" => "shortest-paths,maximum-flows",
          "time" => "auto",
          "seed" => "42"
        })

      assert config.count == 6
      refute config.all_topics?
      assert config.topics == ["shortest-paths", "maximum-flows"]
      assert config.time_mode == :auto

      exam = Exam.build_exam(config)
      assert length(exam.problems) == 6
      assert Enum.all?(exam.problems, &(&1.topic_slug in ["shortest-paths", "maximum-flows"]))
      assert exam.total_minutes == exam.expected_minutes_sum
      assert exam.total_seconds == exam.expected_minutes_sum * 60
    end

    test "never duplicates static exercises even if a single generator-less topic has fewer items than count" do
      config =
        Exam.parse_config(%{
          "n" => "10",
          "topics" => "modelling-fundamentals",
          "time" => "30",
          "seed" => "7"
        })

      exam = Exam.build_exam(config)
      ids = Enum.map(exam.problems, & &1.exercise.id)
      assert length(ids) == length(Enum.uniq(ids))
      assert length(ids) == 3
    end

    test "mixes static level-2 and generated problems even for smaller multi-topic exams (n = 6)" do
      config =
        Exam.parse_config(%{"n" => "6", "topics" => "all", "time" => "auto", "seed" => "7"})

      exam = Exam.build_exam(config)

      assert length(exam.problems) == 6
      assert Enum.any?(exam.problems, &(&1.kind == :static and &1.exercise.level == 2))
      assert Enum.any?(exam.problems, &(&1.kind == :generated))
    end

    test "round-trips URL query parameters and safely ignores malformed list/map params" do
      orig =
        Exam.parse_config(%{
          "n" => "8",
          "topics" => "shortest-paths,maximum-flows",
          "time" => "45",
          "seed" => "123"
        })

      query_map = orig |> Exam.config_to_query("es", true) |> Map.new()
      assert query_map["run"] == "1"
      assert query_map["lang"] == "es"

      reparsed = Exam.parse_config(query_map)
      assert reparsed == orig

      # Preserves fixed minutes when switching time_mode to auto
      auto_cfg = Exam.parse_config(%{"time_mode" => "auto", "minutes" => "45", "seed" => "5"})
      assert auto_cfg.time_mode == :auto
      assert auto_cfg.minutes == 45

      # Malformed list containing non-binary entries must never raise
      malformed = Exam.parse_config(%{"topics" => [%{"nested" => "1"}, "shortest-paths", 42]})
      assert malformed.topics == ["shortest-paths"]
      refute malformed.all_topics?
    end
  end

  describe "answer serialization, reload restoration, and silent grading" do
    test "safely restores corrupt nested JSON values and malformed form params without crashing" do
      config = Exam.parse_config(%{"n" => "4", "topics" => "shortest-paths", "seed" => "3"})
      exam = Exam.build_exam(config)

      corrupt_payload = %{
        "0" => %{
          "a" => %{
            "value" => %{"bad" => 1},
            "rows" => [[%{"nested" => "obj"}, ["list"], 12, true, nil]],
            "notes" => ["not-string"],
            "rubric" => ["bad", -1, 999]
          }
        }
      }

      restored = Exam.restore_answers(exam, corrupt_payload)
      assert is_map(restored[0])

      table_prob =
        Enum.find(exam.problems, fn p ->
          Enum.any?(p.exercise.parts, &(&1.answer.kind == :table))
        end)

      assert table_prob
      table_part = Enum.find(table_prob.exercise.parts, &(&1.answer.kind == :table))
      st = Exam.initial_part_state(table_part)

      updated =
        Exam.apply_part_params(table_part, st, %{
          "table" => %{"0" => "not_a_map", "1" => %{"0" => %{"nested" => "bad"}}}
        })

      assert length(updated.rows) == length(st.rows)
    end

    test "round-trips all answer states through JSON and grades answers accurately" do
      config = Exam.parse_config(%{"n" => "4", "topics" => "shortest-paths", "seed" => "3"})
      exam = Exam.build_exam(config)
      answers0 = Exam.initial_answers(exam)

      # Populate correct answers for every auto-gradable part of problem 0
      prob0 = Enum.at(exam.problems, 0)

      filled_prob0 =
        Map.new(prob0.exercise.parts, fn part ->
          base = answers0[0][part.id]

          filled =
            case part.answer.kind do
              :number ->
                %{base | value: to_string(part.answer.value)}

              :choice ->
                %{base | value: to_string(part.answer.value)}

              :multi_choice ->
                %{base | value: MapSet.new(Enum.map(part.answer.value, &to_string/1))}

              :sequence ->
                %{base | value: Enum.join(part.answer.value, " ")}

              :set ->
                %{base | value: Enum.join(part.answer.value, " ")}

              :table ->
                %{base | rows: Enum.map(part.answer.value, fn r -> Enum.map(r, &to_string/1) end)}

              :matrix ->
                %{base | rows: Enum.map(part.answer.value, fn r -> Enum.map(r, &to_string/1) end)}

              :self_check ->
                %{
                  base
                  | notes: "Formulated on paper",
                    rubric_checked: MapSet.new(0..(length(part.answer.rubric || []) - 1))
                }
            end

          {part.id, filled}
        end)

      answers = Map.put(answers0, 0, filled_prob0)

      # Simulate JSON persistence in localStorage across reload
      json = answers |> then(&Exam.serialize_answers(exam, &1)) |> Jason.encode!()
      restored = Exam.restore_answers(exam, Jason.decode!(json))

      assert Exam.problem_answered?(prob0, restored[0])
      refute Exam.problem_answered?(Enum.at(exam.problems, 1), restored[1])

      graded = Exam.grade_exam(exam, restored, %{0 => 180, 1 => 45})
      assert graded.problem_count == 4
      assert Enum.at(graded.problems, 0).status == :correct
      assert Enum.at(graded.problems, 0).score == 1.0
      assert Enum.at(graded.problems, 0).seconds == 180
      assert graded.total_score == 1.0
    end
  end
end
