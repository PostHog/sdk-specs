## MODIFIED Requirements

### Requirement: Canonical get-feature-flags behavior

The SDK SHALL implement the canonical `get-feature-flags` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below. A key → value map SHALL NOT include payloads. On SDKs where `getAllFeatureFlags()` returns a list of flag result objects, each entry MAY carry the flag's payload, as `get-feature-flag-result` does, and the list conforms in place of the map.

#### Scenario: Bulk getter returns all cached flag values (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key      | value |
  | beta-ui  | true  |
  | checkout | blue  |
- **WHEN** get feature flags is called
- **THEN** the returned feature flags should be:
  | key      | value |
  | beta-ui  | true  |
  | checkout | blue  |

#### Scenario: Bulk getter evaluates all available flags for explicit context (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** local feature flag definitions include flags:
  | key      | value_for_user_123 |
  | beta-ui  | true               |
  | checkout | blue               |
- **WHEN** get feature flags is called for distinct id "user-123"
- **THEN** the returned feature flags should be:
  | key      | value |
  | beta-ui  | true  |
  | checkout | blue  |

#### Scenario: Bulk getter can suppress tracking events (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flags is called with tracking disabled
- **THEN** no event named "$feature_flag_called" should be enqueued

