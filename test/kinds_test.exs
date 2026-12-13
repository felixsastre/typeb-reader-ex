defmodule TypebReader.KindsTest do
  use ExUnit.Case, async: true

  alias TypebReader.{Kinds, Moment}

  test "each kind reads what is right" do
    assert Kinds.parse(:date, "05NOV26") == {:ok, ~D[2026-11-05]}
    assert Kinds.parse(:time, "0810") == {:ok, ~T[08:10:00]}
    assert Kinds.parse(:weekdays, "1357") == {:ok, [:monday, :wednesday, :friday, :sunday]}
    assert Kinds.parse(:day_of_month, "31") == {:ok, 31}
    assert Kinds.parse(:moment, "0805") == {:ok, %Moment{time: ~T[08:05:00]}}
    assert Kinds.parse(:moment, "210805") == {:ok, %Moment{day: 21, time: ~T[08:05:00]}}
    assert Kinds.parse(:duration, "0230") == {:ok, 150}
  end

  test "each kind refuses what is wrong" do
    wrong = %{
      date: ["31NOV26", "05XXX26", "5NOV26", ""],
      time: ["2575", "0875", "081", "08100", "ab12", "", "0810\n"],
      weekdays: ["", "0", "8", "531", "1135", "1a"],
      day_of_month: ["00", "32", "1", "ab"],
      moment: ["", "805", "08055", "320805", "000805", "212505", "210875", "ab0805"],
      duration: ["", "15", "0075", "00155", "ab15"]
    }

    for {kind, texts} <- wrong, text <- texts do
      assert {:error, _} = Kinds.parse(kind, text), "#{kind} accepted #{inspect(text)}"
    end
  end
end
