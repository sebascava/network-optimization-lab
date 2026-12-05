defmodule NetLab.Content.Answer do
  @moduledoc """
  Expected answer specification for a static exercise part.
  """

  @enforce_keys [:kind]
  defstruct [
    :kind,
    :value,
    :tolerance,
    :options,
    :options_html,
    :accept_reversed,
    :undirected_pairs,
    :columns,
    :column_types,
    :rubric,
    :rubric_html
  ]

  @type kind ::
          :number
          | :choice
          | :multi_choice
          | :sequence
          | :set
          | :table
          | :matrix
          | :self_check

  @type column_type :: :number | :token | :set
  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          kind: kind(),
          value: term(),
          tolerance: number() | nil,
          options: [localized()] | nil,
          options_html: [localized()] | nil,
          accept_reversed: boolean() | nil,
          undirected_pairs: boolean() | nil,
          columns: [String.t()] | nil,
          column_types: [column_type()] | nil,
          rubric: [localized()] | nil,
          rubric_html: [localized()] | nil
        }
end
