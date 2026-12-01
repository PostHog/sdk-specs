## MODIFIED Requirements

### Requirement: Reuse snapshot for capture enrichment

The server SDK SHALL allow a `FeatureFlagEvaluations` snapshot to be supplied to `capture(...)` (field name and call shape per platform convention). Capture SHALL attach the exact values retained in that snapshot as `$feature/<key>` properties without evaluating flags again. Capture SHALL NOT attach `$active_feature_flags` (see `capture`, **Events omit the properties PostHog does not store**).

By default, capture SHALL attach all flags retained by the supplied snapshot. A caller MAY pass a filtered snapshot to attach a deliberate subset. When the SDK also retains a deprecated capture-time option that fetches feature flags, the supplied snapshot SHALL take precedence so capture does not discard the exact values on which the application branched or make another evaluation request.

#### Scenario: Capture uses the exact snapshot decision without reevaluation
- **GIVEN** a snapshot contains "checkout" with variant "blue" and "new-nav" with value `false`
- **AND** application code branches on that snapshot
- **AND** a later remote evaluation would return different values
- **WHEN** an event is captured with the snapshot
- **THEN** the event has `$feature/checkout` equal to "blue"
- **AND** the event has `$feature/new-nav` equal to `false`
- **AND** the event has no `$active_feature_flags` property
- **AND** capture makes no feature-flag evaluation request
