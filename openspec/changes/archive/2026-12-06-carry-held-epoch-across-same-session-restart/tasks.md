## 1. Verification

- [x] 1.1 Read posthog-js [#6049](https://github.com/PostHog/posthog-js/pull/6049) (`41c7a37c0`):
  `_clearOrCarryHeldBuffer`, `_adoptHeldBufferCarriedAcrossStop`, `_canReuseHeldData`,
  `discardHeldDataOnStop`, and the covering tests in
  `packages/browser/src/__tests__/extensions/replay/`
- [x] 1.2 Confirm `session-replay-ingestion-controls` and `stop-session-recording` say nothing
  today about a held epoch's data at an explicit stop

## 2. Spec delta

- [x] 2.1 Add the "A held epoch survives an explicit stop and restart in the same session"
  requirement to `session-replay-ingestion-controls`
- [x] 2.2 Write the narrative alignment for `stop-session-recording`

## 3. Archive

- [x] 3.1 Sync the deltas into `openspec/specs/` and archive the change
