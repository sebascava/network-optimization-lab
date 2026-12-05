defmodule NetLab.Content.Markdown do
  @moduledoc """
  Converts Markdown content to HTML at compile time while keeping LaTeX math
  delimiters (`$...$` and `$$...$$`) completely untouched for client-side KaTeX.
  """

  @mdex_opts [
    extension: [
      table: true,
      strikethrough: true,
      autolink: true
    ]
  ]

  @doc """
  Converts a Markdown string into HTML, preserving inline `$...$` and display `$$...$$`
  math blocks verbatim (with `&`, `<`, `>` HTML-escaped so browser HTML parsing never
  corrupts math tokens before KaTeX runs).
  """
  @spec to_html(String.t()) :: String.t()
  def to_html(markdown) when is_binary(markdown) do
    {protected, tokens} = protect_math(markdown)

    html =
      protected
      |> MDEx.to_html!(@mdex_opts)
      |> String.trim()

    restore_math(html, tokens)
  end

  @doc """
  Converts a localised map `%{en: ..., es: ...}` of Markdown strings into HTML.
  """
  @spec localized_to_html(%{en: String.t(), es: String.t() | nil} | nil) ::
          %{en: String.t(), es: String.t() | nil} | nil
  def localized_to_html(nil), do: nil

  def localized_to_html(%{en: en, es: es}) do
    %{
      en: to_html(en),
      es: if(is_binary(es), do: to_html(es), else: nil)
    }
  end

  @doc """
  Checks whether unescaped `$` characters are balanced in `text`.
  """
  @spec dollars_balanced?(String.t()) :: boolean()
  def dollars_balanced?(text) when is_binary(text) do
    rem(count_unescaped_dollars(text, 0), 2) == 0
  end

  defp count_unescaped_dollars(<<>>, acc), do: acc

  defp count_unescaped_dollars(<<"\\\\", rest::binary>>, acc),
    do: count_unescaped_dollars(rest, acc)

  defp count_unescaped_dollars(<<"\\$", rest::binary>>, acc),
    do: count_unescaped_dollars(rest, acc)

  defp count_unescaped_dollars(<<"$", rest::binary>>, acc),
    do: count_unescaped_dollars(rest, acc + 1)

  defp count_unescaped_dollars(<<_::utf8, rest::binary>>, acc),
    do: count_unescaped_dollars(rest, acc)

  # Left-to-right scanner that skips fenced/inline code and extracts math segments.

  defp protect_math(text) do
    {iodata, tokens, _idx} = scan_outside(text, [], %{}, 0)
    {IO.iodata_to_binary(Enum.reverse(iodata)), tokens}
  end

  defp scan_outside(<<>>, acc, tokens, idx), do: {acc, tokens, idx}

  defp scan_outside(<<"```", rest::binary>>, acc, tokens, idx) do
    {fence_body, after_fence} = take_until_fence(rest, [])
    chunk = ["```", fence_body]
    scan_outside(after_fence, [chunk | acc], tokens, idx)
  end

  defp scan_outside(<<"`", _::binary>> = bin, acc, tokens, idx) do
    {ticks, after_open} = take_backticks(bin, 0)
    tick_str = String.duplicate("`", ticks)
    {code_body, after_close} = take_until_backticks(after_open, tick_str, [])
    scan_outside(after_close, [[tick_str, code_body] | acc], tokens, idx)
  end

  defp scan_outside(<<"\\\\", rest::binary>>, acc, tokens, idx) do
    scan_outside(rest, ["\\\\" | acc], tokens, idx)
  end

  defp scan_outside(<<"\\$", rest::binary>>, acc, tokens, idx) do
    scan_outside(rest, ["\\$" | acc], tokens, idx)
  end

  defp scan_outside(<<"$$", rest::binary>>, acc, tokens, idx) do
    case take_math_until(rest, "$$", []) do
      {:ok, body, after_math} ->
        placeholder = placeholder_key(idx)
        raw_math = IO.iodata_to_binary(["$$", body, "$$"])

        scan_outside(
          after_math,
          [placeholder | acc],
          Map.put(tokens, placeholder, raw_math),
          idx + 1
        )

      :unclosed ->
        scan_outside(rest, ["$$" | acc], tokens, idx)
    end
  end

  defp scan_outside(<<"$", rest::binary>>, acc, tokens, idx) do
    case take_math_until(rest, "$", []) do
      {:ok, body, after_math} ->
        placeholder = placeholder_key(idx)
        raw_math = IO.iodata_to_binary(["$", body, "$"])

        scan_outside(
          after_math,
          [placeholder | acc],
          Map.put(tokens, placeholder, raw_math),
          idx + 1
        )

      :unclosed ->
        scan_outside(rest, ["$" | acc], tokens, idx)
    end
  end

  defp scan_outside(<<ch::utf8, rest::binary>>, acc, tokens, idx) do
    scan_outside(rest, [<<ch::utf8>> | acc], tokens, idx)
  end

  defp take_until_fence(<<>>, acc), do: {Enum.reverse(acc), <<>>}
  defp take_until_fence(<<"```", rest::binary>>, acc), do: {Enum.reverse(["```" | acc]), rest}

  defp take_until_fence(<<ch::utf8, rest::binary>>, acc) do
    take_until_fence(rest, [<<ch::utf8>> | acc])
  end

  defp take_backticks(<<"`", rest::binary>>, n), do: take_backticks(rest, n + 1)
  defp take_backticks(rest, n), do: {n, rest}

  defp take_until_backticks(<<>>, _delim, acc), do: {Enum.reverse(acc), <<>>}

  defp take_until_backticks(bin, delim, acc) do
    delim_size = byte_size(delim)

    case bin do
      <<^delim::binary-size(delim_size), rest::binary>> ->
        if String.starts_with?(rest, "`") do
          {ticks, after_ticks} = take_backticks(bin, 0)
          run = String.duplicate("`", ticks)
          take_until_backticks(after_ticks, delim, [run | acc])
        else
          {Enum.reverse([delim | acc]), rest}
        end

      <<ch::utf8, rest::binary>> ->
        take_until_backticks(rest, delim, [<<ch::utf8>> | acc])
    end
  end

  defp take_math_until(<<>>, _delim, _acc), do: :unclosed

  defp take_math_until(<<"\\\\", rest::binary>>, delim, acc) do
    take_math_until(rest, delim, ["\\\\" | acc])
  end

  defp take_math_until(<<"\\$", rest::binary>>, delim, acc) do
    take_math_until(rest, delim, ["\\$" | acc])
  end

  defp take_math_until(<<"$$", rest::binary>>, "$$", acc) do
    {:ok, Enum.reverse(acc), rest}
  end

  defp take_math_until(<<"$", rest::binary>>, "$", acc) do
    {:ok, Enum.reverse(acc), rest}
  end

  defp take_math_until(<<ch::utf8, rest::binary>>, delim, acc) do
    take_math_until(rest, delim, [<<ch::utf8>> | acc])
  end

  defp placeholder_key(idx), do: "NLBMATHTOKEN#{idx}END"

  defp restore_math(html, tokens) when map_size(tokens) == 0, do: html

  defp restore_math(html, tokens) do
    Enum.reduce(tokens, html, fn {placeholder, raw_math}, acc ->
      String.replace(acc, placeholder, escape_math_for_html(raw_math))
    end)
  end

  defp escape_math_for_html(raw_math) do
    raw_math
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end
end
