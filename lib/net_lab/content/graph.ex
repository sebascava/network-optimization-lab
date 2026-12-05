defmodule NetLab.Content.Graph do
  @moduledoc """
  Network graph definition from a content `instance`.
  """

  @enforce_keys [:directed, :vertices, :edges]
  defstruct [:directed, :vertices, :edges]

  @type vertex :: %{
          id: String.t(),
          label: %{en: String.t(), es: String.t() | nil} | nil,
          x: number() | nil,
          y: number() | nil
        }

  @type edge :: %{
          u: String.t(),
          v: String.t(),
          w: number() | nil,
          l: number() | nil,
          c: number() | nil,
          x: number() | nil
        }

  @type t :: %__MODULE__{
          directed: boolean(),
          vertices: [vertex()],
          edges: [edge()]
        }
end
