## MODIFIED Requirements

### Requirement: Experiment exposure properties

Each `$experiment_exposure` event SHALL carry these properties:

| Property | Value |
| --- | --- |
| `$feature_flag` | The flag key. |
| `$feature_flag_response` | The legacy rendering of the record's value, the same as on the paired `$feature_flag_called` event: `true` or `false` for a boolean, the string for a string, `false` for `null`, and `true` for a number or an object. |
| `$feature_flag_variant_key` | `metadata.variant_key` |
| `$feature_flag_rule_id` | `metadata.rule_id` |
| `locally_evaluated` | `true` when local evaluation produced the details, otherwise `false`. Client SDKs, whose values come from the flags service, send `false`. |

`$feature_flag_response` on the exposure is diagnostic only. The variant key is `$feature_flag_variant_key`, which separates variants whose values are equal. It is named after `metadata.variant_key`, not after the value: for config version 2 the variant key and the value are separate, so a variant `control` can have the value `false` and a variant `boosted` the value `25`. The rule ID identifies the experiment rule, and its presence marks the exposure as sent by the SDK.

The exposure SHALL NOT carry `$feature_flag_config_version`, `$feature_flag_reason_code`, `$feature_flag_rule_type` or `$experiment_exposure_source`. The SDK sends the exposure only for a config version 2 experiment split, so their values would be constants. The paired `$feature_flag_called` event keeps them (see `feature-flag-called-tracker`).

The SDK SHALL also include each of these that is available for the read, with the value it puts on the paired `$feature_flag_called` event:

- `$feature_flag_id` and `$feature_flag_version` from the record's metadata;
- `$feature_flag_request_id` and `$feature_flag_evaluated_at`;
- the time the flag definitions were loaded, for locally evaluated results, under the name the SDK uses on `$feature_flag_called` (for example `$feature_flag_definitions_loaded_at`);
- the library identity (`$lib`, `$lib_version`);
- `$groups`.

The SDK SHALL capture the exposure for the same capture identity as the paired `$feature_flag_called` event: the same distinct ID, group context, person-processing setting and session. The exposure SHALL be a separate capture with its own event UUID.

The exposure MAY also carry `$feature/<key>` and the other properties the SDK's normal capture path adds, for transport compatibility. The SDK SHALL NOT add `$feature_flag_payload` or any other property listed in `capture`, **Events omit the properties PostHog does not store**, to the exposure. It SHALL NOT carry `$feature_flag_experiment_id`, a holdout ID, `$feature_flag_forced_variant`, or an assignment seed anywhere in the event, even when the record carries such a field. Minimal-event mode (see `feature-flag-called-tracker`) SHALL NOT apply to `$experiment_exposure`.

#### Scenario: Exposure properties of a remotely evaluated split
- **GIVEN** a server SDK evaluates "checkout-flow" remotely for distinct id "user-123"
- **AND** the record has value true, reason code `experiment_split`, and metadata id 412, version 9, config version 2, rule type `experiment`, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **AND** the response has request id "7c0e5d1a-3b2f-4e6d-8a9c-0f1e2d3c4b5a"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the `$experiment_exposure` event has distinct id "user-123" and these properties:
  | property                  | value                                |
  | $feature_flag             | checkout-flow                        |
  | $feature_flag_response    | true                                 |
  | $feature_flag_variant_key | test                                 |
  | $feature_flag_rule_id     | 3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13 |
  | locally_evaluated         | false                                |
  | $feature_flag_id          | 412                                  |
  | $feature_flag_version     | 9                                    |
  | $feature_flag_request_id  | 7c0e5d1a-3b2f-4e6d-8a9c-0f1e2d3c4b5a |
- **AND** it has none of `$feature_flag_config_version`, `$feature_flag_reason_code`, `$feature_flag_rule_type` and `$experiment_exposure_source`
- **AND** its event UUID differs from the UUID of the paired `$feature_flag_called` event

#### Scenario: The exposure carries no flag payload
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with variant key "test" and the payload `{"cta":"Try now"}`
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the `$experiment_exposure` event has no `$feature_flag_payload` property
- **AND** the `$feature_flag_called` event has no `$feature_flag_payload` property

#### Scenario: A number-valued variant is rendered as true
- **GIVEN** the record for "search-ranking" is a complete config version 2 experiment split with variant key "boosted" and the number value 25
- **WHEN** a read of "search-ranking" emits `$feature_flag_called`
- **THEN** the `$experiment_exposure` event has `$feature_flag_response` true and `$feature_flag_variant_key` "boosted"

#### Scenario: An unexpected experiment ID is not sent
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with variant key "test" that also carries `metadata.experiment_id` 301
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** one `$experiment_exposure` event is enqueued
- **AND** neither event has a `$feature_flag_experiment_id` property

#### Scenario: Group context is carried on the exposure
- **GIVEN** a server SDK evaluates the group flag "checkout-flow" for distinct id "user-123" with group "company" "company-123"
- **AND** the record is a complete config version 2 experiment split with variant key "test"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the `$experiment_exposure` event has `$groups` with "company" "company-123"
