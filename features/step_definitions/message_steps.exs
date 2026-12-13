defmodule MessageSteps do
  @moduledoc "Steps that build a message, teach a grammar and read."
  use Cucumber.StepDefinition

  @departure ["QU MADRMXA", ".MADRMXA 050812", "MVT", "XA123/05.ECABC.MAD", "AD0805/0812"]
  @arrival ["QU BCNRMXA", ".BCNRMXA 050931", "MVT", "XA123/05.ECABC.BCN", "AA0925/0931"]
  @ssm_new [
    "QU MADRMXA",
    ".BCNRMXA 051530",
    "SSM",
    "UTC",
    "NEW",
    "XA123",
    "05NOV26 28MAR27 135",
    "J 738 Y180",
    "MAD0810 BCN0925"
  ]
  @ssm_cancel [
    "QU MADRMXA",
    ".BCNRMXA 051530",
    "SSM",
    "UTC",
    "CNL",
    "XA123",
    "05NOV26 28MAR27 135"
  ]

  @flight "(?<flight>[A-Z0-9]{2}[0-9]{1,4})"

  @endings %{
    "a line feed" => "\n",
    "a carriage return and a line feed" => "\r\n",
    "two line feeds" => "\n\n",
    "three line feeds" => "\n\n\n",
    "two carriage returns and line feeds" => "\r\n\r\n",
    "a lone carriage return" => "\r",
    "two carriage returns before the line feed" => "\r\r\n"
  }
  # The destination is MADRMXA.
  @layouts %{
    "a leading space" => " QU MADRMXA",
    "a trailing space" => "QU MADRMXA ",
    "a double space between the fields" => "QU  MADRMXA",
    "a double space between two destinations" => "QU MADRMXA  PMIRMXA",
    "a tab between the fields" => "QU\tMADRMXA"
  }
  @tails %{"a space and a word" => " EXTRA", "a space" => " "}

  step "the message", context do
    text(context, context.docstring)
  end

  step ~r/^a message whose priority line is "([^"]*)"$/, %{args: [line]} = context do
    text(context, replace(@departure, 1, line))
  end

  step ~r/^a message whose priority line has (.+)$/, %{args: [layout]} = context do
    text(context, replace(@departure, 1, Map.fetch!(@layouts, layout)))
  end

  step ~r/^a message whose message type line is MVT followed by (.+)$/,
       %{args: [tail]} = context do
    text(context, replace(@departure, 3, "MVT" <> Map.fetch!(@tails, tail)))
  end

  step ~r/^a message whose origin line is "([^"]*)"$/, %{args: [line]} = context do
    text(context, replace(@departure, 2, line))
  end

  step "a message whose body has a line of 64 characters", context do
    text(context, replace(@departure, 4, String.duplicate("X", 64)))
  end

  step "a message of type XYZ", context do
    text(context, with_body(["XYZ", "XA123"]))
  end

  step "a message that has only the envelope", context do
    text(context, with_body([]))
  end

  step "a grammar that defines the message type TST as one line holding a flight", context do
    teach(context, "TST", %{name: "flight", pattern: "^#{@flight}$"})
  end

  step "a grammar that defines the message type TST as one flight line written without anchors",
       context do
    teach(context, "TST", %{name: "flight", pattern: @flight})
  end

  step "a grammar that defines the message type PER as one period line with an optional start and an optional end",
       context do
    teach(context, "PER", %{
      name: "period",
      pattern: "(?<start>[0-9]{2}[A-Z]{3}[0-9]{2})?(?:/(?<end>[0-9]{2}[A-Z]{3}[0-9]{2}))?",
      kinds: %{"start" => :date, "end" => :date},
      not_before: %{"end" => "start"}
    })
  end

  step ~r/^a message of type (TST|PER) whose (?:flight|period) line is "([^"]*)"$/,
       %{args: [type, line]} = context do
    text(context, with_body([type, line]))
  end

  step ~r/^a valid SSM NEW message whose (period|routing|action|time mode) line is "([^"]*)"$/,
       %{args: [which, line]} = context do
    number = %{"time mode" => 4, "action" => 5, "period" => 7, "routing" => 9}[which]
    text(context, replace(@ssm_new, number, line))
  end

  step "a valid SSM NEW message without its routing line", context do
    text(context, join(List.delete_at(@ssm_new, 8)))
  end

  step ~r/^a valid SSM CNL message followed by the line "([^"]*)"$/, %{args: [line]} = context do
    text(context, join(@ssm_cancel ++ [line]))
  end

  step ~r/^a valid MVT (departure|arrival) whose (flight|movement) line is "([^"]*)"$/,
       %{args: [kind, which, line]} = context do
    number = if which == "flight", do: 4, else: 5
    text(context, replace(base(kind), number, line))
  end

  step ~r/^a valid MVT (departure|arrival) whose movement line is "([^"]*)" and followed by the line "([^"]*)"$/,
       %{args: [kind, movement, line]} = context do
    text(context, replace(base(kind), 5, movement) <> "\n" <> line)
  end

  step "a valid MVT departure whose movement line has a carriage return in the middle", context do
    text(context, replace(@departure, 5, "AD0805/0812\rXYZ"))
  end

  step ~r/^a valid MVT departure ending with (.+)$/, %{args: [ending]} = context do
    text(context, join(@departure) <> Map.fetch!(@endings, ending))
  end

  step ~r/^a valid MVT (departure|arrival) followed by the line "([^"]*)"$/,
       %{args: [kind, line]} = context do
    text(context, join(base(kind) ++ [line]))
  end

  step ~r/^a valid MVT (departure|arrival) followed by the lines$/, %{args: [kind]} = context do
    text(context, join(base(kind) ++ [String.trim_trailing(context.docstring, "\n")]))
  end

  step "a valid MVT departure without its movement line", context do
    text(context, join(List.delete_at(@departure, 4)))
  end

  step "the message is read", context do
    with {:ok, message} <- TypebReader.read(reader(context), context.text),
         {:ok, typed} <- read_typed(message) do
      Map.merge(context, %{message: message, typed: typed, error: nil})
    else
      {:error, error} -> Map.put(context, :error, error)
    end
  end

  defp read_typed(%{type: "SSM"} = message), do: TypebReader.read_ssm(message)
  defp read_typed(%{type: "MVT"} = message), do: TypebReader.read_mvt(message)
  defp read_typed(_message), do: {:ok, nil}

  defp reader(context), do: Map.get_lazy(context, :reader, &TypebReader.new/0)

  defp text(context, text), do: Map.put(context, :text, text)

  defp teach(context, type, line) do
    {:ok, reader} = TypebReader.add_grammar(reader(context), %{type => [line]})
    Map.put(context, :reader, reader)
  end

  defp base("departure"), do: @departure
  defp base("arrival"), do: @arrival

  defp join(lines), do: Enum.join(lines, "\n")
  defp replace(lines, number, line), do: lines |> List.replace_at(number - 1, line) |> join()
  # The envelope of the departure followed by the given lines.
  defp with_body(lines), do: join(Enum.take(@departure, 2) ++ lines)
end
