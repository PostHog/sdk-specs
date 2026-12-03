## ADDED Requirements

### Requirement: A server client can be disabled and enabled while it runs

The disabled state is a runtime state, not only a constructor decision. A server SDK SHALL offer a
way to turn a running client off and on again and a way to read the current state, and SHALL read
that state when each call runs rather than when the client is built. posthog-python exposes the
mutable `disabled` setting, posthog-php `setDisabled()` and `isDisabled()`, and posthog-go
`Disable()` and `Enable()` with the existing `IsEnabled`. An SDK MAY put the methods on a separate
interface rather than on its client type so that third-party implementations of the client keep
compiling, as posthog-go does with `Disabler`.

A disabled client SHALL behave exactly like a client built with the disabled option: there is one
disabled state, not one per entry point. While a client is disabled:

- Every capture entry point — `capture`, `identify`, `alias`, `group identify`, exception capture,
  AI capture, and any raw enqueue — SHALL return immediately with no event and no network request,
  as the **Disabled/opt-out short-circuit** step describes. The check SHALL run before input
  validation and before work the event would need, so an exception capture SHALL NOT read stack
  frames or source files.
- Every feature flag read SHALL return its default without a request, including the single-flag,
  payload, bulk, snapshot, and remote-config reads, and SHALL NOT reload flag definitions.
  Scheduled polling for flag definitions and remote config SHALL be skipped while disabled.
- An email send SHALL make no request and SHALL report `client_disabled`, as `emails` requires.
- The SDK SHALL NOT throw. It MAY return the value it already returns for a call that produced no
  event — nothing, a false, or an SDK error that names the disabled client, as posthog-go's
  `ErrSDKDisabled` does — and the value SHALL be the same one a client built disabled returns.

A disabled flag read SHALL NOT send `$feature_flag_called` and SHALL NOT record the read as
reported, so the first read of that flag after the client is enabled again still sends the event.
`feature-flag-called-tracker` already says a capture that a disabled SDK dropped adds no dedupe
key; a runtime disable SHALL behave the same way.

Disabling SHALL NOT discard work the client already accepted. Events enqueued before the client was
disabled SHALL stay queued, and an explicit flush, the flush interval, and shutdown SHALL still
deliver them.

Enabling a client SHALL resume all of the above, subject to the project token. A client built with
the disabled option and a usable project token SHALL build its real transport, make no request at
startup, and send once enabled; where its configuration would load flag definitions at startup, the
first enable SHALL start that load once, however often the client is disabled and enabled
afterwards. A client whose project token is unusable — empty, whitespace-only, or a `phx_` personal
API key — SHALL stay disabled and SHALL NOT be enabled by this API, because **The client fails open
on a missing or personal API key** owns that state. Shutdown is also not undone by enabling: a
closed client stays closed.

An SDK MAY keep the disabled state and the opt-out state as one concept or as two. Where they are
two, as in posthog-python, posthog-php and posthog-go, the disabled state SHALL gate flag reads,
definition loading and email as described here, which opt-out alone does not. posthog-node's
`disable()` and `enable()` are aliases for `optOut()` and `optIn()` and therefore gate capture only;
that is allowed variation today and not the winner this requirement states.

A framework integration that creates a client per request, job, or command SHALL scope a runtime
change to that request, job, or command, and SHALL restore the caller's state when a nested one
ends, so a job that disables the client does not leak the change to its caller. posthog-php's
Laravel package does this.

#### Scenario: A runtime disable stops capture without throwing (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **WHEN** the client is disabled at runtime
- **AND** capture is called with distinct id "user-123" and event "Signed Up"
- **AND** pending captures are flushed
- **THEN** the capture call should not throw
- **AND** no capture request should have been received

#### Scenario: Events accepted before the disable are still delivered (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 10
- **WHEN** capture is called with distinct id "user-123" and event "Signed Up"
- **AND** the client is disabled at runtime
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** the request should contain only the event "Signed Up"

#### Scenario: Enabling the client resumes capture (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **WHEN** the client is disabled at runtime
- **AND** capture is called with distinct id "user-123" and event "Dropped"
- **AND** the client is enabled at runtime
- **AND** capture is called with distinct id "user-123" and event "Signed Up"
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** the request should contain only the event "Signed Up"

#### Scenario: A flag read while disabled is not remembered as reported (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **WHEN** the client is disabled at runtime
- **AND** the flag "beta-feature" is read for distinct id "user-123"
- **AND** the client is enabled at runtime
- **AND** the flag "beta-feature" is read for distinct id "user-123"
- **AND** pending captures are flushed
- **THEN** exactly one "$feature_flag_called" event should have been received

#### Scenario: A client without a usable token cannot be enabled (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phx_secret_personal_key" and flush threshold 1
- **WHEN** the client is enabled at runtime
- **AND** capture is called with distinct id "user-123" and event "Signed Up"
- **AND** pending captures are flushed
- **THEN** no capture request should have been received
