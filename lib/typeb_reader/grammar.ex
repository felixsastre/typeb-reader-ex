defmodule TypebReader.Grammar do
  @moduledoc false
  # Checks the data of a grammar and compiles its patterns.

  alias TypebReader.{Kinds, Result}

  @attributes [:name, :pattern, :kinds, :not_before, :at_most_one, :repeat, :optional, :when]

  defmodule Rule do
    @moduledoc false
    defstruct [
      :name,
      :regex,
      :when,
      kinds: [],
      not_before: [],
      at_most_one: [],
      repeat: false,
      optional: false
    ]
  end

  @spec compile(map()) :: {:ok, %{String.t() => [%Rule{}]}} | {:error, String.t()}
  def compile(source) when is_map(source) and map_size(source) > 0 do
    with {:ok, pairs} <- Result.traverse(Enum.sort(source), &compile_type/1) do
      {:ok, Map.new(pairs)}
    end
  end

  def compile(_), do: {:error, "grammar defines no message"}

  defp compile_type({type, _lines}) when not is_binary(type) do
    {:error, "message type #{inspect(type)} must be a text"}
  end

  defp compile_type({type, lines}) do
    with {:ok, rules} <- compile_lines(lines),
         :ok <- check_later_captures(rules) do
      {:ok, {type, rules}}
    else
      {:error, reason} -> {:error, "message #{type}: #{reason}"}
    end
  end

  # at_most_one is checked when its own line is read, so no later line may capture one of
  # its names: it would not be checked there.
  defp check_later_captures([]), do: :ok

  defp check_later_captures([rule | later_rules]) do
    later_names = Enum.flat_map(later_rules, &Regex.names(&1.regex))

    case Enum.find(rule.at_most_one, &(&1 in later_names)) do
      nil ->
        check_later_captures(later_rules)

      name ->
        {:error, "line #{rule.name}: at_most_one names #{inspect(name)}, captured again later"}
    end
  end

  defp compile_lines([_ | _] = lines), do: compile_lines(lines, [])
  defp compile_lines(_), do: {:error, "it has no lines"}

  # `earlier` holds the names of the groups of the lines already compiled.
  defp compile_lines([], _earlier), do: {:ok, []}

  defp compile_lines([line | rest], earlier) do
    with {:ok, rule} <- compile_named_line(line, earlier),
         {:ok, rules} <- compile_lines(rest, earlier ++ Regex.names(rule.regex)) do
      {:ok, [rule | rules]}
    end
  end

  # An error says which line it comes from.
  defp compile_named_line(line, earlier) do
    with {:error, reason} <- compile_line(line, earlier) do
      {:error, "line #{line_name(line)}: #{reason}"}
    end
  end

  defp line_name(%{name: name}), do: name
  defp line_name(_), do: "?"

  defp compile_line(%{name: name, pattern: pattern} = line, earlier)
       when is_binary(name) and is_binary(pattern) do
    with :ok <- known_attributes(line),
         :ok <- check_flags(line),
         # compiled as written first, so an error quotes what the author wrote
         {:ok, _} <- compile_pattern(pattern),
         {:ok, regex} <- compile_pattern("\\A(?:" <> pattern <> ")\\z"),
         groups = Regex.names(regex),
         {:ok, kinds} <- compile_kinds(Map.get(line, :kinds, %{}), groups),
         {:ok, not_before} <- compile_not_before(Map.get(line, :not_before, %{}), kinds),
         {:ok, at_most_one} <- compile_at_most_one(line[:at_most_one], groups, earlier),
         :ok <- check_when(line[:when], earlier) do
      {:ok,
       %Rule{
         name: name,
         regex: regex,
         kinds: kinds,
         not_before: not_before,
         at_most_one: at_most_one,
         repeat: Map.get(line, :repeat, false),
         optional: Map.get(line, :optional, false),
         when: line[:when]
       }}
    end
  end

  defp compile_line(_, _), do: {:error, "a line needs a name and a pattern"}

  defp known_attributes(line) do
    case Map.keys(line) -- @attributes do
      [] -> :ok
      unknown -> {:error, "unknown attributes #{inspect(unknown)}"}
    end
  end

  defp check_flags(line) do
    if Enum.all?([:repeat, :optional], &is_boolean(Map.get(line, &1, false))),
      do: :ok,
      else: {:error, "repeat and optional are true or false"}
  end

  defp compile_pattern(pattern) do
    case Regex.compile(pattern) do
      {:ok, regex} -> {:ok, regex}
      {:error, reason} -> {:error, "pattern: #{inspect(reason)}"}
    end
  end

  # Sorted by group, so the first error reported is always the same.
  defp compile_kinds(kinds, groups) when is_map(kinds) do
    Result.traverse(Enum.sort(kinds), fn {group, kind} ->
      cond do
        not Kinds.known?(kind) -> {:error, "unknown kind #{inspect(kind)}"}
        group not in groups -> {:error, "kind for #{inspect(group)}, which is not a group"}
        true -> {:ok, {group, kind}}
      end
    end)
  end

  defp compile_kinds(_, _), do: {:error, "kinds must be a map"}

  defp compile_not_before(not_before, kinds) when is_map(not_before) do
    dates = for {group, :date} <- kinds, do: group

    Result.traverse(Enum.sort(not_before), fn {later, earlier} ->
      case Enum.find([later, earlier], &(&1 not in dates)) do
        nil -> {:ok, {later, earlier}}
        group -> {:error, "not_before uses #{inspect(group)}, which is not a date group"}
      end
    end)
  end

  defp compile_not_before(_, _), do: {:error, "not_before must be a map"}

  # At least two captures of the message so far, one of them on this line: the error is
  # reported on the line that completes the clash.
  defp compile_at_most_one(nil, _, _), do: {:ok, []}

  defp compile_at_most_one(names, groups, earlier) when is_list(names) do
    unknown = Enum.find(names, &(&1 not in groups and &1 not in earlier))

    cond do
      length(names) < 2 -> {:error, "at_most_one needs at least two names"}
      Enum.uniq(names) != names -> {:error, "at_most_one names a capture more than once"}
      unknown -> {:error, "at_most_one refers to #{inspect(unknown)}, which is not captured"}
      not Enum.any?(names, &(&1 in groups)) -> {:error, "at_most_one names no capture of this line"}
      true -> {:ok, names}
    end
  end

  defp compile_at_most_one(_, _, _), do: {:error, "at_most_one must be a list"}

  defp check_when(nil, _), do: :ok

  defp check_when(%{capture: capture, in: values}, earlier) when is_list(values) do
    if capture in earlier,
      do: :ok,
      else: {:error, "when refers to #{inspect(capture)}, which no earlier line captures"}
  end

  defp check_when(_, _), do: {:error, "when needs a capture and an in list"}
end
