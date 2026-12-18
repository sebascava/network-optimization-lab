defmodule NetLab.GeneratorsTest do
  use ExUnit.Case, async: true

  alias NetLab.{Checking, Content, Generators}
  alias NetLab.Generators.Impl
  alias NetLab.Solvers.Graph

  test "50 random seeds per generator produce deterministic, valid, connected, solvable instances" do
    specs =
      for topic <- Content.topics(),
          gen <- topic.generators do
        {topic.slug, gen}
      end

    assert length(specs) >= 14

    Enum.each(specs, fn {topic_slug, spec} ->
      for seed <- 1..50 do
        ex1 = Generators.generate(spec, seed)
        ex2 = Generators.generate(spec, seed)

        # 1. Determinism: identical struct for same {spec, seed}
        assert ex1 == ex2,
               "non-deterministic output for #{topic_slug}/#{spec.id} at seed #{seed}"

        # 2. No unreplaced {{placeholders}} in EN or ES statements, rules, or part prompts
        refute String.contains?(ex1.statement.en, "{{"),
               "unreplaced EN placeholder in #{spec.id} statement: #{ex1.statement.en}"

        if ex1.statement.es do
          refute String.contains?(ex1.statement.es, "{{"),
                 "unreplaced ES placeholder in #{spec.id} statement: #{ex1.statement.es}"
        end

        # 3. Instance validity & connectivity
        assert not is_nil(ex1.instance)

        if ex1.instance.kind == :graph do
          sg = Graph.from_content(ex1.instance)

          assert Graph.connected?(sg),
                 "disconnected graph generated for #{topic_slug}/#{spec.id} seed #{seed}"
        end

        # 4. Every generated part has a well-formed expected answer accepted as :ok by NetLab.Checking
        Enum.each(ex1.parts, fn part ->
          refute String.contains?(part.prompt.en, "{{")
          if part.prompt.es, do: refute(String.contains?(part.prompt.es, "{{"))

          if part.answer.kind == :table do
            assert is_list(part.answer.columns) and part.answer.columns != []
            assert length(part.answer.columns) == length(part.answer.column_types)
            assert is_list(part.answer.value) and part.answer.value != []
          end

          assert {:ok, %{score: 1.0}} = Checking.check(part.answer, part.answer.value),
                 "Checking failed on expected answer of #{topic_slug}/#{spec.id} part #{part.id} seed #{seed}"

          for sol_txt <- [
                part.solution.key.en,
                part.solution.key.es,
                part.solution.full.en,
                part.solution.full.es
              ],
              is_binary(sol_txt) do
            refute has_unescaped_math_set_braces?(sol_txt),
                   "unescaped LaTeX set braces in #{topic_slug}/#{spec.id} part #{part.id} solution: #{sol_txt}"
          end
        end)
      end
    end)
  end

  defp has_unescaped_math_set_braces?(txt) do
    txt
    |> String.replace("$$", "")
    |> then(&Regex.scan(~r/\$([^$]+)\$/, &1))
    |> Enum.any?(fn [_full, inner] ->
      cleaned =
        inner
        |> then(&Regex.replace(~r/\\\{|\\}/, &1, ""))
        |> then(&Regex.replace(~r/(\\[a-zA-Z]+|[_^])\s*\{[^{}]*\}/, &1, "X"))
        |> then(&Regex.replace(~r/(\\[a-zA-Z]+|[_^])\s*\{[^{}]*\}/, &1, "X"))

      String.contains?(cleaned, "{") or String.contains?(cleaned, "}")
    end)
  end

  test "validates generator parameters and bounds untrusted URL seeds" do
    assert Generators.parse_seed("42", 7) == 42
    assert Generators.parse_seed("-15", 7) == 7
    assert Generators.parse_seed("not-a-number", 7) == 7

    rng = :rand.seed_s(:exsss, {1, 2, 3})

    assert_raise ArgumentError, fn ->
      Impl.build("unknown_gen", %{}, rng)
    end

    assert_raise ArgumentError, fn ->
      Impl.build("dijkstra_trace", %{"vertices" => [10, 4]}, rng)
    end

    assert_raise ArgumentError, fn ->
      Impl.build("prim_trace", %{"density" => 1.5}, rng)
    end
  end

  test "emits :telemetry span events and stays within latency budget across all generators" do
    test_pid = self()
    handler_id = "generators-telemetry-test-#{System.unique_integer([:positive])}"

    :telemetry.attach(
      handler_id,
      [:net_lab, :generator, :build, :stop],
      fn _event, measurements, metadata, _cfg ->
        send(test_pid, {:gen_span, metadata.generator, measurements.duration})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler_id) end)

    specs =
      for topic <- Content.topics(),
          gen <- topic.generators do
        gen
      end

    Enum.each(specs, fn spec ->
      _ex = Generators.generate(spec, 7)
      gen_name = spec.generator
      assert_receive {:gen_span, ^gen_name, duration_native}
      duration_ms = System.convert_time_unit(duration_native, :native, :millisecond)
      assert duration_ms < 250, "#{gen_name} took #{duration_ms}ms (exceeded 250ms budget)"
    end)
  end
end
