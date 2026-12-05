defmodule NetLab.Content.NotationItem do
  @moduledoc """
  A mathematical notation entry and drill source for a topic.
  """

  @enforce_keys [:id, :symbol, :read, :meaning, :meaning_html]
  defstruct [
    :id,
    :symbol,
    :read,
    :meaning,
    :meaning_html,
    :example,
    :example_html,
    distractors: []
  ]

  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          id: String.t(),
          symbol: String.t(),
          read: localized(),
          meaning: localized(),
          meaning_html: localized(),
          example: localized() | nil,
          example_html: localized() | nil,
          distractors: [String.t()]
        }
end
