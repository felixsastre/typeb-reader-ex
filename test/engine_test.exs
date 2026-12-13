defmodule TypebReader.EngineTest do
  use ExUnit.Case, async: true

  alias TypebReader.{Message, ParseError}

  @envelope "QU MADRMXA\n.BCNRMXA 051530\n"

  defp teach!(reader \\ TypebReader.new(), grammar) do
    {:ok, reader} = TypebReader.add_grammar(reader, grammar)
    reader
  end

  defp read(reader, body), do: TypebReader.read(reader, @envelope <> body)

  defp line(name, pattern, attributes \\ %{}),
    do: Map.merge(%{name: name, pattern: pattern}, attributes)

  test "the built-in grammars load" do
    assert Map.keys(TypebReader.new().grammars) |> Enum.sort() == ["MVT", "SSM"]
  end

  test "an optional line may be absent" do
    reader =
      teach!(%{
        "OPT" => [
          line("first", "A"),
          line("extra", "B", %{optional: true}),
          line("last", "C")
        ]
      })

    assert {:ok, _} = read(reader, "OPT\nA\nC")
    assert {:ok, _} = read(reader, "OPT\nA\nB\nC")
    assert {:error, %ParseError{}} = read(reader, "OPT\nA\nB")
  end

  test "the first date error is the first in name order" do
    dates = "(?<a>\\w{7}) (?<b>\\w{7}) (?<c>\\w{7}) (?<d>\\w{7})"

    reader =
      teach!(%{
        "TST" => [
          line("dates", dates, %{
            kinds: Map.from_keys(~w(a b c d), :date),
            not_before: %{"d" => "c", "b" => "a"}
          })
        ]
      })

    assert {:error, error} = read(reader, "TST\n05NOV26 04NOV26 10NOV26 09NOV26")
    assert error.detail =~ ~s(date "04NOV26" is before "05NOV26")
  end

  test "a group that did not match does not hide a later value of the same name" do
    reader =
      teach!(%{"TST" => [line("first", "A(?<x>[0-9]+)|B"), line("second", "C(?<x>[0-9]+)")]})

    assert {:ok, message} = read(reader, "TST\nB\nC42")
    assert Message.value(message, "x") == "42"
  end

  test "at_most_one rejects a second capture" do
    reader =
      teach!(%{
        "TST" => [
          line("a", "A(?<x>[0-9])?", %{optional: true}),
          line("b", "B(?<y>[0-9])?", %{at_most_one: ["x", "y"]})
        ]
      })

    assert {:error, %{line: 5}} = read(reader, "TST\nA1\nB2")
    for body <- ["A1\nB", "A\nB2", "B2"], do: assert({:ok, _} = read(reader, "TST\n" <> body))
  end

  test "a grammar that cannot be right is refused" do
    x = line("a", "(?<x>.)")

    cases = [
      {[line("a", "(")], "pattern"},
      {[line("a", "a)(b")], "pattern"},
      {[line("a", "(?<x>.)", %{kinds: %{"x" => :colour}})], "unknown kind"},
      {[line("a", ".", %{kinds: %{"x" => :date}})], "not a group"},
      {[line("a", "(?<x>.)", %{not_before: %{"x" => "y"}})], "not a date group"},
      {[], "no lines"},
      {[x, line("b", ".", %{when: %{capture: "y", in: ["1"]}})], "no earlier line captures"},
      {[line("a", "(?<x>.)", %{at_most_one: ["x", "y"]})], "not captured"},
      {[line("a", "(?<x>.)", %{at_most_one: ["x"]})], "at least two"},
      {[line("a", "(?<x>.)", %{at_most_one: ["x", "x"]})], "more than once"},
      {[x, line("b", "(?<y>.)"), line("c", "(?<z>.)", %{at_most_one: ["x", "y"]})],
       "no capture of this line"},
      {[line("a", ".", %{optinal: true})], "unknown attributes"},
      {[line("a", ".", %{optional: nil})], "true or false"},
      {[line("a", ".", %{kinds: nil})], "must be a map"},
      {[line("a", ".", %{kinds: ["x"]})], "must be a map"},
      {[line("a", ".", %{not_before: nil})], "must be a map"},
      {[line("a", ".", %{at_most_one: "x"})], "must be a list"},
      {[x, line("b", "(?<y>.)", %{at_most_one: ["x", "y"]}), line("c", "(?<x>.)")],
       "captured again"}
    ]

    for {lines, reason} <- cases do
      assert {:error, error} = TypebReader.add_grammar(%TypebReader{}, %{"T" => lines})
      assert error =~ reason
    end
  end

  test "a message type that is not a text is refused" do
    grammar = %{TST: [line("a", ".")]}

    assert {:error, error} = TypebReader.add_grammar(%TypebReader{}, grammar)
    assert error =~ "must be a text"
  end

  test "a source with no message is refused" do
    assert {:error, error} = TypebReader.add_grammar(TypebReader.new(), %{})
    assert error =~ "no message"
  end

  test "a reader with no grammar can be given one, once" do
    grammar = %{"TST" => [line("flight", "(?<flight>[A-Z0-9]{2}[0-9]{1,4})")]}

    assert {:error, %{detail: "no grammar for message type" <> _}} =
             read(%TypebReader{}, "TST\nXA123")

    reader = teach!(%TypebReader{}, grammar)
    assert {:ok, message} = read(reader, "TST\nXA123")
    assert Message.value(message, "flight") == "XA123"
    assert {:error, "message TST is already known"} = TypebReader.add_grammar(reader, grammar)
  end

  test "a carriage return outside a line break is refused on its line" do
    cases = [
      {"QU MADRMXA\r\r\n.BCNRMXA 051530\r\nMVT", 1},
      {"QU MADR\rMXA\n.BCNRMXA 051530\nMVT", 1},
      {"QU MADRMXA\n.BCNRMXA\r 051530\nMVT", 2},
      {@envelope <> "MVT\r\r\nXA123/05.ECABC.MAD", 3},
      {@envelope <> "MVT\nXA123/05.ECABC.MAD\nAD0805/0812\n\r", 6}
    ]

    for {text, line} <- cases do
      assert {:error, %{line: ^line, detail: detail}} = TypebReader.read(TypebReader.new(), text)
      assert detail =~ "carriage return"
    end
  end

  describe "typed readers" do
    # Grammars that check nothing, so the typed readers meet text the engine would refuse.
    setup do
      loose = %{
        "SSM" => [
          line("flight", "(?<flight>.+)"),
          line("period", "(?<start>.+) (?<end>.+) (?<days>.+)")
        ],
        "MVT" => [
          line("flight", "(?<flight>.+)"),
          line("movement", "(?<code>.+)"),
          line("day", "(?<day>.+)")
        ]
      }

      %{reader: teach!(%TypebReader{}, loose)}
    end

    test "carry the line of the value that failed", %{reader: reader} do
      cases = [
        {"SSM\nXA123\nnot a date 28MAR27 135", &TypebReader.read_ssm/1, 5},
        {"MVT\nXA123\nZZ\n05", &TypebReader.read_mvt/1, 5},
        {"MVT\nXA123\nAD\n99", &TypebReader.read_mvt/1, 6},
        {"MVT\nXA123\nAD\n05", &TypebReader.read_ssm/1, 3},
        {"SSM\nXA123\n05NOV26 28MAR27 135", &TypebReader.read_mvt/1, 3}
      ]

      for {body, typed, line} <- cases do
        assert {:ok, message} = read(reader, body)
        assert {:error, %ParseError{line: ^line}} = typed.(message)
      end
    end

    test "refuse a message that was never read" do
      for typed <- [&TypebReader.read_ssm/1, &TypebReader.read_mvt/1],
          message <- [nil, %Message{}] do
        assert {:error, %ParseError{line: 1}} = typed.(message)
      end
    end
  end
end
