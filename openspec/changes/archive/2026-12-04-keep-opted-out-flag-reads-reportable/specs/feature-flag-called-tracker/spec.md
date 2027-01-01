## ADDED Requirements

### Requirement: A read made while opted out stays reportable

A flag read made while the SDK is opted out SHALL NOT emit `$feature_flag_called`, because capture is
gated by the opt-out state (see `opt-in`). That read SHALL NOT mark the flag and value as reported in
the dedupe tracker either, so opting out cannot permanently suppress the flag's exposure.

After `optIn()`, the SDK SHALL report the read exactly once, by either of these paths:

- the next read of the same flag and value emits `$feature_flag_called`, as an unseen outcome would; or
- the SDK replays the suppressed read at opt-in, emits the event there, and marks the dedupe key then,
  so a later read of the same flag and value dedupes against it.

Which of the two an SDK takes is currently SDK-specific, and the SDKs diverge. What an SDK SHALL NOT do
is mark the dedupe tracker for a read whose event capture dropped, leaving the flag unreported until the
next tracker reset. This mirrors "Client-level feature flag event default", where a read that emits no
event also leaves the tracker untouched.

Dropping the event is the same decision as in `opt-in`: opt-in restores capture for future calls, and an
SDK that does not replay the read does not recreate the dropped event.

#### Scenario: A flag read while opted out emits no event (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** opt out is called
- **AND** get feature flag result "beta-ui" is called
- **THEN** no event named "$feature_flag_called" should be enqueued

#### Scenario: The flag is reported after opting back in (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** opt out is called
- **AND** get feature flag result "beta-ui" is called
- **AND** opt in is called
- **AND** get feature flag result "beta-ui" is called
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "beta-ui"
