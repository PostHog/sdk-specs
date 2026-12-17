## Why

Sessions and session replay treat only platform input — clicks, key presses, scrolls, touches — as user activity. An app the visitor drives without that input, a voice agent being the obvious case, looks idle: the recording goes idle and drops what the app renders, and the session rotates mid-use. The workarounds teams reach for (synthetic clicks, a hidden media element) pollute click, heatmap and rage-click data.

posthog-js now lets the host application report that activity directly. No spec covers the API, its guards, or what an application-reported signal means for the interaction hold, and the SDK PR flags the second gap itself.

## Source change

- posthog-js [#6100](https://github.com/PostHog/posthog-js/pull/6100) (merged 2026-12-16, `1bbc80ea3101edfc99490a164acd7a7a37a3561d`) adds `posthog.markUserActivity(reason?)` to the browser SDK and `@posthog/types`. An accepted call refreshes the session before anything else, then adds a `$user_activity` custom replay event that the recorder counts as an interaction, so it wakes an idle recording and releases a held epoch. Calls are ignored on a hidden page, while capturing is off, in cookieless mode, and less than a second apart; a `reason` is kept only when it matches a short label shape (at most 64 characters of letters, digits, `_`, `.`, `-`). The PR notes the divergence: the "Interaction hold" requirement lists interaction, an event trigger and an override as the release reasons, and app-marked activity is a new one.

## What Changes

- A new capability, `mark-user-activity`: the optional public client API, that an accepted mark counts as confirmed user activity for the session, the visibility / capture / identity / throttle guards, the label-shaped `reason` and the rule that it never carries user content, and what an accepted mark does to an active recording (a `$user_activity` marker treated as an interaction, waking an idle recorder with a fresh full snapshot). A mark never starts a recording that replay gating has refused, and never produces autocapture, heatmap or rage-click data.
- `session-replay-ingestion-controls`: an accepted activity mark joins the release reasons for the interaction hold, with the rule that an ignored mark — in particular one made on a hidden surface — does not release it.

No breaking change. SDKs that expose no such API are unaffected; the capability is optional.

## Capabilities

### New Capabilities

- `mark-user-activity`: the activity-mark public API, its guards, its `reason` argument, and its effect on the session and an active recording.

### Modified Capabilities

- `session-replay-ingestion-controls`: an accepted activity mark releases a held recording epoch.

## Impact

- Specs only. No acceptance feature file is added: the interaction-hold scenarios are not in `acceptance/private/session-replay-ingestion-controls.feature` today, and the new capability has no harness bindings for page visibility or an activity mark.
- Reference implementation: posthog-js (browser) only. No compliance matrix is re-scored here; the other client SDKs have no equivalent API and the capability is optional, so they are neither compliant nor in violation.

## Uncertain / needs review

- **The API is one SDK old.** The shape is agreed in the posthog-js PR by a maintainer, but mobile SDKs have the same problem (voice apps there also go idle) and may want a different name or a duration-style argument. The spec states the browser shape as canonical and marks the capability optional; if mobile lands something different, the canonical signature needs revisiting.
- **The constants are taken from the implementation**, not from an agreed cross-SDK rule: the one-second throttle, the 64-character label shape, and the ~5-second window after a mark during which ingestion counts active time. The spec states the first two normatively and leaves the active-time window to ingestion. Loosening them to SDK-defined values is reasonable if another SDK needs different numbers.
- The cookieless guard is written as "no persisted identity (cookieless-style modes)", generalising a browser-specific reason (a session check there could write a stale identity back to a cookie). Low confidence that this generalises; worth tightening to a browser note if it does not.

Opened by the SDK spec drift loop.
