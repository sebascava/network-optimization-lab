defmodule NetLab.Content.Part do
  @moduledoc """
  One sub-question `(a)`, `(b)`, ... of a static exercise.
  """

  @enforce_keys [:id, :prompt, :prompt_html, :answer, :solution, :solution_html]
  defstruct [
    :id,
    :prompt,
    :prompt_html,
    :answer,
    :solution,
    :solution_html,
    hints: [],
    hints_html: []
  ]

  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          id: String.t(),
          prompt: localized(),
          prompt_html: localized(),
          answer: NetLab.Content.Answer.t(),
          hints: [localized()],
          hints_html: [localized()],
          solution: %{key: localized(), full: localized()},
          solution_html: %{key: localized(), full: localized()}
        }
end
