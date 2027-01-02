## 1. Verification

- [x] 1.1 Read the radio-group companion loop in posthog-js `packages/rrweb/rrweb/src/record/observer.ts` and confirm that the directly observed target was already skipped when blocked
- [x] 1.2 Confirm that `session-replay-privacy` and the acceptance features say nothing about companion input records today
- [x] 1.3 Confirm the change is browser-only and that no mobile recorder has an equivalent path

## 2. Spec delta

- [x] 2.1 Add `Browser replay skips blocked radio buttons in group updates` to the `session-replay-privacy` delta with scenarios for the class marker, `blockSelector`, the unblocked companions, and the later pick after unblocking

## 3. Archive

- [x] 3.1 Sync the delta into `openspec/specs/session-replay-privacy/spec.md`, archive the change, and run `openspec validate --specs --strict --no-interactive`
