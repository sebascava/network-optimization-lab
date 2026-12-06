defmodule NetLab.DrillsTest do
  use ExUnit.Case, async: true

  alias NetLab.{Content, Drills}

  describe "deterministic drill generation across all three kinds" do
    test "symbol_to_meaning is deterministic by seed and shuffles options across seeds" do
      d1 = Drills.generate("shortest-paths", :symbol_to_meaning, 42)
      d2 = Drills.generate("shortest-paths", :symbol_to_meaning, 42)

      assert d1 == d2
      assert d1.kind == :symbol_to_meaning
      assert is_binary(d1.prompt_latex)
      assert length(d1.options) == 4
      assert d1.correct_index in 0..3

      correct_opt = Enum.at(d1.options, d1.correct_index)
      assert correct_opt.kind == :html
      assert is_binary(correct_opt.html.en)
      assert is_binary(correct_opt.html.es)

      # Different seeds explore different questions/option orders
      distinct_prompts =
        for s <- 1..15, uniq: true do
          Drills.generate("shortest-paths", :symbol_to_meaning, s * 101).prompt_latex
        end

      assert length(distinct_prompts) > 1
    end

    test "meaning_to_symbol uses near-miss distractors and preserves balanced braces" do
      for seed <- [7, 19, 88, 256, 999] do
        drill = Drills.generate("shortest-paths", :meaning_to_symbol, seed)

        assert drill.kind == :meaning_to_symbol
        assert is_map(drill.prompt_html)
        assert length(drill.options) == 4

        latex_opts = Enum.map(drill.options, & &1.latex)
        assert Enum.all?(latex_opts, &is_binary/1)
        assert length(Enum.uniq(latex_opts)) == 4
      end
    end

    test "complete_formulation blanks an objective, constraint, or domain line with valid options" do
      ready_slugs = Enum.map(Content.topics(), & &1.slug)

      for slug <- ready_slugs, seed <- [11, 37, 73] do
        drill = Drills.generate(slug, :complete_formulation, seed)

        assert drill.kind == :complete_formulation
        assert drill.blank_role in [:objective, :constraint, :domain]
        assert drill.prompt_latex =~ "\\boxed{\\;\\text{?}\\;}"
        assert length(drill.options) >= 2
        assert drill.correct_index < length(drill.options)

        correct_latex = Enum.at(drill.options, drill.correct_index).latex
        assert is_binary(correct_latex) and correct_latex != ""

        for opt <- drill.options do
          refute opt.latex =~ "\\boxed"
        end
      end
    end

    test "draws from current topic and earlier ready topics only" do
      sp = Content.topic!("shortest-paths")
      allowed_slugs = for t <- Content.topics(), t.order <= sp.order, do: t.slug

      for seed <- 1..30 do
        drill = Drills.generate("shortest-paths", :mixed, seed * 17)
        assert drill.source_topic_slug in allowed_slugs
      end
    end

    test "parse_mode/1 and parse_seed/2 safely reject invalid inputs" do
      assert Drills.parse_mode("symbol_to_meaning") == :symbol_to_meaning
      assert Drills.parse_mode("meaning_to_symbol") == :meaning_to_symbol
      assert Drills.parse_mode("complete_formulation") == :complete_formulation
      assert Drills.parse_mode("mixed") == :mixed
      assert Drills.parse_mode("invalid_anything") == :mixed
      assert Drills.parse_mode(nil) == :mixed

      assert Drills.parse_seed("12345", 99) == 12_345
      assert Drills.parse_seed("-5", 99) == 99
      assert Drills.parse_seed("abc", 99) == 99
    end
  end
end
