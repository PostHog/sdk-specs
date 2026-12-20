## ADDED Requirements

### Requirement: Browser SDKs send queued events when the page is hidden

A browser SDK SHALL send the events it has queued when the page's visibility changes to hidden, without waiting for the batch threshold, the flush timer, or `pagehide`. A mobile browser can freeze a hidden page and later discard it without ever firing `pagehide`, so the hidden transition is the last point at which the page can reliably send. An SDK that does so SHALL meet these rules:

- **Starts before the page can freeze.** The send SHALL start inside the visibility handler, before it returns. The SDK SHALL NOT await asynchronous work, such as a streaming compression API, before starting the request. Where it cannot compress the batch synchronously it SHALL send it uncompressed.
- **Uses a transport the browser finishes without the page.** The request SHALL go out as a `keepalive` fetch or a beacon, within that transport's byte budget. Events that do not fit SHALL stay queued for the next send. Where the SDK has other queues, such as session recordings, it SHOULD give the event queue the budget first.
- **Does not tear the page down.** A hidden page usually comes back. The SDK SHALL NOT capture `$pageleave`, end the session, or remove its listeners, and capture, retry and the feature-flag machinery SHALL keep working. The SDK SHALL reset the flush timer as a regular flush does, so interval flushes continue once the page is shown again.
- **Keeps failed events, sends nothing twice.** Events whose request fails SHALL go back to the queue, in their original order, for a later flush. Events SHALL leave the queue while their request is in flight, so a `flush()` during that time, or a `pagehide` that follows the hidden transition, does not send them a second time.
- **Covers an app's own flush while hidden.** While the page stays hidden, `flush()` SHALL take this same path and start its request before it returns, whichever listener runs first.
- **Is removed on teardown.** `shutdown` SHALL remove the visibility listener with the SDK's other lifecycle listeners.

This is best effort, as the `pagehide` path is: a page discarded after a failed send loses those events, and keeping them stored until the response arrives would make a page's last batch send again on its next visit.

Server SDKs and native clients have no page visibility model and are outside this requirement. Native clients deliver the equivalent guarantee on background transitions; see `application-lifecycle`.

#### Scenario: A hidden page sends its queued events (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will accept the next ingestion request with status 200
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** the event queue contains events:
  | event  | distinct_id |
  | First  | user-123    |
  | Second | user-123    |
- **WHEN** the page's visibility changes to hidden
- **THEN** the mock server should receive a batch containing events:
  | event  |
  | First  |
  | Second |
- **AND** the request should have been started before the visibility handler returned
- **AND** the request should use a transport the browser completes after the page is discarded

#### Scenario: A page that becomes visible sends nothing (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** the event queue contains an event named "Waiting" with distinct ID "user-123"
- **WHEN** the page's visibility changes to visible
- **THEN** no network request should be sent
- **AND** the event named "Waiting" should remain queued

#### Scenario: A failed send while hidden keeps the events for the next flush (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will fail the next ingestion request with status 503
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** the event queue contains an event named "Save" with distinct ID "user-123"
- **WHEN** the page's visibility changes to hidden
- **THEN** the event named "Save" should remain queued for retry
- **WHEN** the page's visibility changes to visible and flush is called
- **THEN** the mock server should receive event "Save"

#### Scenario: A hidden page followed by pagehide sends the events once (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will accept ingestion requests with status 200
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** the event queue contains an event named "Last" with distinct ID "user-123"
- **WHEN** the page's visibility changes to hidden and the page then fires `pagehide`
- **THEN** the mock server should receive event "Last" exactly once

#### Scenario: The page keeps working after it is shown again (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock server will accept ingestion requests with status 200
- **GIVEN** the browser SDK is initialized with token "test-token"
- **AND** the event queue contains an event named "Before" with distinct ID "user-123"
- **WHEN** the page's visibility changes to hidden
- **THEN** no event named "$pageleave" should be captured
- **WHEN** the page's visibility changes to visible and capture is called with event "After" and distinct ID "user-123"
- **THEN** the mock server should receive event "After" without the app calling flush
