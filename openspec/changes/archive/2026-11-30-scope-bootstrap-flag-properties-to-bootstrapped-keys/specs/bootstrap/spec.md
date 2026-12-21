## MODIFIED Requirements

### Requirement: Bootstrapped flag reporting on `$feature_flag_called`

When the SDK captures `$feature_flag_called` for a flag that was bootstrapped, it SHALL enrich the event with the bootstrapped context:

- `$feature_flag_bootstrapped_response` — the bootstrapped value for that key, when one was provided.
- `$feature_flag_bootstrapped_payload` — the bootstrapped payload for that key, when one was provided.
- `$used_bootstrap_value` — true until the SDK has received a successful `/flags` response, otherwise false. The "flags loaded from remote" signal that drives this SHALL be set after any successful `/flags` response (HTTP 200), including a response that reports `errorsWhileComputingFlags`. The value is a global "a remote response has been received" marker, not per-key provenance: it does not say that this key's value came from the bootstrap. It SHALL be cleared on `reset()`, so it correctly reports true again for a new identity until that identity's first `/flags` response.

Attachment is per key. All three properties SHALL be attached only when the read key had a bootstrapped value, so a `$feature_flag_called` for a key that was not in `bootstrap.featureFlags` carries none of them — not even as `null`. The three SHALL be read from one consistent view of the bootstrap state, so an event cannot carry a response without its payload or a `$used_bootstrap_value` resolved at a different instant.

Known gap: posthog-js (web) attaches all three to every `$feature_flag_called`, with `$feature_flag_bootstrapped_response` and `$feature_flag_bootstrapped_payload` as `null` for a key that was not bootstrapped, and posthog-js-lite and `@posthog/electron` attach `$used_bootstrap_value` to every such event. A follow-up should scope attachment there.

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

#### Scenario: A flag that was not bootstrapped carries no bootstrap properties
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "beta-ui": true }`
- **AND** no `/flags` response has been received
- **WHEN** "other-flag", which was not bootstrapped, is read and `$feature_flag_called` is captured
- **THEN** the event has no `$used_bootstrap_value` property
- **AND** the event has no `$feature_flag_bootstrapped_response` property
- **AND** the event has no `$feature_flag_bootstrapped_payload` property
