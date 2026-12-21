## Why

PostHog's event store drops a fixed set of top-level properties when it writes an event, so a query never sees them. SDKs still build and send several of them on every event or on every `$feature_flag_called` event. The largest is `$feature_flag_payloads`, which posthog-js puts on every browser event and which holds the payload of every cached flag. The others add less, but every one of them costs request bytes, client CPU and ingestion work for a value that PostHog discards.

The spec still requires some of these properties. Capture stamps `$active_feature_flags` from the flag cache, a flags snapshot or `send_feature_flags`. Bootstrap reporting puts `$feature_flag_bootstrapped_payload` on `$feature_flag_called`. Experiment exposure allows `$feature_flag_payload`.

## What Changes

- **New requirement in `capture`: Events omit the properties PostHog does not store.** The SDK SHALL NOT add `$active_feature_flags`, `$feature_flag_payloads`, `$feature_flag_payload`, `$feature_flag_bootstrapped_payload`, `$feature_flag_original_payload`, `$surveys_activated`, `$product_tours_activated`, `ph_product_tours` or `$product_tours_enabled_server_side` to any event it builds. The SDK may keep the values in memory or storage for its own use. `$feature/<key>` stays on events. A value the caller supplies under one of these names is sent unchanged, except on a minimized `$feature_flag_called` event, whose allowlist strips it. No configuration option puts the properties back.
- **Modified `capture`: Server SDKs build every event in one layer order.** The SDK's own fill layer adds `$feature/<key>` from a flags snapshot or `send_feature_flags`, and no longer `$active_feature_flags`.
- **Removed `capture`: Empty variant is not an active feature flag.** With no `$active_feature_flags`, the rule has nothing to govern. The new requirement's client scenario keeps the check that `$feature/<key>` carries `""`.
- **Modified `evaluate-flags`: Reuse snapshot for capture enrichment.** Capture attaches `$feature/<key>` from the snapshot and not `$active_feature_flags`.
- **Modified `experiment-exposure`: Experiment exposure properties.** `$feature_flag_payload` moves from the MAY list to the SHALL NOT list.
- **Modified `bootstrap`: Bootstrapped flag reporting on `$feature_flag_called`.** The event keeps `$feature_flag_bootstrapped_response` and `$used_bootstrap_value` and no longer carries the bootstrapped payload.
- **Hand edits at apply time** in `capture/spec.md`, which a delta cannot reach: the server enrichment step in **Behavior** and the feature-flag line in **Interactions** stop naming `$active_feature_flags`, and **State & lifecycle** describes survey and tour activation as persisted state rather than super properties.
- **Acceptance:** `acceptance/public/capture.feature` replaces the empty-variant scenario with the new client scenario. `acceptance/public/evaluate-flags.feature` checks that the snapshot capture has no `$active_feature_flags`.

Out of scope:

- `$ai_input`, `$ai_output`, `$ai_output_choices`, `$ai_input_state`, `$ai_output_state` and `$ai_tools`. The main event store drops them too, but PostHog stores them with AI events, so SDKs keep sending them.
- `$transformations_succeeded`, `$transformations_skipped` and `$unparseable_properties`. PostHog's pipeline adds them, not SDKs.
- Properties that the event store moves to short-term storage, such as `$set` and `$feature_flag_request_id`. PostHog still stores them.
- `feature-flag-called-tracker`. Its full-event and minimal-event rules name none of the dropped properties, so it needs no delta. The new requirement covers minimized events.
- `migration/yaml-parity-v1`. Its scenarios read `feature_flag_payloads` from the `/flags` response and do not assert event properties.

## Rollout

SDK releases that stop sending these properties ship only after every PostHog project stores its events in the event store that drops them. Until then, a project whose events go to the older store can still query the properties. The rule has no per-project switch and no opt-out.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `capture`: one added, one modified and one removed requirement.
- `evaluate-flags`: one modified requirement.
- `experiment-exposure`: one modified requirement.
- `bootstrap`: one modified requirement.

## Impact

Each SDK below adds at least one of the properties today. Evidence is at each repo's `origin/main`.

- **posthog-js browser** (`4d7ccd3be`; browser-next shares `browser-common`):
  - `$active_feature_flags` and `$feature_flag_payloads` on every event (`_rebuildEventProperties`, `packages/browser-common/src/feature-flags.ts:769-796`).
  - `$feature_flag_payload`, `$feature_flag_bootstrapped_payload` and `$feature_flag_original_payload` on `$feature_flag_called` (`feature-flags.ts:1716`, `:1720`, `:1752`).
  - `$surveys_activated`, which the persistence policy exposes on events (`packages/browser/src/persistence-key-policy.ts:163`; set at `packages/browser-common/src/survey-event-receiver.ts:106`).
  - The three product tour keys are already `hidden` in the persistence policy (`persistence-key-policy.ts:133`, `:166-167`), so they need no change.
- **posthog-js core, used by posthog-react-native and posthog-web** (`4d7ccd3be`): `$active_feature_flags` (`packages/core/src/posthog-core.ts:258`) and `$feature_flag_bootstrapped_payload` (`:1197`).
- **posthog-node** (`4d7ccd3be`): `$active_feature_flags` (`packages/node/src/client.ts:417`, `packages/node/src/feature-flag-evaluations.ts:299`).
- **posthog-python** (`3609ae363`): `$active_feature_flags` (`posthog/client.py:2637`, `posthog/feature_flag_evaluations.py:330`) and `$feature_flag_payload` (`posthog/client.py:5530`, `posthog/feature_flag_evaluations.py:448`).
- **posthog-go** (`5d1bb0752`): `$active_feature_flags` (`posthog.go:878`, `feature_flag_evaluations.go:275`) and `$feature_flag_payload` (`feature_flag_evaluations.go:343`).
- **posthog-ruby** (`e209e8a25`): `$active_feature_flags` (`lib/posthog/field_parser.rb:167`, `lib/posthog/feature_flag_evaluations.rb:169`) and `$feature_flag_payload` (`lib/posthog/feature_flag_evaluations.rb:203`).
- **posthog-elixir** (`6222f005c`): `$active_feature_flags` (`lib/posthog/feature_flags/evaluations.ex:340`) and `$feature_flag_payload` (`lib/posthog/feature_flags.ex:1488`).
- **posthog-php** (`38e37fa0f`): `$active_feature_flags` (`lib/Client.php:631`, `lib/FeatureFlagEvaluations.php:183`).
- **posthog-dotnet** (`f69acdb32`): `$active_feature_flags` (`src/PostHog/PostHogClient.cs:837`).
- **posthog-rs** (`150f66700`): `$active_feature_flags` (`src/client/stateful/producer.rs:345`, `src/feature_flag_evaluations.rs:354`), `$feature_flag_payload` (`src/feature_flag_evaluations.rs:463`) and `$feature_flag_bootstrapped_payload` (`src/client/stateful/flag_report.rs:185`).
- **posthog-android** (`f7c80566f`): `$active_feature_flags` (`posthog/src/main/java/com/posthog/PostHog.kt:934`, `posthog/src/main/java/com/posthog/PostHogStateless.kt:199`) and `$feature_flag_bootstrapped_payload` (`PostHog.kt:2874`).
- **posthog-java server SDK** (`posthog-server` in the posthog-android repo, `f7c80566f`): `$active_feature_flags` (`posthog-server/src/main/java/com/posthog/server/PostHog.kt:665`).
- **posthog-ios** (`b31b041e2`): `$active_feature_flags` (`PostHog/PostHogSDK.swift:656`) and `$feature_flag_bootstrapped_payload` (`:3710`).
- **posthog-flutter** (`992b73d6b`): the Dart core on Windows and Linux adds `$active_feature_flags` (`posthog_flutter/lib/src/core/posthog_core.dart:151`) and `$feature_flag_bootstrapped_payload` (`:1146`). iOS, macOS and Android events follow posthog-ios and posthog-android. Web follows posthog-js.
- **posthog-kmp**: wraps posthog-android, posthog-ios and posthog-js, so its events follow those SDKs. Its `MIGRATION.md` documents `$active_feature_flags`, which may need a doc update.
- The legacy posthog-java repository and posthog-unity add none of these properties.

No new public API. No new properties. Events lose properties that PostHog does not store, and payload getters and flag reads behave as before.
