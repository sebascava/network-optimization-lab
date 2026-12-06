defmodule NetLab.Content.Loader do
  @moduledoc """
  Compile-time loader for `content/`.

  Reads `content/topics/index.yml`, every `ready` topic folder, and Code Lab exercises
  at compile time, registering `@external_resource` on every file so Mix automatically
  recompiles when content changes.
  """

  alias NetLab.Content.Parser

  @content_dir Path.expand("../../../content", __DIR__)
  @loaded Parser.load_dir!(@content_dir)
  @tracked_files Parser.list_content_files(@content_dir)
  @tracked_hash @tracked_files |> Enum.join("\n") |> :erlang.md5()

  for file <- @loaded.files do
    @external_resource file
  end

  @doc false
  def __mix_recompile__? do
    @content_dir |> Parser.list_content_files() |> Enum.join("\n") |> :erlang.md5() !=
      @tracked_hash
  end

  @doc """
  Returns all topic index entries in course order (`ready` and `coming_soon`).
  """
  def index, do: @loaded.index

  @doc """
  Returns the map of `slug => %NetLab.Content.Topic{}` for all `ready` topics.
  """
  def topics_map, do: @loaded.topics

  @doc """
  Returns all `ready` `%NetLab.Content.Topic{}` structs in course order.
  """
  def ready_topics do
    for entry <- @loaded.index,
        entry.status == :ready,
        topic = Map.get(@loaded.topics, entry.slug),
        not is_nil(topic) do
      topic
    end
  end

  @doc """
  Returns all `%NetLab.Content.CodeExercise{}` structs sorted by topic and order.
  """
  def code_exercises, do: @loaded.code_exercises

  @doc """
  Loads and validates an arbitrary content directory tree (used at compile time and in tests).
  Raises `NetLab.Content.Error` naming the offending file and field when invalid.
  """
  defdelegate load_dir!(content_dir), to: Parser
end
