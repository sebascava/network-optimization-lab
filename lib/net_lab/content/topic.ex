defmodule NetLab.Content.Topic do
  @moduledoc """
  Full loaded topic (`status: :ready`), combining `topic.yml` and `theory.{en,es}.md`.
  """

  @enforce_keys [
    :slug,
    :order,
    :status,
    :title,
    :summary,
    :summary_html,
    :essentials,
    :essentials_html,
    :theory,
    :theory_html,
    :theory_toc
  ]
  defstruct [
    :slug,
    :order,
    :status,
    :title,
    :summary,
    :summary_html,
    :essentials,
    :essentials_html,
    :theory,
    :theory_html,
    :theory_toc,
    prerequisites: [],
    notation: [],
    algorithms: [],
    worked_examples: [],
    exercises: [],
    generators: [],
    flashcards: [],
    mistakes: [],
    mistakes_html: []
  ]

  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          slug: String.t(),
          order: pos_integer(),
          status: :ready | :coming_soon,
          title: localized(),
          summary: localized(),
          summary_html: localized(),
          prerequisites: [String.t()],
          essentials: [localized()],
          essentials_html: [localized()],
          theory: %{en: String.t(), es: String.t()},
          theory_html: %{en: String.t(), es: String.t()},
          theory_toc: %{
            en: [NetLab.Content.Markdown.toc_entry()],
            es: [NetLab.Content.Markdown.toc_entry()]
          },
          notation: [NetLab.Content.NotationItem.t()],
          algorithms: [NetLab.Content.Algorithm.t()],
          worked_examples: [NetLab.Content.WorkedExample.t()],
          exercises: [NetLab.Content.Exercise.t()],
          generators: [NetLab.Content.GeneratorSpec.t()],
          flashcards: [NetLab.Content.Flashcard.t()],
          mistakes: [localized()],
          mistakes_html: [localized()]
        }
end
