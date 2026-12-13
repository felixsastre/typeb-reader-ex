defmodule TypebReader.SSM do
  @moduledoc "A Standard Schedule Message: NEW, CNL, RPL or TIM for one flight and one period."

  alias TypebReader.{Message, ParseError, Result, Typed}

  defmodule Leg do
    @moduledoc "One flight leg: where it leaves and arrives, and when."
    defstruct [:from, :to, :departure, :arrival]
    @type t :: %__MODULE__{from: String.t(), to: String.t(), departure: Time.t(), arrival: Time.t()}
  end

  defstruct [
    :action,
    :time_mode,
    :flight,
    :first_day,
    :last_day,
    :service_type,
    :aircraft_type,
    :configuration,
    days: [],
    legs: []
  ]

  @type t :: %__MODULE__{}

  @doc """
  Reads the typed values of a message already read. A failure is on the line that holds the
  value, or on the line of the message type when the message is not an SSM.
  """
  @spec from_message(Message.t()) :: {:ok, t()} | {:error, ParseError.t()}
  def from_message(message) do
    with :ok <- Typed.check_type(message, "SSM"),
         {:ok, first_day} <- Typed.required(message, :date, "start"),
         {:ok, last_day} <- Typed.required(message, :date, "end"),
         {:ok, days} <- Typed.required(message, :weekdays, "days"),
         {:ok, legs} <- legs(message.lines) do
      {:ok,
       %__MODULE__{
         action: Message.value(message, "action"),
         time_mode: Message.value(message, "time_mode"),
         flight: Message.value(message, "flight"),
         first_day: first_day,
         last_day: last_day,
         days: days,
         service_type: Message.value(message, "service"),
         aircraft_type: Message.value(message, "aircraft"),
         configuration: Message.value(message, "configuration"),
         legs: legs
       }}
    end
  end

  defp legs(lines) do
    lines
    |> Enum.filter(&match?({_, "leg", _}, &1))
    |> Result.traverse(&leg/1)
  end

  defp leg({line, _, values}) do
    with {:ok, departure} <- Typed.parse_at(:time, values["dep"], line),
         {:ok, arrival} <- Typed.parse_at(:time, values["arr"], line) do
      {:ok, %Leg{from: values["from"], to: values["to"], departure: departure, arrival: arrival}}
    end
  end
end
