defmodule NetLab.Content.TopicEntry do
  @moduledoc """
  Summary entry for a topic listed in `content/topics/index.yml`.
  """

  @enforce_keys [:slug, :order, :status, :title]
  defstruct [:slug, :order, :status, :title]

  @type status :: :ready | :coming_soon
  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          slug: String.t(),
          order: pos_integer(),
          status: status(),
          title: localized()
        }
end
