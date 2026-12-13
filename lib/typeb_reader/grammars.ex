defmodule TypebReader.Grammars do
  @moduledoc """
  The built-in grammars, as data. The format is described in REFERENCE.md.
  """

  # hhmm, or ddhhmm with the day of the month. Always UTC in an MVT.
  @moment "[0-9]{4}(?:[0-9]{2})?"
  @flight "(?<flight>[A-Z0-9]{2}[0-9]{1,4})"
  # ddMMMyy
  @date "[0-9]{2}[A-Z]{3}[0-9]{2}"

  @doc """
  Movement message about one flight: a departure (AD), an arrival (AA) or a delay notice
  (ED, NI), followed by optional lines in a fixed order.
  """
  def mvt do
    %{
      "MVT" => [
        %{
          name: "flight",
          pattern:
            "#{@flight}/(?<day>[0-9]{2})[.](?<registration>[A-Z0-9]+)[.](?<station>[A-Z]{3})",
          kinds: %{"day" => :day_of_month}
        },
        # AD: off the gate, then airborne. AA: touched down, then at the gate. Either time may
        # be missing (AD0805, AD/0812). Then, in this order: EO estimated take-off, RR return
        # to ramp, EA estimated arrival and airport, EB estimated on-block. ED and NI start a
        # delay notice.
        %{
          name: "movement",
          pattern:
            "(?:(?<code>AD|AA)" <>
              "(?:(?<first>#{@moment})(?:/(?<second>#{@moment}))?|/(?<only_second>#{@moment}))" <>
              "(?: EO(?<est_takeoff>#{@moment}))?" <>
              "(?: RR(?<return_ramp>#{@moment}))?" <>
              "(?: EA(?<est_arrival>#{@moment}) (?<est_arrival_airport>[A-Z]{3}))?" <>
              "(?: EB(?<est_onblock>#{@moment}))?" <>
              "|(?<delay_code>ED|NI)(?<delay_time>#{@moment}))",
          kinds:
            Map.from_keys(
              ~w(first second only_second est_takeoff return_ramp est_arrival est_onblock delay_time),
              :moment
            )
        },
        # DL72/0015: a delay code and how long it lasted. Two delays: DL64/72/0015/0020.
        %{
          name: "delay",
          pattern:
            "DL(?:(?<code_1>[A-Z0-9]{2})/(?<duration_1>[0-9]{4})" <>
              "|(?<pair_code_1>[A-Z0-9]{2})/(?<pair_code_2>[A-Z0-9]{2})" <>
              "/(?<pair_duration_1>[0-9]{4})/(?<pair_duration_2>[0-9]{4}))",
          kinds: Map.from_keys(~w(duration_1 pair_duration_1 pair_duration_2), :duration),
          optional: true
        },
        # PX183: seats taken by passengers. PX12/134/10: one number per destination.
        %{
          name: "passengers",
          pattern: ~S"PX(?<passengers>[0-9]{1,3}(?:/[0-9]{1,3})*)",
          optional: true
        },
        # EB may also be on the movement line, but not on both.
        %{
          name: "estimated_on_block",
          pattern: "EB(?<est_onblock_line>#{@moment})",
          kinds: %{"est_onblock_line" => :moment},
          optional: true,
          at_most_one: ["est_onblock", "est_onblock_line"]
        },
        %{
          name: "leg_day",
          pattern: ~S"FLD(?<leg_day>[0-9]{2})",
          kinds: %{"leg_day" => :day_of_month},
          optional: true
        },
        %{name: "information", pattern: ~S"SI (?<information>.+)", optional: true}
      ]
    }
  end

  @doc """
  Standard Schedule Message: NEW, CNL, RPL and TIM for one flight and one period. The
  equipment line is only for NEW and RPL, the legs for NEW, RPL and TIM.
  """
  def ssm do
    %{
      "SSM" => [
        %{name: "time_mode", pattern: "(?<time_mode>UTC|LT)"},
        %{name: "action", pattern: "(?<action>NEW|CNL|RPL|TIM)"},
        %{name: "flight", pattern: @flight},
        %{
          name: "period",
          pattern: "(?<start>#{@date}) (?<end>#{@date}) (?<days>[0-9]+)",
          kinds: %{"start" => :date, "end" => :date, "days" => :weekdays},
          not_before: %{"end" => "start"}
        },
        %{
          name: "equipment",
          pattern: "(?<service>[A-Z]) (?<aircraft>[A-Z0-9]{3})(?: (?<configuration>.+))?",
          when: %{capture: "action", in: ["NEW", "RPL"]}
        },
        %{
          name: "leg",
          pattern: "(?<from>[A-Z]{3})(?<dep>[0-9]{4}) (?<to>[A-Z]{3})(?<arr>[0-9]{4})",
          kinds: %{"dep" => :time, "arr" => :time},
          repeat: true,
          when: %{capture: "action", in: ["NEW", "RPL", "TIM"]}
        }
      ]
    }
  end
end
