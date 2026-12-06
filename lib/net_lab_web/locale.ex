defmodule NetLabWeb.Locale do
  @moduledoc """
  Plug and LiveView lifecycle hooks for bilingual (`en` / `es`) locale resolution.

  Precedence:
  1. Explicit `?lang=` query parameter
  2. Stored user choice (`nol_locale` cookie)
  3. `Accept-Language` HTTP header
  4. Fallback to `"en"`
  """

  import Plug.Conn,
    only: [
      fetch_cookies: 1,
      get_req_header: 2,
      put_resp_cookie: 4,
      put_session: 3
    ]

  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1, push_event: 3]

  @locales ~w(en es)
  @default_locale "en"
  @cookie_key "nol_locale"
  @cookie_opts [max_age: 365 * 24 * 60 * 60, same_site: "Lax", http_only: false]

  @spec locales() :: [String.t()]
  def locales, do: @locales

  @spec default_locale() :: String.t()
  def default_locale, do: @default_locale

  @spec valid_locale?(term()) :: boolean()
  def valid_locale?(locale) when is_binary(locale), do: locale in @locales
  def valid_locale?(_), do: false

  # Plug callbacks

  def init(opts), do: opts

  def call(conn, _opts) do
    conn = fetch_cookies(conn)
    explicit = valid_or_nil(conn.params["lang"])
    stored = valid_or_nil(conn.req_cookies[@cookie_key])
    header = parse_accept_language(get_req_header(conn, "accept-language"))

    locale = explicit || stored || header || @default_locale

    Gettext.put_locale(NetLabWeb.Gettext, locale)

    conn =
      conn
      |> put_session(:locale, locale)
      |> Plug.Conn.assign(:locale, locale)

    if explicit do
      put_resp_cookie(conn, @cookie_key, locale, @cookie_opts)
    else
      conn
    end
  end

  # LiveView on_mount callback

  def on_mount(:default, params, session, socket) do
    explicit = valid_or_nil(params["lang"])

    locale =
      explicit ||
        valid_or_nil(session["locale"]) ||
        @default_locale

    Gettext.put_locale(NetLabWeb.Gettext, locale)

    socket =
      socket
      |> Phoenix.Component.assign(:locale, locale)
      |> Phoenix.Component.assign(:current_path, "/")
      |> attach_hook(:locale_params, :handle_params, &handle_locale_params/3)

    {:cont, socket}
  end

  defp handle_locale_params(params, uri, socket) do
    parsed_uri = URI.parse(uri)

    current_path =
      case parsed_uri.query do
        q when is_binary(q) and q != "" -> "#{parsed_uri.path || "/"}?#{q}"
        _ -> parsed_uri.path || "/"
      end

    socket =
      case valid_or_nil(params["lang"]) do
        nil ->
          Gettext.put_locale(NetLabWeb.Gettext, socket.assigns.locale)
          socket

        locale ->
          Gettext.put_locale(NetLabWeb.Gettext, locale)
          socket = Phoenix.Component.assign(socket, :locale, locale)

          if connected?(socket) do
            push_event(socket, "locale:changed", %{locale: locale})
          else
            socket
          end
      end

    {:cont, Phoenix.Component.assign(socket, :current_path, current_path)}
  end

  @doc """
  Builds a path with `?lang=<locale>` while preserving existing query parameters.
  """
  @spec switch_locale_path(String.t(), String.t(), map()) :: String.t()
  def switch_locale_path(path_or_uri, locale, extra_params \\ %{}) when locale in @locales do
    parsed = URI.parse(path_or_uri)
    base_path = parsed.path || "/"

    existing_params =
      case parsed.query do
        q when is_binary(q) and q != "" -> URI.decode_query(q)
        _ -> %{}
      end

    extra_string_params =
      Map.new(extra_params, fn {k, v} -> {to_string(k), to_string(v)} end)

    query =
      existing_params
      |> Map.merge(extra_string_params)
      |> Map.put("lang", locale)
      |> Enum.sort_by(fn {k, _v} -> k end)
      |> URI.encode_query()

    "#{base_path}?#{query}"
  end

  @doc """
  Parses `Accept-Language` header values according to RFC 9110 quality weights
  and returns the highest-priority supported locale (`"en"` or `"es"`), or `nil`.
  """
  @spec parse_accept_language([String.t()]) :: String.t() | nil
  def parse_accept_language([]), do: nil

  def parse_accept_language(headers) when is_list(headers) do
    headers
    |> Enum.join(",")
    |> String.split(",", trim: true)
    |> Enum.with_index()
    |> Enum.flat_map(fn {entry, idx} ->
      case parse_language_range(entry) do
        {:ok, tag, q} when q > 0.0 -> [{tag, q, idx}]
        _ -> []
      end
    end)
    |> Enum.sort_by(fn {_tag, q, idx} -> {-q, idx} end)
    |> Enum.find_value(fn {tag, _q, _idx} ->
      primary =
        tag
        |> String.downcase()
        |> String.split("-", parts: 2)
        |> List.first()

      valid_or_nil(primary)
    end)
  end

  defp parse_language_range(entry) do
    case String.split(String.trim(entry), ";", trim: true) do
      [tag | params] ->
        q = parse_quality(params)
        {:ok, String.trim(tag), q}

      _ ->
        :error
    end
  end

  defp parse_quality([]), do: 1.0

  defp parse_quality(params) do
    Enum.find_value(params, 1.0, fn param ->
      case String.split(String.trim(param), "=", parts: 2) do
        ["q", val] ->
          case Float.parse(String.trim(val)) do
            {num, ""} when num >= 0.0 and num <= 1.0 -> num
            _ -> 0.0
          end

        _ ->
          nil
      end
    end)
  end

  defp valid_or_nil(val) do
    if valid_locale?(val), do: val, else: nil
  end
end
