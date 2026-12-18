defmodule NetLab.Generators.Builder do
  @moduledoc """
  Behaviour implemented by domain-specific seeded problem generator modules.

  Each builder declares the generator IDs it supports via `supported_generators/0`
  and implements `build/3` using explicit `:rand.state()` (`:exsss`) so generated
  instances remain 100% deterministic for any `{generator_id, params, seed}`.
  """

  @callback supported_generators() :: [String.t()]
  @callback build(generator_id :: String.t(), params :: map(), rng :: :rand.state()) :: map()
end
