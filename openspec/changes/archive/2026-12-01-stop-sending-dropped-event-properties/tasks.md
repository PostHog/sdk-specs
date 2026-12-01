## 1. Spec delta

- [x] 1.1 Add "Events omit the properties PostHog does not store" to `capture`, with the property table, the caller pass-through rule, the no-option rule, and scenarios for a client event, a server snapshot capture, `send_feature_flags`, `$feature_flag_called`, survey and tour state, and a caller-supplied value
- [x] 1.2 Modify `capture` "Server SDKs build every event in one layer order" to drop `$active_feature_flags` from the fill layer
- [x] 1.3 Remove `capture` "Empty variant is not an active feature flag"
- [x] 1.4 Modify `evaluate-flags` "Reuse snapshot for capture enrichment"
- [x] 1.5 Modify `experiment-exposure` "Experiment exposure properties" and add a no-payload scenario
- [x] 1.6 Modify `bootstrap` "Bootstrapped flag reporting on `$feature_flag_called`" and add a no-payload scenario
- [x] 1.7 Confirm that `feature-flag-called-tracker` and `migration/yaml-parity-v1` name none of the dropped properties

## 2. Acceptance

- [x] 2.1 Replace the empty-variant scenario in `acceptance/public/capture.feature` with the new client scenario
- [x] 2.2 Replace the `$active_feature_flags` assertions in `acceptance/public/evaluate-flags.feature` with an absence check

## 3. Apply and archive

- [x] 3.1 Run `openspec validate stop-sending-dropped-event-properties --strict`
- [x] 3.2 Archive the change, which syncs the deltas into `openspec/specs/`
- [x] 3.3 Hand-edit `capture/spec.md` **Behavior** (server enrichment step) and **Interactions** (feature flags line) to stop naming `$active_feature_flags`, and **State & lifecycle** to call survey and tour activation persisted state
- [x] 3.4 Run `openspec validate --specs --strict`

## 4. Compliance notes

- [x] 4.1 Add a dated "spec changed, not re-audited" note to the compliance file of each affected SDK, naming the properties it must stop sending, without rescoring any row
