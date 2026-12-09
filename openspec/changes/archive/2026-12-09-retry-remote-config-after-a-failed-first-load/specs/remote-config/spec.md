## ADDED Requirements

### Requirement: Retry the first project configuration load until it succeeds

A client SDK that fetches project remote configuration at initialization and observes app lifecycle and network reachability (`posthog-ios`, `posthog-android`, and hybrid SDKs over them) SHALL keep requesting project configuration until one request succeeds in the process. Until then it SHALL request it again when:

- the network becomes reachable, or
- the app becomes active (comes to the foreground).

The SDK SHALL send at most one request per such event, and only after an attempt has failed: the request made at initialization is not a retry, and an SDK that has never failed SHALL NOT request configuration from these events. It SHALL NOT start a retry while a request is in flight, and it MAY skip one while the platform reports the device offline. This spec requires no timer and no backoff; the two events above are the only triggers.

A retry SHALL follow the same path as the load at initialization: it applies the configuration it receives, triggers feature-flag loading on the same terms, and notifies remote-config and feature-flag listeners for every attempt, including the error state of a failed attempt that `on-feature-flags` requires. A listener SHALL NOT be able to tell a retry from the first load by the notifications it receives.

The "a configuration has succeeded" marker SHALL be process-scoped. After the first success the SDK SHALL stop retrying, and clearing user-scoped state (reset, or clearing remote-config-derived caches) SHALL NOT revive the retries, because the marker records what this process observed rather than anything about the current person.

A failed attempt SHALL NOT count as a loaded configuration for a consumer that distinguishes the first applied configuration from a later one. Session replay gated by a linked flag SHALL treat a configuration as a later one only once feature flags have loaded after a live configuration was applied. Otherwise a retry that succeeds reads a flag that has not loaded yet as a mid-session disable and stops recording for the rest of the process.

Browser SDKs are out of scope: they take project configuration from the token-specific loader (see "Project configuration delivery and scope") and have no event of this shape. Server SDKs are out of scope.

Why: on a first launch nothing is cached, so the single request made at initialization is the only source of the session replay, surveys and error tracking settings. An app launched offline, or in the background with no network, lost those features for the whole process even after the user opened it with a working network.

#### Scenario: A failed first configuration load is requested again when the app becomes active (@client)
- **GIVEN** a client SDK initialized with no cached project configuration
- **AND** its project configuration request at initialization failed
- **WHEN** the app becomes active
- **THEN** the SDK sends one project configuration request
- **AND** the configuration it receives is applied as the load at initialization would have applied it

#### Scenario: A failed first configuration load is requested again when the network comes back (@client)
- **GIVEN** a client SDK initialized with no cached project configuration
- **AND** its project configuration request at initialization failed because the device was offline
- **WHEN** the network becomes reachable
- **THEN** the SDK sends one project configuration request

#### Scenario: Session replay starts after a successful retry (@client)
- **GIVEN** a client SDK whose project configuration request at initialization failed, so session replay has not started
- **AND** the project enables session replay, gated by a linked feature flag that matches the current person
- **WHEN** the app becomes active and the retried request succeeds
- **AND** feature flags load after that configuration was applied
- **THEN** session replay starts
- **AND** the SDK does not treat the retried configuration as a mid-session disable of a recording in progress

#### Scenario: A configuration that already loaded is not requested again (@client)
- **GIVEN** a client SDK whose project configuration request at initialization succeeded
- **WHEN** the app becomes active and the network becomes reachable
- **THEN** the SDK sends no further project configuration request

#### Scenario: Each trigger sends at most one request (@client)
- **GIVEN** a client SDK whose project configuration request at initialization failed
- **WHEN** the app becomes active twice while the first retry is still in flight
- **THEN** the SDK has one project configuration request in flight
- **AND** it sends the next one only after that request has settled and another trigger fires

#### Scenario: A retry notifies feature flag listeners like the first load (@client)
- **GIVEN** a client SDK whose project configuration request at initialization failed, with a registered feature flag listener
- **WHEN** the app becomes active and the retried request also fails
- **THEN** the listener is notified with the error state that a failed load at initialization reports
- **AND** a later retry that succeeds notifies the listener without that error state

#### Scenario: Clearing user-scoped state does not revive the retries (@client)
- **GIVEN** a client SDK whose project configuration request has succeeded once in this process
- **WHEN** the SDK clears its user-scoped state and the app becomes active
- **THEN** the SDK sends no project configuration request from that event
