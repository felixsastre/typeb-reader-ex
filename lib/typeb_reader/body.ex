defmodule TypebReader.Body do
  @moduledoc false
  # The engine: reads the lines of a body with the rules of its grammar. It knows no
  # message type.

  alias TypebReader.{Cursor, Kinds, Message, ParseError}

  def read([], cursor, message) do
    case Cursor.peek(cursor) do
      :none -> {:ok, %{message | lines: Enum.reverse(message.lines)}}
      {:ok, line} -> ParseError.error(cursor.number, "unexpected line #{inspect(line)}")
      error -> error
    end
  end

  def read([rule | rules], cursor, message) do
    if expected?(rule, message) do
      with {:ok, cursor, message} <- read_rule(rule, cursor, message, false) do
        read(rules, cursor, message)
      end
    else
      read(rules, cursor, message)
    end
  end

  # Some lines are only expected after certain values, such as legs after NEW.
  defp expected?(%{when: nil}, _message), do: true

  defp expected?(%{when: %{capture: name, in: values}}, message) do
    Message.value(message, name) in values
  end

  # Reads one line with the rule, or several when it repeats. `matched?` says whether the
  # rule has already read a line.
  defp read_rule(rule, cursor, message, matched?) do
    case Cursor.peek(cursor) do
      {:ok, line} ->
        case Regex.named_captures(rule.regex, line) do
          nil ->
            stop_rule(rule, cursor, message, matched?, {:invalid, line})

          captures ->
            read_line(rule, cursor, message, line, captures)
        end

      :none ->
        stop_rule(rule, cursor, message, matched?, :missing)

      error ->
        error
    end
  end

  # The next line is not for this rule. That is fine if the rule is optional or has already
  # read a line, and an error if not.
  defp stop_rule(rule, cursor, message, matched?, problem) do
    if rule.optional or matched? do
      {:ok, cursor, message}
    else
      ParseError.error(cursor.number, describe(problem, rule))
    end
  end

  defp describe(:missing, rule), do: "missing #{rule.name} line"

  defp describe({:invalid, line}, rule),
    do: "#{inspect(line)} is not a valid #{rule.name} line"

  # Checks the values of a line that matched, saves them and moves to the next line.
  defp read_line(rule, cursor, message, line, captures) do
    # a group that did not take part in the match comes as an empty text
    values = Map.reject(captures, fn {_name, value} -> value == "" end)

    with :ok <- check_kinds(rule, values, line),
         :ok <- check_dates(rule, values, line),
         :ok <- check_at_most_one(rule, values, message, line) do
      message = add_line(message, cursor.number, rule.name, values)
      cursor = Cursor.advance(cursor)

      if rule.repeat do
        read_rule(rule, cursor, message, true)
      else
        {:ok, cursor, message}
      end
    else
      {:error, detail} -> ParseError.error(cursor.number, detail)
    end
  end

  # The first value captured under a name is the one that stays.
  defp add_line(message, number, name, values) do
    new_values = Map.new(values, fn {key, value} -> {key, {value, number}} end)

    %{
      message
      | values: Map.merge(new_values, message.values),
        lines: [{number, name, values} | message.lines]
    }
  end

  defp check_kinds(rule, values, line) do
    wrong = Enum.find(rule.kinds, fn {group, kind} -> wrong_kind?(values[group], kind) end)

    case wrong do
      nil -> :ok
      {group, kind} -> {:error, "invalid #{kind} #{inspect(values[group])} in #{inspect(line)}"}
    end
  end

  defp wrong_kind?(nil, _kind), do: false
  defp wrong_kind?(value, kind), do: match?({:error, _}, Kinds.parse(kind, value))

  defp check_dates(rule, values, line) do
    wrong =
      Enum.find(rule.not_before, fn {later, earlier} ->
        before?(values[later], values[earlier])
      end)

    case wrong do
      nil ->
        :ok

      {later, earlier} ->
        {:error,
         "date #{inspect(values[later])} is before #{inspect(values[earlier])} " <>
           "in #{inspect(line)}"}
    end
  end

  # An absent date is not compared. The dates given here were already checked by their kind.
  defp before?(nil, _), do: false
  defp before?(_, nil), do: false

  defp before?(text, other_text) do
    {:ok, date} = Kinds.parse(:date, text)
    {:ok, other_date} = Kinds.parse(:date, other_text)
    Date.before?(date, other_date)
  end

  defp check_at_most_one(rule, values, message, line) do
    given =
      Enum.filter(rule.at_most_one, fn name ->
        values[name] || Message.value(message, name)
      end)

    if length(given) > 1 do
      names = Enum.join(given, " and ")

      {:error, "#{names} are both given, and only one is allowed, in #{inspect(line)}"}
    else
      :ok
    end
  end
end
