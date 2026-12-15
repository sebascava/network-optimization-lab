defmodule NetLab.Content do
  @moduledoc """
  Public API for querying course topics, static exercises, generators, flashcards,
  and Code Lab exercises loaded from `content/` at compile time.
  """

  alias NetLab.Content.{CodeExercise, Exercise, GeneratorSpec, Loader, Topic, TopicEntry}

  @doc """
  Returns all topic entries from `content/topics/index.yml` in course order.
  """
  @spec index() :: [TopicEntry.t()]
  def index, do: Loader.index()

  @doc """
  Returns all `ready` `%Topic{}` structs in course order.
  """
  @spec topics() :: [Topic.t()]
  def topics, do: Loader.ready_topics()

  @doc """
  Fetches a `ready` topic by slug, returning `{:ok, topic}` or `:error`.
  """
  @spec topic(String.t()) :: {:ok, Topic.t()} | :error
  def topic(slug) when is_binary(slug) do
    Map.fetch(Loader.topics_map(), slug)
  end

  @doc """
  Fetches a `ready` topic by slug or raises `ArgumentError`.
  """
  @spec topic!(String.t()) :: Topic.t()
  def topic!(slug) when is_binary(slug) do
    case topic(slug) do
      {:ok, t} -> t
      :error -> raise ArgumentError, "unknown or not-yet-ready topic slug: #{inspect(slug)}"
    end
  end

  @doc """
  Fetches a static exercise by `(topic_slug, exercise_id)`, returning `{:ok, exercise}` or `:error`.
  """
  @spec exercise(String.t(), String.t()) :: {:ok, Exercise.t()} | :error
  def exercise(topic_slug, exercise_id) when is_binary(topic_slug) and is_binary(exercise_id) do
    with {:ok, t} <- topic(topic_slug),
         %Exercise{} = ex <- Enum.find(t.exercises, &(&1.id == exercise_id)) do
      {:ok, ex}
    else
      _ -> :error
    end
  end

  @doc """
  Fetches a static exercise by `(topic_slug, exercise_id)` or raises `ArgumentError`.
  """
  @spec exercise!(String.t(), String.t()) :: Exercise.t()
  def exercise!(topic_slug, exercise_id) when is_binary(topic_slug) and is_binary(exercise_id) do
    case exercise(topic_slug, exercise_id) do
      {:ok, ex} ->
        ex

      :error ->
        raise ArgumentError,
              "unknown exercise #{inspect(exercise_id)} in topic #{inspect(topic_slug)}"
    end
  end

  @doc """
  Fetches a generator specification by `(topic_slug, generator_id)`, returning `{:ok, spec}` or `:error`.
  """
  @spec generator(String.t(), String.t()) :: {:ok, GeneratorSpec.t()} | :error
  def generator(topic_slug, generator_id)
      when is_binary(topic_slug) and is_binary(generator_id) do
    with {:ok, t} <- topic(topic_slug),
         %GeneratorSpec{} = gen <- Enum.find(t.generators, &(&1.id == generator_id)) do
      {:ok, gen}
    else
      _ -> :error
    end
  end

  @doc """
  Fetches a generator specification by `(topic_slug, generator_id)` or raises `ArgumentError`.
  """
  @spec generator!(String.t(), String.t()) :: GeneratorSpec.t()
  def generator!(topic_slug, generator_id)
      when is_binary(topic_slug) and is_binary(generator_id) do
    case generator(topic_slug, generator_id) do
      {:ok, gen} ->
        gen

      :error ->
        raise ArgumentError,
              "unknown generator #{inspect(generator_id)} in topic #{inspect(topic_slug)}"
    end
  end

  @doc """
  Returns all Code Lab exercises across all topics.
  """
  @spec code_exercises() :: [CodeExercise.t()]
  def code_exercises, do: Loader.code_exercises()

  @doc """
  Returns all Code Lab exercises for `topic_slug` in order.
  """
  @spec code_exercises(String.t()) :: [CodeExercise.t()]
  def code_exercises(topic_slug) when is_binary(topic_slug) do
    Enum.filter(Loader.code_exercises(), &(&1.topic == topic_slug))
  end

  @doc """
  Fetches a Code Lab exercise by `(topic_slug, id)`, returning `{:ok, ex}` or `:error`.
  """
  @spec code_exercise(String.t(), String.t()) :: {:ok, CodeExercise.t()} | :error
  def code_exercise(topic_slug, id) when is_binary(topic_slug) and is_binary(id) do
    case Enum.find(Loader.code_exercises(), &(&1.topic == topic_slug and &1.id == id)) do
      %CodeExercise{} = ex -> {:ok, ex}
      nil -> :error
    end
  end

  @doc """
  Fetches a Code Lab exercise by `(topic_slug, id)` or raises `ArgumentError`.
  """
  @spec code_exercise!(String.t(), String.t()) :: CodeExercise.t()
  def code_exercise!(topic_slug, id) when is_binary(topic_slug) and is_binary(id) do
    case code_exercise(topic_slug, id) do
      {:ok, ex} ->
        ex

      :error ->
        raise ArgumentError,
              "unknown code exercise #{inspect(id)} in topic #{inspect(topic_slug)}"
    end
  end

  @doc """
  Returns the static download URL path for a Code Lab exercise's generated `.ipynb`
  notebook in the requested `locale` (`"en"` or `"es"`).
  """
  @spec notebook_path(CodeExercise.t(), String.t()) :: String.t()
  def notebook_path(%CodeExercise{topic: topic, id: id}, locale) do
    lang = if locale == "es", do: "es", else: "en"
    "/notebooks/#{topic}__#{id}.#{lang}.ipynb"
  end

  @doc """
  Returns the text for `locale` (`"en"` or `"es"`) from a localised field map,
  falling back to English when Spanish is absent.
  """
  @spec t(%{en: String.t(), es: String.t() | nil}, String.t() | atom()) :: String.t()
  def t(field, locale) do
    {text, _fallback?} = t_with_fallback(field, locale)
    text
  end

  @doc """
  Returns `{text, fallback_to_en?}` for a localised field map `%{en: ..., es: ...}`.
  When `locale` is `"es"` and `field.es` is missing, returns `{field.en, true}` so
  components can display an `"EN"` fallback badge.
  """
  @spec t_with_fallback(%{en: String.t(), es: String.t() | nil}, String.t() | atom()) ::
          {String.t(), boolean()}
  def t_with_fallback(%{en: en} = field, locale) when locale in ["es", :es] do
    case Map.get(field, :es) do
      es when is_binary(es) and es != "" -> {es, false}
      _ -> {en, true}
    end
  end

  def t_with_fallback(%{en: en}, _locale), do: {en, false}
end
