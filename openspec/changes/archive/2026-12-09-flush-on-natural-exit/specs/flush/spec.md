## ADDED Requirements

### Requirement: Server SDKs flush queued events when the process exits on its own

Where the runtime offers a hook that runs when the host process ends on its own, without the app calling `shutdown`, a server SDK SHOULD use it to deliver events still queued. An SDK that does so SHALL meet these rules:

- **Bounded.** One deadline SHALL cover every queue the client flushes (events, and logs, metrics or spans where it has them). The SDK SHOULD share that deadline across every live client, so many clients don't add up. The value is SDK-defined.
- **Doesn't hold the process open.** At the deadline the SDK SHALL stop, start no further flush or retry, and abandon or cancel sends still in flight, as `shutdown` does when its timeout elapses. A drain also stops when a pass delivers nothing (Behavior step 3), so a failing endpoint gets one attempt. Undelivered records stay queued where the SDK keeps them.
- **Doesn't tear the client down unless the process is certainly ending.** Where the process can continue after the hook (Node's `beforeExit`), the client SHALL keep working: pollers, error tracking and other APIs keep running, and the client stays registered so a later natural exit flushes again. Where the hook is final, or fires because the client itself is being destroyed, the SDK MAY stop its workers or run its full `shutdown`.
- **Never fails the app.** The exit flush SHALL NOT throw, raise or reject, and SHALL NOT change the process exit status. Failures are logged.

The SDK SHALL NOT install the hook where the runtime has none, such as edge or serverless runtimes; there the app flushes through `waitUntil` or a platform wrapper. Explicit `shutdown` remains the guaranteed path: the exit flush is best effort and does not cover signals, forced exits such as `process.exit()`, crashes, or a frozen serverless runtime.

#### Scenario: Queued events are sent when the process exits on its own (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will accept the next ingestion request with status 200
- **GIVEN** the SDK is initialized with token "test-token" in a host process that has a natural-exit hook
- **AND** capture is called with event "Script Ran" and distinct ID "user-123"
- **WHEN** the host process ends on its own without calling flush or shutdown
- **THEN** the mock server should receive event "Script Ran"
- **AND** the process should exit with status 0

#### Scenario: A dead endpoint doesn't hold the process past the deadline (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will hold every ingestion request without responding
- **GIVEN** the SDK is initialized with token "test-token" in a host process that has a natural-exit hook
- **AND** capture is called with event "Script Ran" and distinct ID "user-123"
- **WHEN** the host process ends on its own without calling flush or shutdown
- **THEN** the process should exit within the SDK's exit-flush deadline plus a small margin
- **AND** the process should exit with status 0

#### Scenario: The client keeps working when the process continues after the hook (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will accept ingestion requests with status 200
- **GIVEN** the SDK is initialized with token "test-token" in a host process whose natural-exit hook can be followed by more work
- **AND** capture is called with event "First" and distinct ID "user-123"
- **WHEN** the natural-exit hook runs and the app then captures event "Later" with distinct ID "user-123"
- **THEN** the mock server should receive event "First"
- **AND** feature flags should still evaluate
- **WHEN** the host process ends on its own
- **THEN** the mock server should receive event "Later"

#### Scenario: Edge and serverless runtimes get no exit hook (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **GIVEN** the SDK is initialized with token "test-token" in an edge or serverless runtime that has no natural-exit hook
- **WHEN** capture is called with event "Request Handled" and distinct ID "user-123"
- **THEN** the SDK should not register a process-exit hook
- **AND** the event should be delivered only by a flush or shutdown the app runs, for example through `waitUntil`
