defmodule NetLab.Solvers.VerifyContentTest do
  use ExUnit.Case, async: true

  alias NetLab.Content
  alias NetLab.Solvers

  test "every static exercise with a verify specification matches its Elixir solver" do
    verified_exercises =
      for topic <- Content.topics(),
          ex <- topic.exercises,
          not is_nil(ex.verify) do
        {topic.slug, ex}
      end

    assert length(verified_exercises) >= 17

    Enum.each(verified_exercises, fn {topic_slug, ex} ->
      case Solvers.verify_exercise(ex) do
        {:ok, checked_parts} ->
          assert checked_parts != [],
                 "expected at least one verified part for #{topic_slug}/#{ex.id}"

        {:error, mismatches} ->
          flunk(
            "solver verification failed for #{topic_slug}/#{ex.id}:\n" <>
              inspect(mismatches, pretty: true, limit: :infinity)
          )
      end
    end)

    # Also verify ex-bounds-bakery parts c and d (nearest_neighbor) which share an exercise with one_tree
    ex_bakery = Content.exercise!("tsp-bounds-heuristics", "ex-bounds-bakery")

    nn_verify = %{
      ex_bakery
      | verify: %{solver: "nearest_neighbor", args: %{"start" => "1"}, parts: ["c", "d"]}
    }

    assert {:ok, ["c", "d"]} = Solvers.verify_exercise(nn_verify)
  end

  test "supports explicit part-to-field mappings without prompt-text heuristics" do
    ex_savings = Content.exercise!("integer-optimization-vrp", "ex-savings-bakery")

    explicit = %{
      ex_savings
      | verify: %{
          solver: "savings_routes",
          args: %{
            "demands" => [0, 2, 2, 2, 3, 3, 4],
            "capacity" => 10,
            "saving_pair" => ["3", "5"]
          },
          parts: %{
            "a" => "saving",
            "b" => "merged_pairs",
            "c" => "clusters",
            "d" => "length"
          }
        }
    }

    assert {:ok, checked} = Solvers.verify_exercise(explicit)
    assert Enum.sort(checked) == ["a", "b", "c", "d"]
  end
end
