defmodule NetLab.Content.WorkedExample do
  @moduledoc """
  Step-by-step solved example with optional graph/matrix instance and step highlights.
  """

  @enforce_keys [:id, :title, :steps]
  defstruct [
    :id,
    :title,
    :intro,
    :intro_html,
    :instance,
    :steps,
    :result,
    :result_html
  ]

  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type step :: %{
          title: localized() | nil,
          text: localized(),
          text_html: localized(),
          highlight: %{vertices: [String.t()], edges: [[String.t()]]} | nil
        }

  @type t :: %__MODULE__{
          id: String.t(),
          title: localized(),
          intro: localized() | nil,
          intro_html: localized() | nil,
          instance: NetLab.Content.Instance.t() | nil,
          steps: [step()],
          result: localized() | nil,
          result_html: localized() | nil
        }
end
