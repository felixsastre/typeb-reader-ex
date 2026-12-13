defmodule TypebReader do
  @moduledoc """
  Reads IATA Type B teletype messages: the envelope, and a body described by a grammar.

      reader = TypebReader.new()
      {:ok, message} = TypebReader.read(reader, text)
      {:ok, ssm} = TypebReader.read_ssm(message)
  """

  alias TypebReader.{Body, Cursor, Envelope, Grammar, Grammars, Message, MVT, ParseError, SSM}

  defstruct grammars: %{}

  @type t :: %__MODULE__{}

  @doc """
  A reader that knows the built-in message types. It compiles their grammars, so build it
  once and reuse it.
  """
  @spec new() :: t()
  def new do
    built_in = Map.merge(Grammars.mvt(), Grammars.ssm())
    {:ok, reader} = add_grammar(%__MODULE__{}, built_in)
    reader
  end

  @doc """
  Teaches the reader the message types of a grammar. `%TypebReader{}` has none and can be
  given them here.
  """
  @spec add_grammar(t(), map()) :: {:ok, t()} | {:error, String.t()}
  def add_grammar(%__MODULE__{grammars: known} = reader, source) do
    with {:ok, added} <- Grammar.compile(source) do
      case Enum.find(Map.keys(added), &is_map_key(known, &1)) do
        nil -> {:ok, %{reader | grammars: Map.merge(known, added)}}
        type -> {:error, "message #{type} is already known"}
      end
    end
  end

  @doc "Splits the text into envelope and body and checks the body against its grammar."
  @spec read(t(), String.t()) :: {:ok, Message.t()} | {:error, ParseError.t()}
  def read(%__MODULE__{grammars: grammars}, text) when is_binary(text) do
    with {:ok, message, cursor} <- Envelope.read(Cursor.new(text)),
         {:ok, type} <- Cursor.need(cursor, "message type"),
         {:ok, rules} <- fetch_rules(grammars, type, cursor.number) do
      message = %{message | type: type, type_line: cursor.number}
      Body.read(rules, Cursor.advance(cursor), message)
    end
  end

  @doc "Typed values from an SSM. See `TypebReader.SSM`."
  defdelegate read_ssm(message), to: SSM, as: :from_message

  @doc "Typed values from an MVT. See `TypebReader.MVT`."
  defdelegate read_mvt(message), to: MVT, as: :from_message

  defp fetch_rules(grammars, type, line) do
    case grammars do
      %{^type => rules} -> {:ok, rules}
      _ -> ParseError.error(line, "no grammar for message type #{inspect(type)}")
    end
  end
end
