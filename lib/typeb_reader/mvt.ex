defmodule TypebReader.MVT do
  @moduledoc """
  A Movement message about one flight: a departure, an arrival or a delay notice. A time the
  message does not give is `nil`. All times are UTC.
  """

  alias TypebReader.{Message, Moment, ParseError, Result, Typed}

  defmodule Delay do
    @moduledoc "A delay code, kept as written, and how long the delay lasts."
    defstruct [:code, :minutes]
    @type t :: %__MODULE__{code: String.t(), minutes: non_neg_integer()}
  end

  defstruct [
    :flight,
    # scheduled day of departure
    :day,
    :registration,
    :station,
    # :departure, :arrival or :delay
    :kind,
    # departure
    :off_block,
    :airborne,
    # arrival
    :touchdown,
    :on_block,
    # delay notice; next_information is for an indefinite delay
    :estimated_departure,
    :next_information,
    :estimated_take_off,
    :return_to_ramp,
    :estimated_arrival,
    :estimated_arrival_airport,
    :estimated_on_block,
    :leg_day,
    :information,
    delays: [],
    passengers: []
  ]

  @type t :: %__MODULE__{}

  @delay_groups [
    {"code_1", "duration_1"},
    {"pair_code_1", "pair_duration_1"},
    {"pair_code_2", "pair_duration_2"}
  ]

  @doc """
  Reads the typed values of a message already read. A failure is on the line that holds the
  value, or on the line of the message type when the message is not an MVT.
  """
  @spec from_message(Message.t()) :: {:ok, t()} | {:error, ParseError.t()}
  def from_message(message) do
    with :ok <- Typed.check_type(message, "MVT"),
         {:ok, day} <- Typed.optional(message, :day_of_month, ["day"]),
         {:ok, leg_day} <- Typed.optional(message, :day_of_month, ["leg_day"]),
         {:ok, take_off} <- moment(message, ["est_takeoff"]),
         {:ok, ramp} <- moment(message, ["return_ramp"]),
         {:ok, arrival} <- moment(message, ["est_arrival"]),
         {:ok, on_block} <- moment(message, ["est_onblock", "est_onblock_line"]),
         {:ok, delays} <- delays(message),
         {:ok, passengers} <- passengers(message) do
      mvt = %__MODULE__{
        flight: Message.value(message, "flight"),
        day: day,
        registration: Message.value(message, "registration"),
        station: Message.value(message, "station"),
        leg_day: leg_day,
        estimated_take_off: take_off,
        return_to_ramp: ramp,
        estimated_arrival: arrival,
        estimated_arrival_airport: Message.value(message, "est_arrival_airport"),
        estimated_on_block: on_block,
        delays: delays,
        passengers: passengers,
        information: Message.value(message, "information")
      }

      add_movement(mvt, message)
    end
  end

  @spec moment(Message.t(), [String.t()]) :: {:ok, Moment.t() | nil} | {:error, ParseError.t()}
  defp moment(message, names), do: Typed.optional(message, :moment, names)

  # Fills the fields that depend on the movement code.
  defp add_movement(mvt, message) do
    case Message.locate(message, ["code", "delay_code"]) do
      {"AD", _} ->
        with {:ok, first, second} <- two_times(message) do
          {:ok, %{mvt | kind: :departure, off_block: first, airborne: second}}
        end

      {"AA", _} ->
        with {:ok, first, second} <- two_times(message) do
          {:ok, %{mvt | kind: :arrival, touchdown: first, on_block: second}}
        end

      {"ED", _} ->
        with {:ok, time} <- moment(message, ["delay_time"]) do
          {:ok, %{mvt | kind: :delay, estimated_departure: time}}
        end

      {"NI", _} ->
        with {:ok, time} <- moment(message, ["delay_time"]) do
          {:ok, %{mvt | kind: :delay, next_information: time}}
        end

      {code, line} ->
        ParseError.error(line, "movement code #{inspect(code)} is not AD, AA, ED or NI")
    end
  end

  # The two times of a departure or an arrival. Either one may be missing.
  defp two_times(message) do
    with {:ok, first} <- moment(message, ["first"]),
         {:ok, second} <- moment(message, ["second", "only_second"]) do
      {:ok, first, second}
    end
  end

  defp delays(message) do
    @delay_groups
    |> Enum.filter(fn {code, _} -> Message.value(message, code) end)
    |> Result.traverse(fn {code, duration} ->
      with {:ok, minutes} <- Typed.required(message, :duration, duration) do
        {:ok, %Delay{code: Message.value(message, code), minutes: minutes}}
      end
    end)
  end

  # Numbers written 12/134/10.
  defp passengers(message) do
    case Message.locate(message, ["passengers"]) do
      {nil, _} ->
        {:ok, []}

      {text, line} ->
        text
        |> String.split("/")
        |> Result.traverse(&passenger_count(&1, line))
    end
  end

  defp passenger_count(text, line) do
    case Integer.parse(text) do
      {count, ""} -> {:ok, count}
      _ -> ParseError.error(line, "#{inspect(text)} is not a number of passengers")
    end
  end
end
