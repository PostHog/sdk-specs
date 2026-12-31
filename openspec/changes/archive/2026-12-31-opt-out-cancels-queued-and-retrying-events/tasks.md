# Tasks

## 1. Sync Canonical Specifications

- [x] 1.1 Sync `opt-in` delta into `openspec/specs/opt-in/spec.md` (narrative alignment plus the four added requirements and scenarios) and verify with `openspec validate opt-in --type spec --strict`
- [x] 1.2 Sync `session-replay-network-timing`, `flush`, `retry-queue`, `consent-gating`, `feature-flag-called-tracker`, `experiment-exposure`, `logs`, `traces`, and `set-person-properties` deltas/reconciliations into their canonical `openspec/specs/<capability>/spec.md` files and verify no stale non-discarding opt-out notes remain

## 2. Update Acceptance Features

- [x] 2.1 Add/reconcile matching legacy-tagged acceptance scenarios for queue/retry discard, in-flight failure suppression, deduplication reset, browser `cookieless_mode: 'on_reject'`, and replay snapshot discard across `acceptance/public/opt-in.feature`, `acceptance/private/session-replay-network-timing.feature`, `acceptance/private/feature-flag-called-tracker.feature`, and `acceptance/private/experiment-exposure.feature` and verify Gherkin syntax and parity with canonical specs

## 3. Validate & Archive

- [x] 3.1 Run `npx --yes @fission-ai/openspec@1.4.1 validate --specs --strict --no-interactive` (CI baseline) and confirm zero failures across all specs

## Workflow follow-up

- Archive `openspec/changes/opt-out-cancels-queued-and-retrying-events/` to `openspec/changes/archive/2026-12-31-opt-out-cancels-queued-and-retrying-events/` on the same branch so no unarchived change files remain.
- Implement follow-up SDK changes (`posthog-js`, `posthog-flutter`, `posthog-ios`, `posthog-android`, `posthog-js/packages/core`, etc.) and `posthog.com` docs updates in their respective repositories.
