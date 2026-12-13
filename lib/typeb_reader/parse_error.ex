defmodule TypebReader.ParseError do
  @moduledoc "Says on which line of the message reading failed, and why."

  defexception [:line, :detail]

  @type t :: %__MODULE__{line: pos_integer(), detail: String.t()}

  @impl true
  def message(%{line: line, detail: detail}), do: "line #{line}: #{detail}"

  @doc false
  def error(line, detail), do: {:error, %__MODULE__{line: line, detail: detail}}
end
