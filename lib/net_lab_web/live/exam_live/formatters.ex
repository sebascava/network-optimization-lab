defmodule NetLabWeb.ExamLive.Formatters do
  @moduledoc """
  Pure clock and duration formatting helpers shared by `NetLabWeb.ExamLive` views.
  """

  def format_clock(total_seconds) when is_integer(total_seconds) do
    safe = max(total_seconds, 0)
    hrs = div(safe, 3600)
    mins = div(rem(safe, 3600), 60)
    secs = rem(safe, 60)

    if hrs > 0 do
      "#{pad2(hrs)}:#{pad2(mins)}:#{pad2(secs)}"
    else
      "#{pad2(mins)}:#{pad2(secs)}"
    end
  end

  def format_clock(_), do: "00:00"

  defp pad2(n), do: n |> Integer.to_string() |> String.pad_leading(2, "0")

  def format_duration(seconds) when is_integer(seconds) and seconds > 0 do
    mins = div(seconds, 60)
    rem_s = rem(seconds, 60)

    cond do
      mins >= 60 -> "#{div(mins, 60)}h #{rem(mins, 60)}m"
      mins > 0 and rem_s > 0 -> "#{mins}m #{rem_s}s"
      mins > 0 -> "#{mins}m"
      true -> "#{rem_s}s"
    end
  end

  def format_duration(_), do: "0m"
end
