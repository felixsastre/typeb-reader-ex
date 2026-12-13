defmodule TypebReader.Message do
  @moduledoc "A message split into its envelope and its body, read with the grammar of its type."

  defstruct [
    :priority,
    :origin,
    :sent_day,
    :sent_time,
    :type,
    # the line of the message type, where the body starts
    :type_line,
    destinations: [],
    # the body lines that matched, in order, as {number, name, captures}
    lines: [],
    # capture name => {first non-empty value, its line}
    values: %{}
  ]

  @type t :: %__MODULE__{}

  @doc "The first non-empty text captured under `name` by the grammar, or `nil`."
  @spec value(t(), String.t()) :: String.t() | nil
  def value(%__MODULE__{} = message, name), do: elem(locate(message, [name]), 0)

  @doc false
  # The first value captured under one of the names, with its line. When nothing was
  # captured the line is that of the message type, the best place to report it.
  def locate(%__MODULE__{} = message, names) do
    not_captured = {nil, message.type_line}
    Enum.find_value(names, not_captured, fn name -> message.values[name] end)
  end
end
