# Spec Delta

## ADDED Requirements

### Requirement: Tracker clears on opt-out

Whenever a client SDK's `optOut()` or `opt_out_capturing()` takes effect (excluding browser cookieless no-ops or already-cookieless calls, per `opt-in`), the SDK SHALL clear the `$feature_flag_called` deduplication tracker so that a flag read whose event was unsent or unacknowledged is not silently suppressed after a subsequent `optIn()`.

#### Scenario: Tracker clears on opt-out (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and request batching enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** get feature flag "beta-ui" is called before flushing
- **WHEN** opt out is called
- **AND** opt in is called
- **AND** get feature flag "beta-ui" is called again
- **AND** flush is called
- **THEN** the mock server should receive one "$feature_flag_called" event for flag "beta-ui"
