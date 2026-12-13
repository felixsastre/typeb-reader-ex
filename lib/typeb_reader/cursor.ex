defmodule TypebReader.Cursor do
  @moduledoc false
  # Walks the lines of a message, counting them from 1.

  alias TypebReader.ParseError

  @max_line_length 63

  defstruct lines: [], number: 1

  # Only LF, or CR followed by LF, ends a line. One break at the end of the text ends the
  # last line and is not a line. A CR anywhere else stays in its line, and peek refuses it.
  def new(text) do
    case text |> String.split(["\r\n", "\n"]) |> Enum.split(-1) do
      # the text ended with a line break
      {[_ | _] = lines, [""]} -> %__MODULE__{lines: lines}
      {lines, last_line} -> %__MODULE__{lines: lines ++ last_line}
    end
  end

  def advance(%__MODULE__{lines: [_ | rest], number: number} = cursor),
    do: %{cursor | lines: rest, number: number + 1}

  # The current line, which may be absent. It is not consumed.
  def peek(%__MODULE__{lines: []}), do: :none

  def peek(%__MODULE__{lines: [line | _], number: number}) do
    cond do
      String.contains?(line, "\r") ->
        ParseError.error(number, "carriage return outside a line break")

      too_long?(line) ->
        ParseError.error(
          number,
          "line has #{count_characters(line)} characters, the limit is #{@max_line_length}"
        )

      true ->
        {:ok, line}
    end
  end

  # A character takes at least one byte, so a short binary needs no counting.
  defp too_long?(line) do
    byte_size(line) > @max_line_length and count_characters(line) > @max_line_length
  end

  defp count_characters(line), do: length(String.codepoints(line))

  # peek for a line that must be there.
  def need(%__MODULE__{number: number} = cursor, what) do
    with :none <- peek(cursor), do: ParseError.error(number, "missing #{what} line")
  end
end
