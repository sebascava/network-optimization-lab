defmodule NetLab.Content.Algorithm do
  @moduledoc """
  Step-by-step algorithm specification with stop rule and common pitfalls.
  """

  @enforce_keys [:id, :name, :steps, :steps_html]
  defstruct [
    :id,
    :name,
    :input,
    :input_html,
    :steps,
    :steps_html,
    :stop,
    :stop_html,
    pitfalls: [],
    pitfalls_html: []
  ]

  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          id: String.t(),
          name: localized(),
          input: localized() | nil,
          input_html: localized() | nil,
          steps: [localized()],
          steps_html: [localized()],
          stop: localized() | nil,
          stop_html: localized() | nil,
          pitfalls: [localized()],
          pitfalls_html: [localized()]
        }
end
