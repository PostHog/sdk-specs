## MODIFIED Requirements

### Requirement: Bootstrapped and overridden values emit no exposure

A value served from `bootstrap.featureFlags`, or set by a client-side override, has no reason or rule metadata. A read that returns such a value SHALL NOT emit `$experiment_exposure` and SHALL NOT add an exposure dedupe key. Its `$feature_flag_called` event carries no config version 2 attribution (see `feature-flag-called-tracker`). A client-side override SHALL suppress the exposure even when the record it replaces is a complete experiment split.

Once a flags response replaces a bootstrapped value (see `bootstrap`), the next read SHALL apply the trigger to the record from that response.

The application may read a flag only once, before that response. A flags response SHALL therefore also confirm the last tracked read of a flag that returned a bootstrapped value, when all of these hold:

- the request succeeded, and it was made for the current distinct ID and groups, which are also those of the read;
- the response has a config version 2 record for the flag, and no client-side override applies;
- the record supplies the value and the payload that the read returned. A read that returned `false` counts like any other, because a variant can have that value. Number and object values read as `true`, so only the payload tells two of them apart. Payloads are compared as JSON values, and the order of an object's members does not matter.

For a confirmed read the SDK SHALL emit what a tracked read of that record emits: the attributed `$feature_flag_called`, and `$experiment_exposure` when the record meets the trigger. Both go through their usual dedupe, so a read that the application makes after the response adds no second event. The events MAY carry the time of the response instead of the time of the read.

When the response arrives while the SDK is opted out, or while a client rate limit drops events, the SDK emits nothing for the confirmed read at that time. It MAY hold the read and emit its events once capture works again. Before it emits them, it SHALL check again that the flag still has the value and the payload of the read, for the same distinct ID and groups, and SHALL drop the read when it does not. An SDK that does not hold reads drops it.

The SDK SHALL drop the earlier read, and emit nothing for it, on `reset`, and when a successful response for the current distinct ID and groups replaces the bootstrapped value without confirming the read. A failed request, or a response without a record for the flag that leaves the bootstrapped value in place, SHALL leave the read waiting for a later response. An SDK that dedupes these events per session SHALL NOT report a read of an earlier session.

#### Scenario: A bootstrapped value emits no exposure and reserves nothing
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "checkout-flow": true }`
- **WHEN** "checkout-flow" is read before any flags response
- **THEN** one `$feature_flag_called` event is enqueued without `$feature_flag_config_version`
- **AND** no `$experiment_exposure` event is enqueued
- **WHEN** a flags response arrives whose record for "checkout-flow" is a complete config version 2 experiment split with value true and variant key "test"
- **AND** "checkout-flow" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_variant_key` "test"
- **AND** one `$experiment_exposure` event is enqueued with `$feature_flag_variant_key` "test"

#### Scenario: A flags response confirms an earlier bootstrapped read
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "checkout-flow": false }`
- **AND** "checkout-flow" is read once before any flags response
- **WHEN** a flags response for the same distinct ID and groups arrives whose record for "checkout-flow" is a complete config version 2 experiment split with value false and variant key "control"
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_variant_key` "control", without another read
- **AND** one `$experiment_exposure` event is enqueued with `$feature_flag_variant_key` "control"
- **WHEN** "checkout-flow" is read again
- **THEN** no further `$feature_flag_called` and no further `$experiment_exposure` event is enqueued for "checkout-flow"

#### Scenario: A flags response with another value does not confirm a bootstrapped read
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "checkout-flow": "blue" }`
- **AND** "checkout-flow" is read once before any flags response
- **WHEN** a flags response arrives whose record for "checkout-flow" is a complete config version 2 experiment split with value "green" and variant key "control"
- **THEN** no `$experiment_exposure` event is enqueued for the earlier read
- **WHEN** "checkout-flow" is read again
- **THEN** one `$experiment_exposure` event is enqueued with `$feature_flag_variant_key` "control"

#### Scenario: A flags response with another payload does not confirm a bootstrapped read
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "search-ranking": true }` and `bootstrap.featureFlagPayloads` `{ "search-ranking": {"boost": 2} }`
- **AND** "search-ranking" is read once before any flags response
- **WHEN** a flags response arrives whose record for "search-ranking" is a complete config version 2 experiment split with the object value `{"boost": 3}` and variant key "test"
- **THEN** no `$experiment_exposure` event is enqueued for the earlier read

#### Scenario: An opt-in does not report a bootstrapped read whose payload has changed
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "search-ranking": true }` and `bootstrap.featureFlagPayloads` `{ "search-ranking": {"boost": 2} }`
- **AND** the user opts out, and "search-ranking" is then read once before any flags response
- **AND** a flags response arrives whose record for "search-ranking" is a complete config version 2 experiment split with the object value `{"boost": 2}` and variant key "test"
- **WHEN** a later flags response has the object value `{"boost": 3}` for the same rule and variant
- **AND** the user opts in
- **THEN** no `$experiment_exposure` event is enqueued for the earlier read

#### Scenario: A failed request leaves a bootstrapped read waiting
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "checkout-flow": "blue" }`
- **AND** "checkout-flow" is read once before any flags response
- **WHEN** a flags request fails
- **THEN** no `$experiment_exposure` event is enqueued
- **WHEN** a later flags response arrives whose record for "checkout-flow" is a complete config version 2 experiment split with value "blue" and variant key "test"
- **THEN** one `$experiment_exposure` event is enqueued with `$feature_flag_variant_key` "test"

#### Scenario: Another identity does not confirm a bootstrapped read
- **GIVEN** the SDK is initialized with `bootstrap.featureFlags` `{ "checkout-flow": "blue" }`
- **AND** "checkout-flow" is read once before any flags response
- **WHEN** `identify` is called with distinct id "user-123"
- **AND** a flags response for "user-123" arrives whose record for "checkout-flow" is a complete config version 2 experiment split with value "blue" and variant key "test"
- **THEN** no `$experiment_exposure` event is enqueued for the earlier read

#### Scenario: An override suppresses the exposure
- **GIVEN** the loaded record for "checkout-flow" is a complete config version 2 experiment split with variant key "test"
- **AND** a client-side override sets "checkout-flow" to true
- **WHEN** "checkout-flow" is read
- **THEN** no `$experiment_exposure` event is enqueued
- **AND** the `$feature_flag_called` event carries no `$feature_flag_rule_id` and no `$feature_flag_variant_key`
