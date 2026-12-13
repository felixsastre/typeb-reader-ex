# typeb-reader-ex: reference

Technical detail for developers.

## Commands

```
mix deps.get
mix test
mix format --check-formatted
mix compile --warnings-as-errors
```

It is developed and tested with Elixir 1.20 on Erlang/OTP 29. Older versions have not been tried.

## Layout

| File in `lib/` | What it holds |
| --- | --- |
| `typeb_reader.ex` | the public API |
| `typeb_reader/cursor.ex` | lines, line breaks and line numbers |
| `typeb_reader/envelope.ex` | the priority and origin lines |
| `typeb_reader/body.ex` | the engine that reads a body with a grammar |
| `typeb_reader/grammar.ex`, `grammars.ex` | the checking of grammars, and the built-in ones |
| `typeb_reader/kinds.ex` | the kinds a grammar can name |
| `typeb_reader/ssm.ex`, `mvt.ex` | typed values taken from a message already read |

## The envelope

A message is an envelope and a body. The envelope has two lines.

1. The priority line: a code (`QD`, `QK` or `QU`) and one or more destination addresses, separated by exactly one space.
2. The origin line: a period, the origin address and six digits, `ddhhmm`.

An address has 7 characters: 3 letters of location, 2 letters of function and 2 characters of airline. The timestamp carries no month or year, so none is invented. Lines have at most 63 characters and are counted from 1 at the first line of the message.

Only LF, or CR followed by LF, ends a line. A message may end with one line break, which is not a line. A CR anywhere else is rejected on its line. The first body line is the message type, matched exactly.

## The grammar format

```elixir
grammar = %{
  "TST" => [
    %{name: "flight", pattern: "(?<flight>[A-Z0-9]{2}[0-9]{1,4})"},
    %{
      name: "period",
      pattern: "(?<start>[0-9]{2}[A-Z]{3}[0-9]{2}) (?<end>[0-9]{2}[A-Z]{3}[0-9]{2})",
      kinds: %{"start" => :date, "end" => :date},
      not_before: %{"end" => "start"}
    }
  ]
}

{:ok, reader} = TypebReader.add_grammar(TypebReader.new(), grammar)
```

A message type is a list of lines read in order. A line has:

| Key | Meaning |
| --- | --- |
| `name` | the name used in errors |
| `pattern` | a regular expression with named groups, matched against the whole line; each group becomes a value |
| `kinds` | checks a group: `:date` (05NOV26), `:time` (0810), `:weekdays` (1 to 7, ascending), `:day_of_month`, `:moment` (hhmm or ddhhmm), `:duration` (hhmm) |
| `not_before` | `%{"end" => "start"}`: the date in `end` is not before the one in `start`; skipped when either is absent |
| `repeat` | the line may appear several times, at least once |
| `optional` | the line may be absent |
| `when` | `%{capture: name, in: values}`: the line is only expected if an earlier group has one of the values |
| `at_most_one` | group names of which at most one may be given in the whole message; no later line may capture one of them |

A grammar is checked when it is added, and a mistake in it is an `{:error, reason}`. A message type the reader already knows cannot be redefined. `%TypebReader{}` has no grammars.

Patterns use Elixir's `Regex` (PCRE).

## Public API

| Name | What it does |
| --- | --- |
| `TypebReader.new/0` | a reader that knows `SSM` and `MVT` |
| `TypebReader.add_grammar/2` | `{:ok, reader}` with the message types of a grammar |
| `TypebReader.read/2` | `{:ok, %TypebReader.Message{}}` or `{:error, %TypebReader.ParseError{}}` |
| `TypebReader.Message.value/2` | the first value captured under a name, or `nil` |
| `TypebReader.read_ssm/1`, `read_mvt/1` | `{:ok, struct}` or `{:error, %TypebReader.ParseError{}}` |

`read_ssm/1` and `read_mvt/1` expect a message read with the built-in grammar. With your own `SSM` or `MVT` grammar, a value it does not capture may come back as `nil`.

A `ParseError` has the `line` and a `detail` that quotes what failed. It is an exception, so `Exception.message/1` works on it.

## Tests

- `features/`: the scenarios, run by `cucumber`.
- `test/`: the engine and grammar checks, the kinds, and property tests with `stream_data`, one of which feeds the reader random and damaged messages.

## Limits

- One flight and one period per message. A real SSM can carry several.
- MVT reads AD, AA, ED and NI, with EO, RR, EA and EB on the movement line, then DL, PX, EB on its own line, FLD and SI, in that order. Every other element is rejected.
- The envelope and the message elements were written from public descriptions, not from the IATA manuals.
- The cabin configuration in an SSM is kept as written, extra spaces included.
- A two-digit year from 00 to 68 is read as 20yy, and from 69 to 99 as 19yy.
- A schedule action other than NEW, CNL, RPL and TIM is rejected as not being a valid action line.
- A delay code is 2 letters or digits. Every time, a delay notice's included, is `hhmm` or `ddhhmm`.
- The reader does not check that one leg of a flight ends where the next begins.
- Times are kept in the time mode of the message and never converted.
- Only ASCII is expected.
