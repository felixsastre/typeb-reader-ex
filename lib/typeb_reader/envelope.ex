defmodule TypebReader.Envelope do
  @moduledoc false
  # The priority line and the origin line.

  alias TypebReader.{Cursor, Kinds, Message, Moment, ParseError}

  @priorities ["QD", "QK", "QU"]
  # 3 letters of location, 2 of function and 2 characters of airline.
  @address "[A-Z]{5}[A-Z0-9]{2}"

  def read(cursor) do
    with {:ok, line} <- Cursor.need(cursor, "priority"),
         {:ok, priority, destinations} <- on_line(read_priority(line), cursor),
         cursor = Cursor.advance(cursor),
         {:ok, line} <- Cursor.need(cursor, "origin"),
         {:ok, origin, day, time} <- on_line(read_origin(line), cursor) do
      message = %Message{
        priority: priority,
        destinations: destinations,
        origin: origin,
        sent_day: day,
        sent_time: time
      }

      {:ok, message, Cursor.advance(cursor)}
    end
  end

  # Turns an error text into a ParseError for the current line.
  defp on_line({:error, detail}, cursor), do: ParseError.error(cursor.number, detail)
  defp on_line(ok, _cursor), do: ok

  defp read_priority(line) do
    if single_spaced?(line) do
      priority_fields(String.split(line, " "), line)
    else
      {:error,
       "#{inspect(line)}: fields are separated by exactly one space, " <>
         "with no leading or trailing whitespace"}
    end
  end

  defp priority_fields([_], line), do: {:error, "#{inspect(line)} has no destination address"}

  defp priority_fields([code | _], _) when code not in @priorities,
    do: {:error, "unknown priority code #{inspect(code)}"}

  defp priority_fields([code | destinations], _) do
    case Enum.reject(destinations, &address?/1) do
      [] ->
        {:ok, code, destinations}

      [address | _] ->
        {:error,
         "address #{inspect(address)} is not 3 letters of location, 2 of function and 2 of airline"}
    end
  end

  # One space between fields: none leading or trailing, and no other whitespace.
  defp single_spaced?(line) do
    not String.starts_with?(line, " ") and not String.ends_with?(line, " ") and
      not String.contains?(line, "  ") and
      Enum.all?(String.codepoints(line), &(&1 == " " or String.trim(&1) != ""))
  end

  defp address?(text), do: Regex.match?(~r/\A#{@address}\z/, text)

  defp read_origin(line) do
    with [_, origin, stamp] <- Regex.run(~r/\A\.(#{@address}) ([0-9]{6})\z/, line),
         {:ok, %Moment{day: day, time: time}} <- Kinds.parse(:moment, stamp) do
      {:ok, origin, day, time}
    else
      nil ->
        {:error, "#{inspect(line)} is not an origin line (a period, the address and ddhhmm)"}

      {:error, _} ->
        {:error, "#{inspect(line)} has a timestamp that is not a day, hour and minute"}
    end
  end
end
