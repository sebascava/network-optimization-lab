defmodule NetLab.Content.CodeExercise do
  @moduledoc """
  Browser-executed Python Code Lab exercise loaded from `content/code/<topic>/<id>/`.
  """

  @enforce_keys [
    :id,
    :topic,
    :order,
    :level,
    :minutes,
    :title,
    :goal,
    :goal_html,
    :packages,
    :worked_example,
    :task,
    :task_html,
    :function,
    :starter_code,
    :solution_code,
    :tests_code
  ]
  defstruct [
    :id,
    :topic,
    :order,
    :level,
    :minutes,
    :title,
    :goal,
    :goal_html,
    :packages,
    :worked_example,
    :task,
    :task_html,
    :function,
    :explore,
    :explore_html,
    :notebook,
    :starter_code,
    :solution_code,
    :tests_code,
    hints: [],
    hints_html: []
  ]

  @type level :: :use | :complete | :scale
  @type localized :: %{en: String.t(), es: String.t() | nil}

  @type t :: %__MODULE__{
          id: String.t(),
          topic: String.t(),
          order: pos_integer(),
          level: level(),
          minutes: pos_integer(),
          title: localized(),
          goal: localized(),
          goal_html: localized(),
          packages: [String.t()],
          worked_example: %{
            explanation: localized(),
            explanation_html: localized(),
            code: String.t(),
            expected_output: String.t() | nil
          },
          task: localized(),
          task_html: localized(),
          function: %{name: String.t(), signature: String.t()},
          hints: [localized()],
          hints_html: [localized()],
          explore: localized() | nil,
          explore_html: localized() | nil,
          notebook: %{gurobi_variant: boolean()} | nil,
          starter_code: String.t(),
          solution_code: String.t(),
          tests_code: String.t()
        }
end
