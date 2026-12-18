defmodule NetLab.Generators.Impl do
  @moduledoc """
  Declarative registry dispatching each generator ID to its domain builder
  implementing `NetLab.Generators.Builder`.
  """

  alias NetLab.Generators.{
    FlowAndTransport,
    MstAndSetCover,
    ShortestPath,
    ToursAndVrp
  }

  @builders [
    ShortestPath,
    MstAndSetCover,
    FlowAndTransport,
    ToursAndVrp
  ]

  @registry (for mod <- @builders,
                 id <- mod.supported_generators(),
                 into: %{} do
               {id, mod}
             end)

  @doc """
  Returns all registered generator IDs.
  """
  @spec supported_generators() :: [String.t()]
  def supported_generators, do: Map.keys(@registry)

  @doc """
  Dispatches `generator_id` to its registered `NetLab.Generators.Builder` module.
  Raises `ArgumentError` if `generator_id` is unknown.
  """
  @spec build(String.t(), map(), :rand.state()) :: map()
  def build(generator_id, params, rng) when is_binary(generator_id) do
    case Map.fetch(@registry, generator_id) do
      {:ok, builder_mod} ->
        builder_mod.build(generator_id, params, rng)

      :error ->
        raise ArgumentError, "unknown generator module id: #{inspect(generator_id)}"
    end
  end
end
