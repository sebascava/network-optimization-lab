defmodule NetLab.Content.Instance do
  @moduledoc """
  Problem or worked-example data instance (`:graph`, `:matrix`, or `:table`).
  """

  @enforce_keys [:kind]
  defstruct [:kind, :graph, :rows, :cols, :cells, :caption]

  @type kind :: :graph | :matrix | :table

  @type t :: %__MODULE__{
          kind: kind(),
          graph: NetLab.Content.Graph.t() | nil,
          rows: [String.t()] | nil,
          cols: [String.t()] | nil,
          cells: [[number() | String.t() | nil]] | nil,
          caption: %{en: String.t(), es: String.t() | nil} | nil
        }
end
