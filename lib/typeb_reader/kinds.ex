defmodule TypebReader.Moment do
  @moduledoc "A time of day, with the day of the month when the message wrote it (ddhhmm)."

  @enforce_keys [:time]
  defstruct [:day, :time]

  @type t :: %__MODULE__{day: 1..31 | nil, time: Time.t()}
end

defmodule TypebReader.Kinds do
  @moduledoc false
  # The kinds a grammar can name. Each one reads a text or says why it cannot.

  alias TypebReader.Moment

  @kinds [:date, :time, :weekdays, :day_of_month, :moment, :duration]
  @months ~w(JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC)
  @weekdays %{
    "1" => :monday,
    "2" => :tuesday,
    "3" => :wednesday,
    "4" => :thursday,
    "5" => :friday,
    "6" => :saturday,
    "7" => :sunday
  }

  def known?(kind), do: kind in @kinds

  @spec parse(atom(), String.t()) :: {:ok, term()} | {:error, String.t()}
  def parse(:date, text) do
    with [_, day, month, year] <- Regex.run(~r/\A([0-9]{2})([A-Za-z]{3})([0-9]{2})\z/, text),
         month = String.upcase(month),
         index when index != nil <- Enum.find_index(@months, &(&1 == month)),
         # two digits of year: 00 to 68 are 20xx
         year = String.to_integer(year),
         century = if(year < 69, do: 2000, else: 1900),
         {:ok, date} <- Date.new(century + year, index + 1, String.to_integer(day)) do
      {:ok, date}
    else
      _ -> {:error, "#{inspect(text)} is not a date written ddMMMyy"}
    end
  end

  def parse(:time, text) do
    with [_, hour, minute] <- Regex.run(~r/\A([0-9]{2})([0-9]{2})\z/, text),
         {:ok, time} <- Time.new(String.to_integer(hour), String.to_integer(minute), 0) do
      {:ok, time}
    else
      _ -> {:error, "#{inspect(text)} is not a time written hhmm"}
    end
  end

  # Digits 1 (Monday) to 7 (Sunday), ascending, each once.
  def parse(:weekdays, text) do
    digits = String.graphemes(text)
    known? = Enum.all?(digits, &Map.has_key?(@weekdays, &1))
    ascending? = digits == digits |> Enum.uniq() |> Enum.sort()

    if digits != [] and known? and ascending? do
      {:ok, Enum.map(digits, &@weekdays[&1])}
    else
      {:error, "#{inspect(text)} is not a list of days 1 to 7 in ascending order"}
    end
  end

  def parse(:day_of_month, text) do
    if Regex.match?(~r/\A(0[1-9]|[12][0-9]|3[01])\z/, text) do
      {:ok, String.to_integer(text)}
    else
      {:error, "#{inspect(text)} is not a day of the month written dd"}
    end
  end

  def parse(:moment, <<day::binary-size(2), clock::binary-size(4)>>) do
    with {:ok, day} <- parse(:day_of_month, day),
         {:ok, time} <- parse(:time, clock) do
      {:ok, %Moment{day: day, time: time}}
    end
  end

  def parse(:moment, text) do
    with {:ok, time} <- parse(:time, text), do: {:ok, %Moment{time: time}}
  end

  # A length of time written hhmm, returned in minutes.
  def parse(:duration, text) do
    case Regex.run(~r/\A([0-9]{2})([0-5][0-9])\z/, text) do
      [_, hours, minutes] -> {:ok, String.to_integer(hours) * 60 + String.to_integer(minutes)}
      nil -> {:error, "#{inspect(text)} is not a duration written hhmm"}
    end
  end
end
