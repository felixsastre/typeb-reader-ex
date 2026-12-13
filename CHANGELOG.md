# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/). Every change of behaviour is listed under **Changed**, with the reason and the feature it comes from.

## [Unreleased]

### Changed

- A delay notice (ED, NI) takes a time written `hhmm` as well as `ddhhmm`, as every other time does (`features/mvt_reading.feature`, "A delay notice can give its time without the day").
- A delay code can have letters (`features/mvt_reading.feature`, "A delay code can have letters").
- A grammar with a wrongly shaped `kinds`, `not_before` or `at_most_one` returns `{:error, reason}` instead of raising. A grammar with a message type that is not a text, or where a later line captures a name of an `at_most_one`, is refused. Covered by unit tests only.
- The assumptions of the features now say how two-digit years, spaces in the configuration and unsupported actions are treated. No change of behaviour.

### Added

- Reading of the envelope of a Type B message and of the body by grammar (`features/typeb_envelope.feature`).
- Standard Schedule Messages NEW, CNL, RPL and TIM (`features/ssm_reading.feature`).
- Movement messages: departure, arrival and delay notice (`features/mvt_reading.feature`).
