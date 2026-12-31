# Spec Delta

## MODIFIED Requirements

### Requirement: Experiment exposure dedupe

The SDK SHALL dedupe `$experiment_exposure` in its own namespace, separate from the `$feature_flag_called` tracker entries. The key SHALL be:

- the distinct ID, as the string the event carries, so that reads which pass one identity as different types (for example the number 123 and the string "123") share one key;
- the canonical group context, normalized as the flag-called tracker normalizes it;
- the flag key;
- the config version;
- the rule ID;
- the variant key.

Nothing else SHALL be part of the key. In particular the value, its legacy rendering, the request ID, the evaluation time, the local or remote source and the flag's row version are left out. A remote result that repeats an earlier local assignment is therefore not a second exposure, while variants with equal values stay separate through their variant keys.

A read SHALL emit the exposure only when its key is not yet in the namespace. The SDK SHALL add the key only after capture handles the exposure, as "Exposure capture is built in one best-effort step" defines. An SDK SHOULD stop concurrent reads from emitting the same exposure twice, for example by holding the key while capture runs and releasing it when capture fails.

An SDK that stores both events' dedupe entries in one cache SHALL keep the two namespaces distinct within it, for example by making the event name part of each key, so an entry for `$feature_flag_called` never suppresses its exposure and the reverse.

Bootstrapped and overridden values SHALL NOT add an exposure key.

The namespace SHALL be bounded and evicted like the flag-called tracker: when it reaches capacity it evicts old entries incrementally and is never cleared wholesale for capacity. It SHALL be cleared at the same identity-reset, opt-out (`opt-in`), and close or shutdown boundaries as the tracker. A flags reload SHALL NOT clear it, even when the reload clears the flag-called tracker, because its key already identifies the assignment. An SDK that persists the flag-called tracker MAY persist the namespace in the same way.

#### Scenario: A repeated read emits one exposure
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** "checkout-flow" is read three times for distinct id "user-123"
- **THEN** exactly one `$feature_flag_called` and exactly one `$experiment_exposure` event are enqueued for "checkout-flow"

#### Scenario: A remote result after the same local assignment is not a second exposure
- **GIVEN** a server SDK evaluated "checkout-flow" locally for distinct id "user-123" and emitted an exposure for rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test" with `locally_evaluated` true
- **WHEN** a later read for "user-123" is answered by remote evaluation with the same rule id and variant key, a new request id and a new evaluation time
- **THEN** no second `$experiment_exposure` event is enqueued for "checkout-flow" and "user-123"

#### Scenario: A flags reload does not repeat an exposure
- **GIVEN** a read for distinct id "user-123" emitted an exposure for "checkout-flow" with rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** the SDK reloads its flags and the new record for "checkout-flow" is the same split
- **AND** "checkout-flow" is read again for "user-123"
- **THEN** no second `$experiment_exposure` event is enqueued

#### Scenario: A/A variants with equal values stay separate
- **GIVEN** the flag "pricing-page" has an experiment rule whose variants "control" and "test" both return true
- **AND** a read for distinct id "user-123" emitted an exposure for variant key "control"
- **WHEN** a later evaluation for "user-123" assigns variant key "test" in the same rule, still with value true
- **AND** "pricing-page" is read again
- **THEN** a second `$experiment_exposure` event is enqueued for "pricing-page" with `$feature_flag_variant_key` "test"

#### Scenario: A new experiment rule is a new exposure
- **GIVEN** a read for distinct id "user-123" emitted an exposure for "checkout-flow" with rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** the flag's next evaluation for "user-123" is a split by another experiment rule with rule id "8e2d4a61-0b5c-4f3a-a7d9-1c6e2b9f4d70" and variant key "test"
- **AND** "checkout-flow" is read again
- **THEN** a second `$experiment_exposure` event is enqueued with `$feature_flag_rule_id` "8e2d4a61-0b5c-4f3a-a7d9-1c6e2b9f4d70"

#### Scenario: Another group is a new exposure
- **GIVEN** a server SDK emitted an exposure for the group flag "checkout-flow", distinct id "user-123" and group "company" "company-123"
- **WHEN** "checkout-flow" is read for "user-123" with group "company" "company-456" and the record is a split with the same rule id and variant key
- **THEN** a second `$experiment_exposure` event is enqueued

#### Scenario: A repeated flag-called event does not suppress a new exposure
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` and `$experiment_exposure` for "checkout-flow", a complete config version 2 experiment split with rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **AND** the exposure namespace has since evicted that exposure key, while the flag-called tracker still holds its entry
- **WHEN** "checkout-flow" is read again for "user-123" with the same record
- **THEN** no second `$feature_flag_called` event is enqueued
- **AND** one more `$experiment_exposure` event is enqueued with `$feature_flag_variant_key` "test"

#### Scenario: The flag-called entry does not suppress its exposure
- **GIVEN** an SDK stores flag-called and exposure dedupe entries in one cache
- **AND** the record for "checkout-flow" is a complete config version 2 experiment split with variant key "test"
- **WHEN** a read of "checkout-flow" marks its `$feature_flag_called` entry before it checks the exposure entry
- **THEN** both `$feature_flag_called` and `$experiment_exposure` are enqueued for that read

#### Scenario: Opt-out clears the exposure dedupe namespace
- **GIVEN** a client SDK with request batching enabled
- **AND** the record for "checkout-flow" is a complete config version 2 experiment split with rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **AND** a tracked read of "checkout-flow" has queued `$experiment_exposure` before flushing
- **WHEN** `optOut()` is called
- **AND** `optIn()` is called
- **AND** "checkout-flow" is read again and the SDK flushes
- **THEN** the mock server receives one `$experiment_exposure` event for "checkout-flow" with `$feature_flag_variant_key` "test"
- **AND** the pre-opt-out queued exposure was not delivered
