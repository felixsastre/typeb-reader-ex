defmodule TypebReader.PropertiesTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias TypebReader.{Kinds, Moment, ParseError}

  @samples [
    "QU MADRMXA\n.BCNRMXA 051530\nSSM\nUTC\nNEW\nXA123\n05NOV26 28MAR27 135\nJ 738 Y180\nMAD0810 BCN0925",
    "QU MADRMXA\n.MADRMXA 050812\nMVT\nXA123/05.ECABC.MAD\nAD0805 EO0820 EA0925 BCN\nDL64/72/0015/0020\nPX12/134/10\nSI DEICING",
    "QU MADRMXA\r\n.MADRMXA 050700\r\nMVT\r\nXA123/05.ECABC.MAD\r\nED051130\r\nDL72/0025\r\n"
  ]

  defp read(text), do: TypebReader.read(TypebReader.new(), text)

  property "a new flight keeps every leg in order" do
    check all(legs <- integer(1..30)) do
      lines =
        ~w(SSM UTC NEW XA123) ++
          ["05NOV26 28MAR27 135", "J 738"] ++
          for(i <- 0..(legs - 1), do: "MAD#{pad(rem(i, 24))}00 BCN#{pad(rem(i, 24))}30")

      {:ok, message} = read("QU MADRMXA\n.BCNRMXA 051530\n" <> Enum.join(lines, "\n"))
      {:ok, ssm} = TypebReader.read_ssm(message)

      assert Enum.map(ssm.legs, & &1.departure.hour) == Enum.map(0..(legs - 1), &rem(&1, 24))
    end
  end

  property "a time written with its day reads back the same" do
    check all(day <- integer(1..31), hour <- integer(0..23), minute <- integer(0..59)) do
      text = pad(day) <> pad(hour) <> pad(minute)

      assert Kinds.parse(:moment, text) ==
               {:ok, %Moment{day: day, time: Time.new!(hour, minute, 0)}}
    end
  end

  property "reading never raises, and a failure is a ParseError on a line from 1" do
    damaged =
      gen all(
            sample <- member_of(@samples),
            at <- integer(0..byte_size(sample)),
            junk <- binary(max_length: 8)
          ) do
        <<head::binary-size(^at), tail::binary>> = sample
        head <> junk <> tail
      end

    check all(text <- one_of([binary(), damaged]), max_runs: 1_000) do
      case read(text) do
        {:ok, message} ->
          typed = [TypebReader.read_ssm(message), TypebReader.read_mvt(message)]
          assert [{:error, %ParseError{}}, {:ok, _}] = Enum.sort(typed)

        {:error, %ParseError{line: line}} ->
          assert line >= 1
      end
    end
  end

  defp pad(number), do: number |> Integer.to_string() |> String.pad_leading(2, "0")
end
