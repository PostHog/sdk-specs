## 1. Verification

- [x] 1.1 Read the Android caps and release path in `PostHogReplayNetworkCaptureProcessor.kt`
- [x] 1.2 Read the iOS caps and reservation release in `PostHogReplayNetworkLifecycle.swift`
- [x] 1.3 Check `posthog-flutter`'s `network_capture_queue.dart` for the same caps and record the divergence
- [ ] 1.4 Confirm with a replay owner that the later byte release is the contract for every mobile SDK, not an Android/iOS implementation detail

## 2. Spec delta

- [x] 2.1 Copy `Mobile replay network masking callback` into the delta and change the pending-bound paragraph and its scenarios
- [x] 2.2 Update the matching summary bullet under "Concurrency & ordering guarantees" in the canonical spec (prose outside any requirement, so it is not part of the delta)

## 3. Archive

- [x] 3.1 Sync the delta into `openspec/specs/session-replay-privacy/spec.md` and archive the change
- [ ] 3.2 Run `openspec validate --specs --strict --no-interactive` (the CLI is not available in this environment)
