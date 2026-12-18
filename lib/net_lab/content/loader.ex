defmodule NetLab.Content.Loader do
  @moduledoc """
  Compile-time loader and read-only index for `content/`.

  Reads `content/topics/index.yml`, every `ready` topic folder, and Code Lab exercises
  at compile time, registering `@external_resource` on every file so Mix automatically
  recompiles when content changes. All lookup indexes are precomputed into static BEAM
  literal maps/lists so runtime queries in `NetLab.Content` are O(1) with zero per-process
  heap copies.
  """

  alias NetLab.Content.Parser

  @content_dir Path.expand("../../../content", __DIR__)
  @loaded Parser.load_dir!(@content_dir)
  @tracked_files Parser.list_content_files(@content_dir)
  @tracked_hash @tracked_files |> Enum.join("\n") |> :erlang.md5()

  @index @loaded.index
  @index_by_slug Map.new(@loaded.index, &{&1.slug, &1})
  @topics_map @loaded.topics
  @ready_topics (for entry <- @loaded.index,
                     entry.status == :ready,
                     topic = Map.get(@loaded.topics, entry.slug),
                     not is_nil(topic) do
                   topic
                 end)

  @exercises_map (for topic <- @ready_topics,
                      ex <- topic.exercises,
                      into: %{} do
                    {{topic.slug, ex.id}, ex}
                  end)

  @generators_map (for topic <- @ready_topics,
                       gen <- topic.generators,
                       into: %{} do
                     {{topic.slug, gen.id}, gen}
                   end)

  @code_exercises @loaded.code_exercises
  @code_exercises_by_topic Enum.group_by(@loaded.code_exercises, & &1.topic)
  @code_exercises_map Map.new(@loaded.code_exercises, &{{&1.topic, &1.id}, &1})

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
  def index, do: @index

  @doc """
  Returns the precomputed `slug => %NetLab.Content.TopicEntry{}` map.
  """
  def index_by_slug, do: @index_by_slug

  @doc """
  Returns the map of `slug => %NetLab.Content.Topic{}` for all `ready` topics.
  """
  def topics_map, do: @topics_map

  @doc """
  Returns all `ready` `%NetLab.Content.Topic{}` structs in course order.
  """
  def ready_topics, do: @ready_topics

  @doc """
  Returns the precomputed `{topic_slug, exercise_id} => %NetLab.Content.Exercise{}` map.
  """
  def exercises_map, do: @exercises_map

  @doc """
  Returns the precomputed `{topic_slug, generator_id} => %NetLab.Content.GeneratorSpec{}` map.
  """
  def generators_map, do: @generators_map

  @doc """
  Returns all `%NetLab.Content.CodeExercise{}` structs sorted by topic and order.
  """
  def code_exercises, do: @code_exercises

  @doc """
  Returns the precomputed `topic_slug => [%NetLab.Content.CodeExercise{}]` map.
  """
  def code_exercises_by_topic, do: @code_exercises_by_topic

  @doc """
  Returns the precomputed `{topic_slug, code_exercise_id} => %NetLab.Content.CodeExercise{}` map.
  """
  def code_exercises_map, do: @code_exercises_map

  @doc """
  Loads and validates an arbitrary content directory tree (used at compile time and in tests).
  Raises `NetLab.Content.Error` naming the offending file and field when invalid.
  """
  defdelegate load_dir!(content_dir), to: Parser
end
