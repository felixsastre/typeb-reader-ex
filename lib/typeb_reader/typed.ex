defmodule TypebReader.Typed do
  @moduledoc false
  # What the typed readers share.

  alias TypebReader.{Kinds, Message, ParseError}

  import ParseError, only: [error: 2]

  # A message that was never read has no line of its own, so the error is on line 1.
  def check_type(%Message{type: type}, type) when is_binary(type), do: :ok

  def check_type(%Message{type: type, type_line: line}, wanted) when is_binary(type),
    do: error(line, "message type is #{type}, not #{wanted}")

  def check_type(_, _), do: error(1, "there is no message: it was not read")

  # The value must be there.
  def required(message, kind, name) do
    {text, line} = Message.locate(message, [name])
    parse_at(kind, text, line)
  end

  # The first of the names that was captured, or nil when none was.
  def optional(message, kind, names) do
    case Message.locate(message, names) do
      {nil, _} -> {:ok, nil}
      {text, line} -> parse_at(kind, text, line)
    end
  end

  # A value that was not captured is read as an empty text, which no kind accepts.
  def parse_at(kind, text, line) do
    with {:error, reason} <- Kinds.parse(kind, text || ""), do: error(line, reason)
  end
end
