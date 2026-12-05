defmodule NetLab.Content.Error do
  @moduledoc """
  Raised when a content file in `content/` fails structural or schema validation.
  Always records the offending `:file` and `:field`.
  """

  defexception [:file, :field, :reason, :message]

  @impl Exception
  def exception(opts) do
    file = Keyword.fetch!(opts, :file)
    field = Keyword.get(opts, :field, "<root>")
    reason = Keyword.fetch!(opts, :reason)
    message = "invalid content in #{file} (field #{field}): #{reason}"

    %__MODULE__{
      file: file,
      field: field,
      reason: reason,
      message: message
    }
  end
end
