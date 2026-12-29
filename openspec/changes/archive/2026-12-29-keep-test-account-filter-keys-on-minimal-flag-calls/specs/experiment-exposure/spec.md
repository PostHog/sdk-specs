## MODIFIED Requirements

### Requirement: Exposure capture is built in one best-effort step

The SDK SHALL build a read's `$feature_flag_called` and `$experiment_exposure` events, and their dedupe keys, in one step. Its inputs SHALL be:

- the flag key;
- the evaluation details that supplied the value: the value, `failed`, `reason` and `metadata`;
- the read's context: whether the value was bootstrapped or overridden, whether local evaluation produced the details (and the definitions-loaded time when it did), the request ID, evaluation time and any error the read reports, the capture context (distinct ID and groups), the SDK's event settings such as the minimal-event gate and the keep list from the same source (see "Per-team keep list for minimal flag-called events" in `feature-flag-called-tracker`), and the read's feature flag event decision.

The step SHALL NOT read the value the read returned, flag definitions, other flags' records, or results cached from other evaluations. A wrapper that holds the same evaluation details and context, such as an OpenFeature provider hook, can then reuse the step and produce the same events.

Capturing both events SHALL be best-effort. It SHALL NOT change the value a read returns and SHALL NOT make a read throw or reject. Building the events and their dedupe keys SHALL NOT cause flag evaluation, a flags or definitions request, or a flags reload. The events then go through the SDK's normal capture pipeline, including its configured delivery behavior. The SDK SHALL attempt each event that the read emits independently: a failed capture of one event SHALL NOT stop the SDK from attempting the other. Capture handles an event when it accepts the event for delivery, or when the application's before-send hook (`before_send`, or the SDK's equivalent) discards it. A discard by that hook is the application's own choice, a later read would usually be discarded again, and SDKs that run the hook after the capture call returns cannot see it. Capture fails when the capture call throws, or when the SDK drops the event because its queue is full or closed, or because the SDK is opted out or disabled. The SDK SHALL add an event's dedupe key, in the exposure namespace or the flag-called tracker, only after capture handles that event. A failed capture adds no key, so a later read attempts that event again. Retries after capture accepted an event belong to the capture pipeline. For a config version 1 event, the flag-called tracker keeps its existing rules.

When capture fails, including when application code that runs during capture throws, the SDK SHALL log the failure and return the read's value.

#### Scenario: A failing exposure capture does not break the read
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with value true and variant key "test"
- **AND** application code that runs when the SDK captures `$experiment_exposure` throws an exception
- **WHEN** "checkout-flow" is read
- **THEN** the read returns true without throwing

#### Scenario: A failed exposure capture reserves no key and does not stop the flag-called event
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **AND** application code that runs when the SDK captures `$experiment_exposure` throws an exception once
- **WHEN** "checkout-flow" is read for distinct id "user-123"
- **THEN** one `$feature_flag_called` event is enqueued and no `$experiment_exposure` event is enqueued
- **WHEN** "checkout-flow" is read again for "user-123"
- **THEN** no second `$feature_flag_called` event is enqueued
- **AND** one `$experiment_exposure` event is enqueued with `$feature_flag_variant_key` "test"

#### Scenario: A flag-called event the queue rejects reserves no key and does not stop the exposure
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **AND** the SDK's capture queue rejects the first `$feature_flag_called` event because it is full, and accepts every later event
- **WHEN** "checkout-flow" is read for distinct id "user-123"
- **THEN** no `$feature_flag_called` event is enqueued and one `$experiment_exposure` event is enqueued
- **WHEN** "checkout-flow" is read again for "user-123"
- **THEN** one `$feature_flag_called` event is enqueued
- **AND** no second `$experiment_exposure` event is enqueued

#### Scenario: An exposure that the before-send hook discards keeps its key
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **AND** the application's before-send hook discards every `$experiment_exposure` event and lets every other event through
- **WHEN** "checkout-flow" is read for distinct id "user-123"
- **THEN** one `$feature_flag_called` event is enqueued and no `$experiment_exposure` event is enqueued
- **WHEN** "checkout-flow" is read again for "user-123"
- **THEN** no event is enqueued for "checkout-flow"
- **AND** the before-send hook is not called again for "checkout-flow"

#### Scenario: Missing details are not fetched
- **GIVEN** a client SDK restored flag state for "checkout-flow" that an older SDK version persisted without typed values or rule metadata
- **WHEN** "checkout-flow" is read
- **THEN** no `$experiment_exposure` event is enqueued
- **AND** the read makes no flags request
