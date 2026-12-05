defmodule NetLab.Content.GeneratorSpec do
  @moduledoc """
  Template specification in `topic.yml` for seeded random problem generation.
  """

  @enforce_keys [:id, :generator, :type, :level, :minutes, :title, :statement, :parts]
  defstruct [
    :id,
    :generator,
    :type,
    :level,
    :minutes,
    :title,
    :params,
    :statement,
    :rules,
    :rules_html,
    :parts,
    :why,
    :why_html
  ]

  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type part_spec :: %{
          id: String.t(),
          prompt: localized(),
          answer_from: String.t(),
          kind: :number | :sequence | :set | :table | :matrix,
          columns: [String.t()] | nil,
          column_types: [:number | :token | :set] | nil,
          accept_reversed: boolean() | nil,
          undirected_pairs: boolean() | nil
        }

  @type t :: %__MODULE__{
          id: String.t(),
          generator: String.t(),
          type: NetLab.Content.Exercise.exercise_type(),
          level: 1..3,
          minutes: pos_integer(),
          title: localized(),
          params: map(),
          statement: localized(),
          rules: localized() | nil,
          rules_html: localized() | nil,
          parts: [part_spec()],
          why: %{prompt: localized(), answer: localized()} | nil,
          why_html: %{prompt: localized(), answer: localized()} | nil
        }
end
