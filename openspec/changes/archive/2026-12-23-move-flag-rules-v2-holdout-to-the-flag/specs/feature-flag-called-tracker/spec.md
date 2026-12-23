## MODIFIED Requirements

### Requirement: Config version 2 attribution on `$feature_flag_called`

When the evaluation details that supplied a read's value come from a config version 2 record that the SDK read without a parse error, the `$feature_flag_called` event SHALL carry these properties:

| Property | Source | Presence |
| --- | --- | --- |
| `$feature_flag_config_version` | `metadata.config_version`, the number `2` | always |
| `$feature_flag_reason_code` | `reason.code` | whenever the record has a reason code |
| `$feature_flag_rule_id` | `metadata.rule_id` | by the table below |
| `$feature_flag_rule_type` | `metadata.rule_type` | by the table below |
| `$feature_flag_variant_key` | `metadata.variant_key` | by the table below |

`$feature_flag_config_version` is the flag's config version. It is distinct from `$feature_flag_version`, the version of the flag's row. `$feature_flag_reason_code` is the machine-readable reason code, and it replaces `$feature_flag_reason`, the human-readable description of the reason: a config version 2 event SHALL NOT carry `$feature_flag_reason`. Config version 1 events keep `$feature_flag_reason` where the SDK sends it today.

The rule fields depend on the reason code:

| Reason code | `$feature_flag_rule_id` and `$feature_flag_rule_type` | `$feature_flag_variant_key` |
| --- | --- | --- |
| `experiment_split` with rule type `experiment`, a rule ID and a variant key | sent | sent |
| `experiment_split` with any of those three missing (a malformed split, see `experiment-exposure`) | not sent | not sent |
| `targeting_match` with rule type `targeted_release` or `percentage_rollout` and a rule ID | sent | not sent |
| `rollout_miss` with rule type `percentage_rollout` or `experiment` and a rule ID | sent | not sent |
| `experiment_paused` with rule type `experiment` and a rule ID | sent | not sent |
| `targeting_match`, `rollout_miss` or `experiment_paused` with no rule ID, no rule type, or a rule type the row above does not allow (for example `targeting_match` with rule type `experiment`) | not sent | not sent |
| `holdout`, `no_rule_match`, `missing_group_key`, `flag_disabled`, `dependency_error`, `error`, any `failed` record, any other reason code, and a record with no reason code | not sent | not sent |

In this table a rule ID counts as present only when it is a string in the hyphenated 8-4-4-4-12 hexadecimal UUID form, the form the event schemas require. A rule ID in any other form counts as missing, so its event omits the rule pair. The SDK SHALL take these values only from the record that supplied the value. It SHALL NOT send a field that the table marks "not sent", even when the record carries it.

A holdout belongs to the flag and is checked before its rules, so a `holdout` result names no rule.

A config version 2 record whose reason code is missing or is not one this table names (for example a code a newer server adds) is still a config version 2 result. Its `$feature_flag_called` event SHALL carry `$feature_flag_config_version` 2 and, when the record has a reason code, that code unchanged in `$feature_flag_reason_code`. It SHALL carry no `$feature_flag_rule_id`, `$feature_flag_rule_type` or `$feature_flag_variant_key`, and the read SHALL NOT emit `$experiment_exposure`. The SDK SHALL NOT map the code to another code. Contract 9.0.0 ([posthog-sdk-test-harness#101](https://github.com/PostHog/posthog-sdk-test-harness/pull/101)) accepts these events.

`$feature_flag_rule_id` and `$feature_flag_rule_type` SHALL be sent together or not at all. A record whose rule fields do not form one of the pairs above is invalid producer output: its event keeps `$feature_flag_config_version` and `$feature_flag_reason_code`, omits both rule fields and `$feature_flag_variant_key`, and the value the read returns does not change. The SDK SHALL NOT fill in a missing rule field from the value, the flag key, another flag's record or an earlier result. A rule ID without its rule type, or a pair that names the wrong kind of rule, would look like real attribution in flag analytics; dropping it leaves the reason code to show the gap.

A config version 2 `$feature_flag_called` event SHALL NOT carry `$feature_flag_experiment_id`, a holdout ID, `$feature_flag_forced_variant`, or an assignment seed anywhere in the event.

For a config version 2 record, `$feature_flag_response` SHALL be the legacy rendering of the record's value on every read path, including typed reads: `true` or `false` for a boolean, the string for a string, `false` for `null`, and `true` for a number or an object. It SHALL NOT be a caller default. This holds until an event schema for number and object values is decided.

The SDK SHALL NOT add any of these properties for a config version 1 record, a record from a server that does not send typed values, a missing flag, a bootstrapped value or a client-side override. Those events do not change.

#### Scenario: An experiment split carries the full rule tuple
- **GIVEN** the record for "checkout-flow" has value "blue", reason code `experiment_split`, and metadata config version 2, rule type `experiment`, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event properties include:
  | property                     | value                                |
  | $feature_flag                | checkout-flow                        |
  | $feature_flag_response       | blue                                 |
  | $feature_flag_config_version | 2                                    |
  | $feature_flag_reason_code    | experiment_split                     |
  | $feature_flag_rule_id        | 3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13 |
  | $feature_flag_rule_type      | experiment                           |
  | $feature_flag_variant_key    | test                                 |
- **AND** it has no `$feature_flag_reason`

#### Scenario: A config version 2 event carries the reason code, not the description
- **GIVEN** the record for "beta-ui" has value true, reason code `targeting_match` with description "Matched rule 1", config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_reason_code` "targeting_match"
- **AND** it has no `$feature_flag_reason`

#### Scenario Outline: A holdout carries no rule identity
- **GIVEN** the record for "checkout-flow" has value false, reason code `holdout`, config version 2 and <rule fields>
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "holdout"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

  | rule fields |
  | no rule type or rule id |
  | rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13", which a holdout record should not have |
  | variant key "test", which a holdout record should not have |

#### Scenario: A terminal rollout exclusion names the rule but no variant
- **GIVEN** the record for "checkout-flow" has value false, reason code `rollout_miss`, config version 2, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_reason_code` "rollout_miss" and `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **AND** it has no `$feature_flag_variant_key`

#### Scenario: A paused experiment names the rule but no variant
- **GIVEN** the record for "checkout-flow" has value false, reason code `experiment_paused`, config version 2, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_reason_code` "experiment_paused" and `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **AND** it has no `$feature_flag_variant_key`

#### Scenario: Targeted and percentage matches have no variant
- **GIVEN** the record for "beta-ui" has value true, reason code `targeting_match`, config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **AND** the record for "new-nav" has value true, reason code `targeting_match`, config version 2, rule type `percentage_rollout` and rule id "5a7e3b90-6c1d-4f2e-8b4a-9d0c1e2f3a45"
- **WHEN** reads of "beta-ui" and "new-nav" emit `$feature_flag_called`
- **THEN** each event has `$feature_flag_reason_code` "targeting_match" and its record's rule type and rule id
- **AND** neither event has `$feature_flag_variant_key`

#### Scenario: A no-rule match carries no rule identity
- **GIVEN** the record for "beta-ui" has value false, reason code `no_rule_match` and config version 2
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "no_rule_match"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

#### Scenario: A failed record carries no rule identity
- **GIVEN** the record for "beta-ui" has `failed` true, reason code `dependency_error` and config version 2
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "dependency_error"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

#### Scenario: An unknown reason code is sent unchanged without rule identity
- **GIVEN** the record for "beta-ui" has value true, reason code "future_reason", config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the read returns true
- **AND** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "future_reason"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is enqueued

#### Scenario: A record without a reason code keeps its config version
- **GIVEN** the record for "beta-ui" has value true, config version 2 and no reason
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2
- **AND** it has none of `$feature_flag_reason_code`, `$feature_flag_reason`, `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is enqueued

#### Scenario: A rule ID without a rule type is not sent
- **GIVEN** the record for "beta-ui" has value true, reason code `targeting_match`, config version 2 and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96", and no rule type
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the read returns true
- **AND** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "targeting_match"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

#### Scenario: A targeting match that names an experiment rule is not attributed
- **GIVEN** the record for "checkout-flow" has value true, reason code `targeting_match`, config version 2, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "targeting_match"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is enqueued

#### Scenario: A forbidden field in the record is not sent
- **GIVEN** the record for "checkout-flow" has reason code `experiment_paused`, config version 2, rule type `experiment`, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and also a variant key "test"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **AND** it has no `$feature_flag_variant_key`

#### Scenario: A number value is reported with its legacy rendering
- **GIVEN** the record for "search-ranking" has the number value 25, reason code `targeting_match`, config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **WHEN** a read of "search-ranking" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_response` true

#### Scenario: Config version 1 events do not change
- **GIVEN** the record for "legacy-layout" has value "compact", reason code `condition_match` with description "Matched condition set 1", config version 1 and variant key "compact"
- **WHEN** a read of "legacy-layout" emits `$feature_flag_called`
- **THEN** the event has none of `$feature_flag_config_version`, `$feature_flag_reason_code`, `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** in an SDK that sends `$feature_flag_reason`, the event has `$feature_flag_reason` "Matched condition set 1"

### Requirement: Config version 2 dedupe key

For a `$feature_flag_called` event that carries `$feature_flag_config_version` 2, the tracker key SHALL include, in addition to its existing inputs (the flag key, the `$feature_flag_response` value, and the distinct ID and canonical group context where the SDK includes them):

- the config version;
- the reason code, as sent on the event;
- the rule ID, as sent on the event;
- the rule type, as sent on the event;
- the variant key, as sent on the event.

An absent reason code, rule ID, rule type or variant key SHALL be a key component distinct from every present value. The key SHALL be the same on every read path, so typed and legacy reads of the same flag and outcome dedupe together. The local or remote source, the request ID and the evaluation time SHALL NOT be part of the key. For these events the tracker SHALL add the key only after capture handles the event (accepts it, or the application's before-send hook discards it), and a failed capture (a throw, a full or closed queue, opt-out or a disabled SDK) adds no key, as "Exposure capture is built in one best-effort step" in `experiment-exposure` defines. The key for every other event, including every config version 1 event, does not change, and the tracker's reset, eviction and event-decision rules do not change.

As a result, a repeated read of the same outcome emits no second event, while each of these emits a new event for the same identity, flag and value: another variant of an A/A test, another experiment rule, a holdout after a variant, another outcome of the same rule with no variant (for example a rollout exclusion, then a paused experiment), a release rule that ships an experiment's winning value, and a flag that moves from config version 1 to config version 2. A holdout names no rule, so a change of the flag's rules does not change the key of an identity that stays held out. A tracker reset or an eviction can still let the same outcome emit again.

#### Scenario: A repeated read of the same outcome emits one event
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** "checkout-flow" is read twice for distinct id "user-123"
- **THEN** exactly one `$feature_flag_called` event is enqueued for "checkout-flow"

#### Scenario: Another A/A variant with the same value emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "pricing-page" with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "control"
- **WHEN** a later evaluation assigns "user-123" variant key "test" in the same rule, still with value true
- **AND** "pricing-page" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_variant_key` "test"

#### Scenario: A holdout after a variant emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value false, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "control"
- **WHEN** a later evaluation for "user-123" reports reason code `holdout` and no rule, with value false
- **AND** "checkout-flow" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_reason_code` "holdout" and no `$feature_flag_variant_key`

#### Scenario: A paused experiment after a holdout emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value false, reason code `holdout` and no rule
- **WHEN** a later evaluation for "user-123" reports reason code `experiment_paused`, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13", with value false
- **AND** "checkout-flow" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_reason_code` "experiment_paused" and `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"

#### Scenario: A pause after a rollout exclusion emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value false, reason code `rollout_miss`, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a later evaluation for "user-123" reports reason code `experiment_paused` for the same rule, with value false
- **AND** "checkout-flow" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_reason_code` "experiment_paused"

#### Scenario: Shipping the winner emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** the experiment rule is replaced by a targeted release rule with rule id "d2b8c6f4-1e3a-4c5d-9f07-6a8b2c4e0d13" that returns true
- **AND** "checkout-flow" is read again for "user-123"
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_rule_id` "d2b8c6f4-1e3a-4c5d-9f07-6a8b2c4e0d13"

#### Scenario: Moving a flag to config version 2 emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for the config version 1 flag "beta-ui" with value true
- **WHEN** "beta-ui" becomes a config version 2 flag whose record for "user-123" has value true, reason code `targeting_match`, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **AND** "beta-ui" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_config_version` 2
