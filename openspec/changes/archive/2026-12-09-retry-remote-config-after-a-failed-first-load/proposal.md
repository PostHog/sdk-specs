## Why

`remote-config` says that a fetch failure is "logged and treated as recoverable" and that the SDK may keep running from a cached value, but it says nothing about what happens when the *first* load of a process fails and nothing is cached. On a mobile first launch that is the only request that carries the session replay, surveys and error tracking settings, so a single failure left those features off for the rest of the process.

posthog-android ([PostHog/posthog-android#1041](https://github.com/PostHog/posthog-android/pull/1041), fixing [PostHog/posthog-android#1037](https://github.com/PostHog/posthog-android/issues/1037)) and posthog-ios ([PostHog/posthog-ios#1174](https://github.com/PostHog/posthog-ios/pull/1174)) now request project configuration again, on the same terms, until one request succeeds. The Android change records the missing contract as a follow-up: "A cross-SDK spec for remote-config retry in sdk-specs; no spec covers it today." This change writes it down, so the next SDK that adds the retry has one behavior to copy rather than two implementations to read.

## What Changes

- `remote-config` gains **Retry the first project configuration load until it succeeds**:
  - Until one project configuration request has succeeded since process start, a client SDK that observes app lifecycle and network reachability requests it again when the network becomes reachable and when the app becomes active (foreground).
  - At most one request per such event, only after an attempt has failed, never while one is in flight, and not while the platform reports no connectivity. No timer and no backoff: a 30s minimum gap was tried on Android and dropped because a foreground retry made while still offline consumed the window and lost the network-back retry.
  - A retry runs the same config-then-flags path as the first load, so remote-config and feature-flag listeners are notified for every attempt, including the error state of a failed one that `on-feature-flags` already requires.
  - The "a configuration has succeeded" marker is process-scoped: retries stop after the first success, and clearing user-scoped state does not revive them.
  - A failed attempt is not a loaded configuration for consumers that tell the first applied configuration from a later one. Session replay gated by a linked flag treats a configuration as a later one only once flags have loaded after a live configuration was applied, so a succeeding retry does not read a not-yet-loaded flag as a mid-session disable and stop recording.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `remote-config`: **Retry the first project configuration load until it succeeds** (added).

## Impact

- One spec. No SDK code changes in this repository.
- posthog-android 3.x and posthog-ios 3.x ship the behavior; hybrid SDKs over them (Flutter, React Native) inherit it without their own code. Browser SDKs are out of scope: they take project configuration from the token-specific loader and have no reachability or app-active signal of this shape. Server SDKs are out of scope.
- Deliberately left out, because both SDKs left it out and agreed it should land in both or neither: not retrying after a status the same run cannot recover from (401, 403, 404).
