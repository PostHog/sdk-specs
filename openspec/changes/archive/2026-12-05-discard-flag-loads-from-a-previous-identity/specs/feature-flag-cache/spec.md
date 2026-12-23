## ADDED Requirements

### Requirement: A flag load from a previous identity does not reach the cache

A flag load that was already in flight when the SDK's identity changed SHALL NOT update the cache when it completes: it carries the flags of the identity the caller just left. The identity changes when `reset()` runs, and when `identify()` is called with a distinct id that differs from the current one. The stale response SHALL NOT be written to the cache or to persistent storage, SHALL NOT mark the SDK as having loaded flags, and SHALL NOT be delivered to listeners, as `on-feature-flags` requires for a load discarded by `reset()` or `close()`. A stale response that failed SHALL likewise leave no error state behind. Queuing a reload for the new identity behind the in-flight request does not satisfy this requirement: the stale response still arrives first, so the SDK SHALL drop it on arrival. The SDK MAY drop such a load by any means it chooses, for example an identity generation counter captured before the request and compared when it completes.

Project-scoped data that the same response carries, such as remote config and the project's session replay settings, is not identity-scoped, and the SDK MAY apply it from a stale response.

A caller awaiting the stale request SHALL NOT receive the discarded flags. It receives the result of the reload made for the new identity when one is in flight, and otherwise the SDK's no-result value for that call.

posthog-js core ships this today, which covers posthog-js-lite and posthog-react-native, as does `@posthog/electron`. Conformance of the other client SDKs is unaudited.

#### Scenario: A load in flight across an identity change does not update the cache
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** a feature flag load starts
- **AND** identify is called with distinct id "user-123" before that load completes
- **AND** that load completes with values:
  | key     | value |
  | beta-ui | true  |
- **THEN** cached feature flags should be empty
- **AND** the feature flag listener should not be invoked

#### Scenario: A load in flight across reset does not update the cache
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** a feature flag load starts
- **AND** reset is called before that load completes
- **AND** that load completes with values:
  | key      | value |
  | beta-ui  | true  |
  | checkout | blue  |
- **THEN** cached feature flags should be empty
