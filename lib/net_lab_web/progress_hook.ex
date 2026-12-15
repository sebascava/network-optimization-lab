defmodule NetLabWeb.ProgressHook do
  @moduledoc """
  Global LiveView `on_mount` lifecycle hook synchronising browser-only progress
  (`localStorage` key `"nol:progress:v1"`) into socket assigns without any server-side
  storage (`docs/ARCHITECTURE.md` §6).

  Responsibilities:
    * Initializes `@progress`, `@progress_loaded?`, and `@progress_notice`.
    * Handles `"progress:loaded"` pushed by the `Progress` JS hook on connect, running
      server-side `NetLab.Progress.validate_and_migrate/2` and invoking the active
      LiveView's optional `on_progress_loaded/1` callback to refresh derived assigns.
    * Surfaces visible bilingual banners when a legacy document is migrated or a
      corrupted document is backed up under `nol:progress:corrupt:<timestamp>` and reset.
    * Automatically tracks `last_visited` whenever the user visits `/topics/...`.
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1, push_event: 3]

  alias NetLab.Progress

  def on_mount(:default, _params, _session, socket) do
    locale = socket.assigns[:locale] || "en"

    socket =
      socket
      |> assign(:progress, Progress.new(locale))
      |> assign(:progress_loaded?, false)
      |> assign(:progress_notice, nil)
      |> assign(:progress_uri, nil)
      |> attach_hook(:progress_track_params, :handle_params, &handle_progress_params/3)
      |> attach_hook(:progress_sync_events, :handle_event, &handle_progress_event/3)

    {:cont, socket}
  end

  defp handle_progress_params(_params, uri, socket) do
    socket = assign(socket, :progress_uri, uri)

    socket =
      if connected?(socket) and socket.assigns.progress_loaded? do
        maybe_push_last_visited(socket, uri)
      else
        socket
      end

    {:cont, socket}
  end

  defp handle_progress_event("progress:loaded", payload, socket) when is_map(payload) do
    locale = socket.assigns[:locale] || "en"
    {raw_doc, client_status, backup_key, client_from_ver} = unwrap_loaded_payload(payload)

    {doc, notice, should_replace?} =
      cond do
        client_status == "corrupt_reset" ->
          clean =
            case Progress.validate_and_migrate(raw_doc, locale) do
              {:ok, valid, _} -> valid
              {:error, _} -> Progress.new(locale)
            end

          {clean, %{kind: :corrupt_reset, backup_key: backup_key, from_version: nil}, false}

        true ->
          case Progress.validate_and_migrate(raw_doc, locale) do
            {:ok, valid, %{migrated?: true, from_version: from_ver}} ->
              {valid,
               %{kind: :migrated, backup_key: nil, from_version: client_from_ver || from_ver},
               client_status != "migrated"}

            {:ok, valid, %{migrated?: false}} ->
              notice =
                if client_status == "migrated" do
                  %{kind: :migrated, backup_key: nil, from_version: client_from_ver || 0}
                else
                  socket.assigns.progress_notice
                end

              {valid, notice, false}

            {:error, _reason} ->
              fresh = Progress.new(locale)
              {fresh, %{kind: :corrupt_reset, backup_key: backup_key, from_version: nil}, true}
          end
      end

    socket =
      socket
      |> assign(:progress, doc)
      |> assign(:progress_loaded?, true)
      |> assign(:progress_notice, notice)

    socket =
      if should_replace? and connected?(socket) do
        push_event(socket, "progress:replace", %{doc: doc})
      else
        socket
      end

    socket =
      case socket.assigns[:progress_uri] do
        uri when is_binary(uri) -> maybe_push_last_visited(socket, uri)
        _ -> socket
      end

    socket = notify_view_progress_updated(socket)

    {:halt, socket}
  end

  defp handle_progress_event("progress:loaded", _non_map_payload, socket) do
    locale = socket.assigns[:locale] || "en"
    fresh = Progress.new(locale)

    socket =
      socket
      |> assign(:progress, fresh)
      |> assign(:progress_loaded?, true)
      |> assign(:progress_notice, %{kind: :corrupt_reset, backup_key: nil, from_version: nil})

    socket =
      if connected?(socket) do
        push_event(socket, "progress:replace", %{doc: fresh})
      else
        socket
      end

    {:halt, notify_view_progress_updated(socket)}
  end

  defp handle_progress_event("progress:dismiss_notice", _params, socket) do
    {:halt, assign(socket, :progress_notice, nil)}
  end

  defp handle_progress_event(_event, _params, socket) do
    {:cont, socket}
  end

  defp unwrap_loaded_payload(payload) do
    if Map.has_key?(payload, "doc") do
      {
        Map.get(payload, "doc"),
        Map.get(payload, "status"),
        sanitize_backup_key(Map.get(payload, "backup_key")),
        Map.get(payload, "from_version")
      }
    else
      meta = Map.get(payload, "_meta") || %{}

      {
        Map.drop(payload, ["_meta"]),
        is_map(meta) && Map.get(meta, "status"),
        is_map(meta) && sanitize_backup_key(Map.get(meta, "backup_key")),
        is_map(meta) && Map.get(meta, "from_version")
      }
    end
  end

  defp sanitize_backup_key(key) when is_binary(key) do
    trimmed = String.trim(key)

    if String.starts_with?(trimmed, "nol:progress:corrupt:") and byte_size(trimmed) <= 80 do
      trimmed
    else
      nil
    end
  end

  defp sanitize_backup_key(_), do: nil

  defp maybe_push_last_visited(socket, uri) do
    {updated_doc, delta} = Progress.record_last_visited(socket.assigns.progress, uri)

    if delta == %{} do
      socket
    else
      socket
      |> assign(:progress, updated_doc)
      |> then(fn s ->
        if connected?(s), do: push_event(s, "progress:save", delta), else: s
      end)
    end
  end

  defp notify_view_progress_updated(socket) do
    view = socket.view

    if is_atom(view) and Code.ensure_loaded?(view) and
         function_exported?(view, :on_progress_loaded, 1) do
      view.on_progress_loaded(socket)
    else
      socket
    end
  end
end
