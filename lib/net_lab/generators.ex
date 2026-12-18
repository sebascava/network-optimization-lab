defmodule NetLab.Generators do
  @moduledoc """
  Deterministic seeded problem generator turning a `%NetLab.Content.GeneratorSpec{}`
  and an integer `seed` into a complete, self-contained `%NetLab.Content.Exercise{}`
  ready for `PracticeLive` or exam simulations.

  Instances are 100% reproducible from `{spec, seed}` via `:rand.seed_s(:exsss, ...)`.
  """

  alias NetLab.Content.{Answer, Exercise, GeneratorSpec, Markdown, Part}
  alias NetLab.Generators.Impl

  @max_seed 999_999_999

  @doc """
  Parses and bounds an untrusted URL `?seed=...` parameter into a positive integer seed.
  """
  @spec parse_seed(term(), pos_integer()) :: pos_integer()
  def parse_seed(raw, fallback \\ 1)

  def parse_seed(n, _fallback) when is_integer(n) and n > 0 do
    rem(n - 1, @max_seed) + 1
  end

  def parse_seed(s, fallback) when is_binary(s) do
    case Integer.parse(String.trim(s)) do
      {n, ""} when n > 0 -> rem(n - 1, @max_seed) + 1
      _ -> fallback
    end
  end

  def parse_seed(_, fallback), do: fallback

  @doc """
  Computes the deterministic successor seed for the "New instance" action.
  """
  @spec next_seed(pos_integer()) :: pos_integer()
  def next_seed(seed) when is_integer(seed) and seed > 0 do
    rem(seed * 48_271 + 12_345, @max_seed - 1) + 1
  end

  @doc """
  Generates a full `%NetLab.Content.Exercise{}` from `spec` and `seed`.
  """
  @spec generate(GeneratorSpec.t(), pos_integer()) :: Exercise.t()
  def generate(%GeneratorSpec{} = spec, seed) when is_integer(seed) and seed >= 0 do
    rng = seed_rng(spec.generator, spec.id, spec.params, seed)

    payload =
      :telemetry.span(
        [:net_lab, :generator, :build],
        %{generator: spec.generator, id: spec.id, seed: seed},
        fn ->
          built = Impl.build(spec.generator, spec.params || %{}, rng)
          {built, %{generator: spec.generator, id: spec.id}}
        end
      )

    placeholders = Map.get(payload, :placeholders, %{})

    base_statement = interpolate_localized(spec.statement, placeholders)

    statement =
      case Map.get(payload, :statement_suffix) do
        nil ->
          base_statement

        suffix ->
          %{
            en: base_statement.en <> "\n\n" <> suffix.en,
            es:
              if(base_statement.es,
                do: base_statement.es <> "\n\n" <> (suffix.es || suffix.en),
                else: nil
              )
          }
      end

    rules = interpolate_optional_localized(spec.rules, placeholders)

    parts =
      Enum.map(spec.parts, fn p_spec ->
        prompt = interpolate_localized(p_spec.prompt, placeholders)
        ans_data = Map.fetch!(payload.answers, p_spec.answer_from)

        columns = p_spec.columns || Map.get(ans_data, :columns)
        col_types = p_spec.column_types || Map.get(ans_data, :column_types)

        answer = %Answer{
          kind: p_spec.kind,
          value: Map.fetch!(ans_data, :value),
          tolerance: Map.get(ans_data, :tolerance),
          options: nil,
          options_html: nil,
          accept_reversed: p_spec.accept_reversed || Map.get(ans_data, :accept_reversed),
          undirected_pairs: p_spec.undirected_pairs || Map.get(ans_data, :undirected_pairs),
          columns: columns,
          column_types: col_types,
          rubric: nil,
          rubric_html: nil
        }

        sol =
          Map.get(payload.solutions, p_spec.answer_from) ||
            default_part_solution(answer)

        %Part{
          id: p_spec.id,
          prompt: prompt,
          prompt_html: Markdown.localized_to_html(prompt),
          answer: answer,
          hints: [],
          hints_html: [],
          solution: sol,
          solution_html: %{
            key: Markdown.localized_to_html(sol.key),
            full: Markdown.localized_to_html(sol.full)
          }
        }
      end)

    why =
      spec.why ||
        Map.get(payload, :default_why) ||
        %{
          prompt: %{
            en: "Explain why each step of the procedure preserves validity or optimality.",
            es:
              "Explica por qué cada paso del procedimiento preserva la validez o la optimalidad."
          },
          answer: %{
            en:
              "Review the algorithm invariants in the Theory and Algorithms tabs for this topic.",
            es:
              "Revisa los invariantes del algoritmo en las pestañas de Teoría y Algoritmos de este tema."
          }
        }

    %Exercise{
      id: "#{spec.id}--s#{seed}",
      type: spec.type,
      level: spec.level,
      minutes: spec.minutes,
      title: spec.title,
      statement: statement,
      statement_html: Markdown.localized_to_html(statement),
      instance: payload.instance,
      rules: rules,
      rules_html: Markdown.localized_to_html(rules),
      parts: parts,
      why: why,
      why_html: %{
        prompt: Markdown.localized_to_html(why.prompt),
        answer: Markdown.localized_to_html(why.answer)
      },
      verify: nil
    }
  end

  defp seed_rng(gen_name, spec_id, params, seed) do
    s1 = :erlang.phash2({gen_name, spec_id, seed}, 1_000_000_007) + 1
    s2 = :erlang.phash2({params, seed * 31 + 7}, 1_000_000_007) + 1
    s3 = :erlang.phash2({seed, gen_name, 99_991}, 1_000_000_007) + 1
    :rand.seed_s(:exsss, {s1, s2, s3})
  end

  defp interpolate_optional_localized(nil, _placeholders), do: nil

  defp interpolate_optional_localized(loc, placeholders),
    do: interpolate_localized(loc, placeholders)

  defp interpolate_localized(%{en: en} = loc, placeholders) do
    es = Map.get(loc, :es)

    %{
      en: replace_placeholders(en, placeholders, :en),
      es: if(is_binary(es), do: replace_placeholders(es, placeholders, :es), else: nil)
    }
  end

  defp replace_placeholders(text, placeholders, lang) do
    Enum.reduce(placeholders, text, fn {key, val_map}, acc ->
      replacement =
        case val_map do
          %{^lang => s} when is_binary(s) -> s
          %{en: s} -> s
          s when is_binary(s) -> s
          other -> to_string(other)
        end

      String.replace(acc, "{{#{key}}}", replacement)
    end)
  end

  defp default_part_solution(%Answer{value: val}) do
    formatted = inspect(val)

    %{
      key: %{en: "`#{formatted}`", es: "`#{formatted}`"},
      full: %{
        en: "Computed directly by the reference solver.",
        es: "Calculado directamente por el solver de referencia."
      }
    }
  end
end
