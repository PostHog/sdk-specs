## Why

PostHog plans to turn on minimal `$feature_flag_called` events by default for new organizations. Five gaps in the minimal-event allowlist in `openspec/specs/feature-flag-called-tracker/spec.md` would make that default lose data or break a privacy setting:

- **GeoIP opt-out.** The allowlist never names `$geoip_disable` as a category. posthog-python and posthog-js keep it, but posthog-ios drops it, so minimal flag calls from an iOS app that disabled GeoIP get GeoIP properties at ingestion. Flutter on iOS and macOS inherits the same behavior.
- **Cookieless mode.** posthog-js keeps `$cookieless_mode` on a minimal event but strips `$raw_user_agent`, `$host`, and `$timezone`. Ingestion sends every event with `$cookieless_mode` through cookieless processing (`nodejs/src/ingestion/common/cookieless/cookieless-manager.ts` in posthog/posthog) and drops the event with a `cookieless_missing_user_agent` ingestion warning when `$raw_user_agent` is missing. A cookieless web app on a team with minimal events loses every flag call for a flag without an experiment. Ingestion also treats an event as cookieless when the `cookieless_mode` capture option is set, so a gate on the `$cookieless_mode` property alone misses events whose cookieless mode is an option.
- **Visitor IP on server SDKs.** Ingestion fills in `$ip` from the capture request only when the event has none. posthog-python, posthog-go, and posthog-node attach the visitor's `$ip` from their web framework integrations, but their minimal allowlists strip it, so ingestion uses the server's IP. Minimal flag calls from a server then get the server's GeoIP location, and in cookieless mode they hash to a different distinct id and session than the visitor's other events.
- **Session device properties.** Sessions v2 (`posthog/models/raw_sessions/sessions_v2.py` in posthog/posthog) stores a session's initial `$browser`, `$browser_version`, `$os`, `$os_version`, `$device_type`, `$viewport_width`, and `$viewport_height` with `argMin` over every event that has a `$session_id`. A missing string property becomes `''`, which `argMin` does not skip. When a minimal flag call is the first event of a session, those session properties are blank.
- **Session entry and end URL.** The same table stores the entry URL and end URL from `$current_url` on a session's first and last events, and stores a missing value as `''`. posthog-js keeps `$current_url`, but the spec does not require it, so a conforming web SDK could strip it and blank those session properties.

An SDK that follows the current spec text strictly reproduces all five problems.

## What Changes

- **Modified requirement** `Minimal event mode for non-experiment flags` gains three allowlist categories, each with the reason it exists:
  - **Ingestion inputs:** `$geoip_disable`, `$ip`, `$cookieless_mode`, `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra`, whenever the full event carries them, whether or not the event is in cookieless mode.
  - **Session-initial device properties (client SDKs only):** `$browser`, `$browser_version`, `$os`, `$os_name`, `$os_version`, `$device_type`, `$viewport_width`, and `$viewport_height`, whenever the full event carries them.
  - **Session entry and end URL (client SDKs only):** `$current_url`, whenever the full event carries it.
- A server SDK strips `$current_url` and the device properties, except the ones the platform/runtime category already keeps.
- Adds eight scenarios: the GeoIP opt-out, the cookieless inputs with the `$cookieless_mode` marker, the ingestion inputs without it, the ingestion inputs with cookieless mode set as a server option, the browser device properties, the mobile OS and device properties, the current URL on a client, and the request URL and browser properties stripped on a server.
- Adds a note on how a harness binds the step "the SDK attaches these properties to every event".
- Every existing category and scenario is unchanged.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `feature-flag-called-tracker`: the "Minimal event mode for non-experiment flags" requirement gains three allowlist categories and eight scenarios.

## Impact

- `openspec/specs/feature-flag-called-tracker/spec.md` is updated through this change's delta.
- SDKs that need a change to conform:
  - **posthog-ios:** add `$geoip_disable` and `$device_type` to the minimal allowlist (`PostHog/PostHogSDK.swift` on main). Flutter on iOS and macOS picks up the fix through the native SDK.
  - **posthog-js (browser):** keep `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra` whether or not cookieless mode is on, and keep the device properties (`MINIMAL_FLAG_CALLED_EVENT_PROPERTIES` in `packages/core/src/featureFlagUtils.ts` lists none of them today).
  - **posthog-android:** keep `$os_name`, `$os_version`, and `$device_type`.
  - **posthog-react-native:** keep `$os_name`, `$os_version`, and `$device_type`. It uses the shared `MINIMAL_FLAG_CALLED_EVENT_PROPERTIES`, which lists none of them.
  - **posthog-python and posthog-go:** keep `$ip` and any cookieless input they attach.
  - **posthog-node:** keep `$ip` and any cookieless input it attaches, and strip `$current_url` and the session-initial device properties other than its platform/runtime ones. It shares `MINIMAL_FLAG_CALLED_EVENT_PROPERTIES` with posthog-js and posthog-react-native, so it needs its own server list. Node users with minimal events on stop seeing `$current_url` on minimal flag calls.
- posthog-python, posthog-node, posthog-go, posthog-rs, and posthog-dotnet already keep `$geoip_disable`.
- No acceptance-harness changes. `acceptance/private/feature-flag-called-tracker.feature` already has a "Minimal-event mode" section with the two config version 2 minimal scenarios. The new scenarios stay in this spec until a harness binds the step "the SDK attaches these properties to every event".
