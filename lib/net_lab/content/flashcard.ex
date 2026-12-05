defmodule NetLab.Content.Flashcard do
  @moduledoc """
  Front/back spaced-repetition flashcard for a topic.
  """

  @enforce_keys [:id, :front, :front_html, :back, :back_html]
  defstruct [:id, :front, :front_html, :back, :back_html]

  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          id: String.t(),
          front: localized(),
          front_html: localized(),
          back: localized(),
          back_html: localized()
        }
end
