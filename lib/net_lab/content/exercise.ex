defmodule NetLab.Content.Exercise do
  @moduledoc """
  Static practice exercise with statement, optional instance, parts, and mandatory why-question.
  """

  @enforce_keys [
    :id,
    :type,
    :level,
    :minutes,
    :title,
    :statement,
    :statement_html,
    :parts,
    :why,
    :why_html
  ]
  defstruct [
    :id,
    :type,
    :level,
    :minutes,
    :title,
    :statement,
    :statement_html,
    :instance,
    :rules,
    :rules_html,
    :parts,
    :why,
    :why_html,
    :verify
  ]

  @type exercise_type :: :formulation | :trace | :compute | :concept
  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          id: String.t(),
          type: exercise_type(),
          level: 1..3,
          minutes: pos_integer(),
          title: localized(),
          statement: localized(),
          statement_html: localized(),
          instance: NetLab.Content.Instance.t() | nil,
          rules: localized() | nil,
          rules_html: localized() | nil,
          parts: [NetLab.Content.Part.t()],
          why: %{prompt: localized(), answer: localized()},
          why_html: %{prompt: localized(), answer: localized()},
          verify: %{solver: String.t(), args: map(), parts: [String.t()]} | nil
        }
end
