defmodule NetLabWeb.NotFoundError do
  @moduledoc """
  Exception raised when a requested topic or resource does not exist or is not yet ready,
  rendered by Phoenix as HTTP 404.
  """
  defexception message: "Resource not found", plug_status: 404
end
