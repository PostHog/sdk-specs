## MODIFIED Requirements

### Requirement: Bootstrapped flag reporting on `$feature_flag_called`

When the SDK captures `$feature_flag_called` for a flag that was bootstrapped, it SHALL enrich the event with the bootstrapped context:

- `$feature_flag_bootstrapped_response` — the bootstrapped value for that key, when one was provided.
- `$used_bootstrap_value` — true until the SDK has received a successful `/flags` response, otherwise false. The "flags loaded from remote" signal that drives this SHALL be set after any successful `/flags` response (HTTP 200), including a response that reports `errorsWhileComputingFlags`. It is a global "a remote response has been received" marker, not per-key provenance. It SHALL be cleared on `reset()`, so it correctly reports true again for a new identity until that identity's first `/flags` response.

The SDK SHALL NOT add the bootstrapped payload to the event (see `capture`, **Events omit the properties PostHog does not store**). The payload stays available through the payload getters.

#### Scenario: Flag call before the first flags response reports bootstrap use
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "beta-ui": true }`
- **AND** no `/flags` response has been received
- **WHEN** "beta-ui" is read and `$feature_flag_called` is captured
- **THEN** the event has `$feature_flag_bootstrapped_response` true
- **AND** the event has `$used_bootstrap_value` true

#### Scenario: Flag call after a flags response reports bootstrap not used
- **GIVEN** the SDK was initialized with `bootstrap.featureFlags` `{ "beta-ui": true }`
- **AND** a `/flags` response has been received
- **WHEN** "beta-ui" is read and `$feature_flag_called` is captured
- **THEN** the event has `$used_bootstrap_value` false

#### Scenario: A partial or errored flags response still marks bootstrap not used
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "legacy": true }`
- **AND** a `/flags` response reporting `errorsWhileComputingFlags` has been received
- **WHEN** "legacy" is read and `$feature_flag_called` is captured
- **THEN** the event has `$used_bootstrap_value` false

#### Scenario: Flag call for a bootstrapped payload carries no payload
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "beta-ui": "test" }` and `bootstrap.featureFlagPayloads` `{ "beta-ui": {"k":"v"} }`
- **AND** no `/flags` response has been received
- **WHEN** "beta-ui" is read and `$feature_flag_called` is captured
- **THEN** the event has `$feature_flag_bootstrapped_response` "test"
- **AND** the event has no `$feature_flag_bootstrapped_payload` property
- **AND** `getFeatureFlagPayload("beta-ui")` returns `{"k":"v"}`
