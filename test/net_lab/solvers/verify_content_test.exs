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

    assert length(verified_exercises) >= 12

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
  end
end
