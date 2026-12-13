defmodule ResultSteps do
  @moduledoc "Steps that check what was read."
  use Cucumber.StepDefinition
  import ExUnit.Assertions

  alias TypebReader.{Message, Moment}

  step "reading succeeds", context do
    assert context.error == nil
    context
  end

  step ~r/^reading fails on line (\d+)$/, %{args: [line]} = context do
    assert %TypebReader.ParseError{} = context.error
    assert context.error.line == String.to_integer(line), Exception.message(context.error)
    context
  end

  step ~r/^the error names "([^"]*)"$/, %{args: [name]} = context do
    assert Exception.message(context.error) =~ name
    context
  end

  step ~r/^the error says a (leg|movement)(?: line)? is missing$/, %{args: [what]} = context do
    assert Exception.message(context.error) =~ "missing #{what} line"
    context
  end

  step ~r/^the priority is (\w+) and the destination is (\w+)$/,
       %{args: [priority, destination]} = context do
    assert context.message.priority == priority
    assert context.message.destinations == [destination]
    context
  end

  step ~r/^the destinations are (\w+) and (\w+)$/, %{args: destinations} = context do
    assert context.message.destinations == destinations
    context
  end

  step ~r/^the origin is (\w+), sent on day (\d+) at (\d+:\d+)$/,
       %{args: [origin, day, time]} = context do
    assert context.message.origin == origin
    assert context.message.sent_day == String.to_integer(day)
    assert clock(context.message.sent_time) == time
    context
  end

  step ~r/^the message type is (\w+)$/, %{args: [type]} = context do
    assert context.message.type == type
    context
  end

  step ~r/^the flight is (\w+)$/, %{args: [flight]} = context do
    assert Message.value(context.message, "flight") == flight
    context
  end

  step ~r/^it is an SSM (\w+) for flight (\w+)$/, %{args: [action, flight]} = context do
    assert %{action: ^action, flight: ^flight} = context.typed
    context
  end

  step ~r/^it is an SSM (\w+) for flight (\w+) in (\w+)$/,
       %{args: [action, flight, mode]} = context do
    assert %{action: ^action, flight: ^flight, time_mode: ^mode} = context.typed
    context
  end

  step ~r/^it is an SSM (\w+) for flight (\w+) in (\w+), operating every day$/,
       %{args: [action, flight, mode]} = context do
    assert %{action: ^action, flight: ^flight, time_mode: ^mode} = context.typed
    assert context.typed.days == days("every day")
    context
  end

  step ~r/^the period runs from (\d+ \w+ \d+) to (\d+ \w+ \d+) on (.+)$/,
       %{args: [first, last, weekdays]} = context do
    assert date(context.typed.first_day) == first
    assert date(context.typed.last_day) == last
    assert context.typed.days == days(weekdays)
    context
  end

  step ~r/^the days of operation are (.+)$/, %{args: [weekdays]} = context do
    assert context.typed.days == days(weekdays)
    context
  end

  step ~r/^the aircraft is a (\w+) on a service of type (\w) with configuration "([^"]*)"$/,
       %{args: [aircraft, service, configuration]} = context do
    assert %{
             aircraft_type: ^aircraft,
             service_type: ^service,
             configuration: ^configuration
           } = context.typed

    context
  end

  step ~r/^the aircraft is a (\w+) and the leg goes from (\w+ at \d\d:\d\d to \w+ at \d\d:\d\d)$/,
       %{args: [aircraft, leg]} = context do
    assert context.typed.aircraft_type == aircraft
    assert_only_leg(context, leg)
  end

  step ~r/^the leg goes from (\w+ at \d\d:\d\d to \w+ at \d\d:\d\d)$/, %{args: [leg]} = context do
    assert_only_leg(context, leg)
  end

  step ~r/^the legs are (.+)$/, %{args: [legs]} = context do
    assert legs(context.typed) == String.split(legs, ", then ")
    context
  end

  step "there is no configuration", context do
    assert context.typed.configuration == nil
    context
  end

  step "there is no aircraft", context do
    assert context.typed.aircraft_type == nil
    context
  end

  step "there are no legs and no aircraft", context do
    assert %{legs: [], aircraft_type: nil} = context.typed
    context
  end

  step ~r/^it is a movement of flight (\w+) on day (\d+) by aircraft (\w+) at (\w+)$/,
       %{args: [flight, day, registration, station]} = context do
    day = String.to_integer(day)

    assert %{flight: ^flight, day: ^day, registration: ^registration, station: ^station} =
             context.typed

    context
  end

  step ~r/^the movement is on day (\d+)$/, %{args: [day]} = context do
    assert context.typed.day == String.to_integer(day)
    context
  end

  step ~r/^it is a departure, off the gate at (\d\d:\d\d) and airborne at (\d\d:\d\d)$/,
       %{args: [off, airborne]} = context do
    departure(context, off, airborne)
  end

  step ~r/^the departure shows off the gate at (.+) and airborne at (.+)$/,
       %{args: [off, airborne]} = context do
    departure(context, off, airborne)
  end

  step ~r/^it is an arrival, touched down at (\d\d:\d\d) and at the gate at (\d\d:\d\d)$/,
       %{args: [touchdown, gate]} = context do
    arrival(context, touchdown, gate)
  end

  step ~r/^the arrival shows touchdown at (.+) and at the gate at (.+)$/,
       %{args: [touchdown, gate]} = context do
    arrival(context, touchdown, gate)
  end

  step ~r/^the estimated take-off is (.+)$/, %{args: [at]} = context do
    assert moment(context.typed.estimated_take_off) == at
    context
  end

  step ~r/^the estimated arrival is (\d\d:\d\d) at (\w+)$/, %{args: [at, airport]} = context do
    assert moment(context.typed.estimated_arrival) == at
    assert context.typed.estimated_arrival_airport == airport
    context
  end

  step ~r/^the return to ramp is at (.+)$/, %{args: [at]} = context do
    assert moment(context.typed.return_to_ramp) == at
    context
  end

  step ~r/^the estimated on-block time is (.+)$/, %{args: [at]} = context do
    assert moment(context.typed.estimated_on_block) == at
    context
  end

  step ~r/^the delay is code (\w+) for (\d+) minutes$/, %{args: [code, minutes]} = context do
    assert delays(context.typed) == [{code, String.to_integer(minutes)}]
    context
  end

  step ~r/^the delays are code (\d+) for (\d+) minutes and code (\d+) for (\d+) minutes$/,
       %{args: [code_1, minutes_1, code_2, minutes_2]} = context do
    assert delays(context.typed) == [
             {code_1, String.to_integer(minutes_1)},
             {code_2, String.to_integer(minutes_2)}
           ]

    context
  end

  step ~r/^there are (\d+) passengers$/, %{args: [count]} = context do
    assert context.typed.passengers == [String.to_integer(count)]
    context
  end

  step ~r/^the passengers per destination are (\d+), (\d+) and (\d+)$/,
       %{args: counts} = context do
    assert context.typed.passengers == Enum.map(counts, &String.to_integer/1)
    context
  end

  step ~r/^the information is "([^"]*)"$/, %{args: [information]} = context do
    assert context.typed.information == information
    context
  end

  step ~r/^the leg day is (\d+)$/, %{args: [day]} = context do
    assert context.typed.leg_day == String.to_integer(day)
    context
  end

  step ~r/^it is a delay notice with the estimated departure at (.+)$/, %{args: [at]} = context do
    assert context.typed.kind == :delay
    assert moment(context.typed.estimated_departure) == at
    context
  end

  step ~r/^it is a delay notice with the next information at (.+)$/, %{args: [at]} = context do
    assert context.typed.kind == :delay
    assert moment(context.typed.next_information) == at
    context
  end

  # The step writes "MAD at 08:10", and legs/1 writes "MAD 08:10".
  defp assert_only_leg(context, leg) do
    assert legs(context.typed) == [String.replace(leg, " at ", " ")]
    context
  end

  defp departure(context, off, airborne) do
    assert context.typed.kind == :departure
    assert moment(context.typed.off_block) == off
    assert moment(context.typed.airborne) == airborne
    context
  end

  defp arrival(context, touchdown, gate) do
    assert context.typed.kind == :arrival
    assert moment(context.typed.touchdown) == touchdown
    assert moment(context.typed.on_block) == gate
    context
  end

  defp clock(time), do: Calendar.strftime(time, "%H:%M")
  defp date(date), do: Calendar.strftime(date, "%-d %b %Y")

  # "08:05", "08:05 on day 21", or "none" for a time the message did not give.
  defp moment(nil), do: "none"
  defp moment(%Moment{day: nil, time: time}), do: clock(time)
  defp moment(%Moment{day: day, time: time}), do: "#{clock(time)} on day #{day}"

  defp days("every day"), do: ~w(monday tuesday wednesday thursday friday saturday sunday)a

  defp days(text) do
    text
    |> String.split(~r/, | and /)
    |> Enum.map(&(&1 |> String.downcase() |> String.to_existing_atom()))
  end

  defp legs(ssm) do
    Enum.map(ssm.legs, &"#{&1.from} #{clock(&1.departure)} to #{&1.to} #{clock(&1.arrival)}")
  end

  defp delays(mvt), do: Enum.map(mvt.delays, &{&1.code, &1.minutes})
end
