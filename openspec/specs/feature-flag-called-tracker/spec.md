# Feature Flag Called Tracker Specification

## Purpose

`feature-flag-called-tracker` is the internal deduplication component that suppresses duplicate `$feature_flag_called` events for the same flag evaluation outcome.

Its job is to prevent analytics noise when application code repeatedly reads the same flag without the underlying flag value changing.

## Applicability

`both` — audited client and server SDKs use an internal tracker/cache to dedupe `$feature_flag_called` events, though the dedupe key and eviction policy differ.

## Public signature(s)

No direct public API.

Canonical internal operations look like:

```ts
shouldTrack(distinctId?, flagKey, value, groups?): boolean
markSeen(distinctId?, flagKey, value, groups?): void
reset(): void
```

In some SDKs, `shouldTrack` and `markSeen` are combined into one atomic "add if unseen" operation.

## Behavior

1. **Build a dedupe key from the flag access.** Common inputs are:
   - feature flag key
   - evaluated response/value (`true`, `false`, variant string, or `null`/`undefined`)
   - in many server/mobile SDKs, `distinct_id` as well
   - when provided to server-side evaluation, group context (`groups`, such as group type/key pairs) as well
   Group context SHOULD be normalized as a semantic mapping, for example sorted stringified `(group_type, group_key)` pairs, so incidental map/dictionary insertion order does not create a different dedupe key.
   For a config version 2 result, the key also includes the config version, reason code, rule ID, rule type and variant key, as sent on the event (see "Config version 2 dedupe key"). `$experiment_exposure` is deduped in its own namespace, not by this tracker (see `experiment-exposure`).
2. **Check whether this combination was already reported.**
3. **Suppress duplicate tracking events.** If the same combination has already been seen, do not emit another `$feature_flag_called` event.
4. **Allow new tracking when the response or evaluation context changes.** If a flag's value changes for the same key, or if a server-side call evaluates the same flag/value for a different `distinct_id` or group context, allow a new `$feature_flag_called` event.
5. **Reset on flag change and lifecycle boundaries.** When feature flag state changes, caches are reset, identity is reset, or the SDK is closed/shut down, clear the dedupe tracker so post-reset/reloaded SDK state can emit fresh tracking events and shutdown state cannot leak across SDK lifetimes. On client-side flag reloads, SDKs MAY retain the tracker if they can reliably compare the complete relevant flag state before and after reload (including flag keys, values, payloads, and other cached flag metadata used by accessors) and determine it is unchanged; otherwise, they SHOULD clear the tracker after reload.
6. **Expose tracking controls unevenly at the wrapper layer when applicable.** For example, Flutter 5.x takes an optional per-call `sendFeatureFlagEvent` on `getFeatureFlag(...)` and `isFeatureEnabled(...)`, and `sendEvent` (default `true`) on `getFeatureFlagResult(...)`; Flutter 6.0 (unreleased) takes the optional `sendFeatureFlagEvent` on all three. When the caller omits it, the read follows `PostHogConfig.sendFeatureFlagEvent` on iOS, Android and desktop rather than forcing tracking on. On web, Flutter currently leaves the option unset and posthog-js applies its own default, a known gap against the client-level default requirement. `getFeatureFlagPayload(...)` emits no tracking event and takes no flag; Flutter 6.0 removes it.
7. **Cap memory usage where needed.** Larger-scale implementations evict old entries using bounded maps or LRU-style caches. When a bounded tracker reaches its capacity, it SHOULD evict the oldest or least-recently-used entries incrementally. Capacity pressure SHOULD NOT clear the entire tracker, because doing so can flood analytics with duplicate `$feature_flag_called` events. Full tracker clears are reserved for explicit lifecycle/context boundaries such as observed flag-state change/cache reset, identity reset, or SDK close/shutdown.

## State & lifecycle

### State read

- in-memory map/LRU cache of previously-reported flag/value/context combinations

### State written

- newly seen dedupe entries
- tracker reset/eviction state

### Lifecycle behavior

- The tracker starts empty when the SDK initializes.
- Each flag access that would emit `$feature_flag_called` consults the tracker first.
- Flag reloads reset the tracker when the SDK cannot reliably determine whether relevant flag state changed, or when it detects a change in flag keys, values, payloads, or other cached flag metadata used by accessors.
- Client SDKs MAY keep tracker state across a flag reload when they can reliably compare the complete relevant flag state and determine it is unchanged.
- Capacity-based eviction SHOULD remove only selected old/LRU entries instead of clearing the entire tracker.
- SDKs that support identity reset flows MUST clear the tracker because the relevant flag-evaluation context changed.
- SDK close/shutdown flows MUST clear the tracker so in-memory dedupe state does not outlive the SDK instance.
- Wrapper SDKs may not own a separate tracker at all. Flutter inherits tracker lifecycle from the underlying native/browser SDKs on iOS, macOS, Android and web; on Windows and Linux its pure-Dart client owns the tracker.

## Error handling

- Tracker operations should not throw in normal operation.
- Missing or uninitialized tracker state should be treated as "nothing seen yet".
- If value serialization/comparison is imperfect, the failure mode should be extra tracking or under-tracking, not application crashes.

## Concurrency & ordering guarantees

- Lookups and updates are synchronized or serialized by the SDK's runtime model.
- Atomic "check and add" behavior is preferred so concurrent accesses do not double-emit the same `$feature_flag_called` event.
- Reset operations take effect immediately for subsequent flag accesses.

## Interactions

- **`get-feature-flag` / `is-feature-enabled` / `get-feature-flag-result`** — all commonly use this tracker before capturing `$feature_flag_called`.
- **`get-feature-flag-payload`** — some SDKs route payload lookups through the same tracking/dedupe machinery, while others suppress tracking or expose only a compatibility wrapper.
- **feature-flag cache reloads** — reset the tracker when relevant flag state may have changed. SDKs MAY avoid clearing on reload when they can reliably compare the complete relevant cached flag state, including values and payloads, and determine it is unchanged.
- **identity resets / context changes** — clear the tracker because subsequent evaluations use a new user context.
- **server-side group context** — where groups are provided for feature-flag evaluation, the group type/key mapping is part of the dedupe context so the same user, flag, and value can be tracked separately for different group evaluations. Equivalent group mappings should dedupe even if represented in a different map/dictionary order.
- **SDK close / shutdown** — clears the tracker as part of teardown so dedupe state does not leak across SDK lifetimes.
- **`experiment-exposure`** — a tracked read of a config version 2 experiment split also emits `$experiment_exposure`. That event has its own bounded dedupe namespace, which identity reset and shutdown clear but a flags reload does not. The two events dedupe independently.

## Requirements

### Requirement: Canonical feature-flag-called-tracker behavior

The SDK SHALL implement the canonical `feature-flag-called-tracker` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Tracker emits the first flag-called event for a value (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** one event named "$feature_flag_called" should be enqueued
- **AND** the enqueued event properties should include:
  | property     | value   |
  | $feature_flag | beta-ui |
  | $feature_flag_response | true |

#### Scenario: Tracker suppresses duplicate events for the same flag value (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag "beta-ui" is called
- **AND** get feature flag "beta-ui" is called again
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "beta-ui"

#### Scenario: Tracker emits again when the flag value changes (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag "beta-ui" is called
- **AND** cached feature flag "beta-ui" changes to "false"
- **AND** get feature flag "beta-ui" is called
- **THEN** two "$feature_flag_called" events should be enqueued for flag "beta-ui"

#### Scenario: Tracker suppresses duplicates for the same server group context (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** local feature flag definitions include a group flag "company-beta" returning true for group type "company"
- **WHEN** get feature flag "company-beta" is called for distinct id "user-123" with groups:
  | type    | key         |
  | company | company-123 |
  | team    | team-1      |
- **AND** get feature flag "company-beta" is called for distinct id "user-123" with groups:
  | type    | key         |
  | team    | team-1      |
  | company | company-123 |
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "company-beta"

#### Scenario: Tracker emits again when server group context changes (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** local feature flag definitions include a group flag "company-beta" returning true for group type "company"
- **WHEN** get feature flag "company-beta" is called for distinct id "user-123" with groups:
  | type    | key         |
  | company | company-123 |
- **AND** get feature flag "company-beta" is called for distinct id "user-123" with groups:
  | type    | key         |
  | company | company-456 |
- **THEN** two "$feature_flag_called" events should be enqueued for flag "company-beta"

#### Scenario: Tracker clears on identity reset (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag "beta-ui" is called
- **AND** reset is called
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** get feature flag "beta-ui" is called
- **THEN** two "$feature_flag_called" events should be enqueued for flag "beta-ui"

#### Scenario: Tracker clears on SDK shutdown (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag "beta-ui" is called
- **AND** shutdown is called
- **THEN** feature flag called tracker state should be empty

### Requirement: A missing flag reports no value

The SDK SHALL report the absence of a value when a read emits `$feature_flag_called` for a flag it
has no record of — no flag with that key in the loaded or cached flags, flags not loaded yet, or a
failed flags request. `$feature_flag_response` SHALL either be absent from the
event's properties or be JSON `null`. The two read the same downstream, and which one an SDK sends
follows from how its serializer treats a null-valued property (see `capture`, "Capture drops
null-valued object properties"), so this spec names no winner between them.

`$feature_flag_response` SHALL NOT be the empty string for a missing flag. The empty string is the
legacy rendering of a flag whose value is an empty variant key, which reads as disabled (see
`get-feature-flag-result`), so sending it for a missing flag makes the two cases indistinguishable
in flag analytics.

Allowed variation: an SDK whose enabled check resolves a missing flag to `false` by construction
(see `is-feature-enabled`, "Allowed variation for the no-default call") MAY report `false` from
that read path, since the event records the value the read resolved. `absent`, `null` and `false`
are the values the shared harness accepts for a missing-flag exposure; `""` is not one of them.

This requirement is about the event property only. What a read *returns* for a missing flag,
including a caller-supplied default, is specified by `get-feature-flag` and `is-feature-enabled`
and does not change here.

#### Scenario: A missing flag reports no value (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag "missing-flag" is called
- **THEN** one event named "$feature_flag_called" should be enqueued
- **AND** the enqueued event properties should include:
  | property      | value        |
  | $feature_flag | missing-flag |
- **AND** the enqueued event's `$feature_flag_response` is absent or `null`
- **AND** it is not the empty string

#### Scenario: An empty variant key still renders as the empty string (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | ""    |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** one event named "$feature_flag_called" should be enqueued
- **AND** the enqueued event properties should include:
  | property      | value   |
  | $feature_flag | beta-ui |
- **AND** `$feature_flag_response` is present and is the empty string, which is what distinguishes
  this read from a missing flag

### Requirement: Minimal event mode for non-experiment flags

The SDK SHALL support a server-controlled "minimal event" mode that reduces `$feature_flag_called` event properties to a fixed allowlist, plus the team's keep list, instead of the full enriched properties dict, when both of the following hold:

- **The server has enabled the gate for the team.** The remote `/flags` response (API `v=2` and later) reports the gate in `minimalFlagCalledEvents` and `minimalFlagCalledEventsKeep`. The local-evaluation flag-definitions payload used by SDKs that support local evaluation reports it in `minimal_flag_called_events` and `minimal_flag_called_events_keep`. "Per-team keep list for minimal flag-called events" defines which values turn the gate on. When neither field turns it on, the gate is off.
- **The evaluated flag's server-reported experiment linkage is exactly `false`.** Flags report `has_experiment` as part of their evaluation metadata. If `has_experiment` is `true` (flag linked to an experiment), or unknown/missing (legacy response shape, stale cache, older server), the SDK MUST NOT minimize — it sends the full event. Only an explicit `false` triggers minimization.

When gated on, the event's properties SHALL be reduced to an allowlist covering, at minimum, these categories:

- **Flag identity and outcome** — the flag key, its resolved value, and the experiment-linkage flag itself (e.g. `$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`).
- **Evaluation debug scalars** the server/SDK already attaches (e.g. `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`). A config version 2 event has no `$feature_flag_reason`; its `$feature_flag_reason_code` takes that place.
- **Group and person-processing context** needed for correct downstream handling (e.g. `$groups`, `$process_person_profile`).
- **Session/SDK linkage** (e.g. `$session_id`, `$lib`, `$lib_version`) and, on server SDKs, the server marker (e.g. `$is_server`).
- **Static, low-cardinality platform/runtime identity properties** the SDK already attaches to every event, kept for platform/runtime breakdowns on flag-call debugging (e.g. `$os`/`$python_version` on posthog-python; the equivalent OS/runtime identity fields on other SDKs).
- **Session-attribution properties** — `$referring_domain` and the canonical campaign/click-id params the SDK already registers as super properties (e.g. `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`, `utm_term`, `gad_source`, `mc_cid`, and click-id params such as `gclid`/`fbclid`). Web-analytics session-initial attribution (UTM values, channel type) is read from the **first event in a session**, and a minimized event can be that first event; stripping these would silently null out the whole session's attribution. Full `$referrer` remains excluded — only `$referring_domain` and the bare campaign-param keys survive minimization.
- **Config version 2 attribution** — on a config version 2 event only, `$feature_flag_config_version`, `$feature_flag_reason_code`, `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`, whenever the event carries them (see "Config version 2 attribution on `$feature_flag_called`"). A minimized config version 1 event keeps the allowlist it has today and strips these names like any other property, even when a super property or caller property uses one of them. A config version 2 flag can report `has_experiment` as `false` while one of its experiment rules assigns a variant, because no experiment links to that rule yet, so a minimized event can be the only flag-called record of the rule and the variant. Ingestion also relies on `$feature_flag_config_version` to tell these events apart from config version 1 events.
- **Ingestion inputs:** `$geoip_disable`, `$ip`, `$cookieless_mode`, `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra`, each whenever the full event carries it, whether or not the event is in cookieless mode. Ingestion reads `$geoip_disable` on each event to decide whether to add GeoIP properties, so stripping it would turn GeoIP enrichment back on for flag calls from an app that disabled GeoIP. Ingestion fills in `$ip` from the capture request only when the event has none. A server SDK sends from the app's server, so stripping a visitor `$ip` that a server SDK attached would give the flag call the server's GeoIP location. Ingestion treats an event as cookieless when the `$cookieless_mode` property or the `cookieless_mode` capture option has a truthy value. It hashes `$ip`, `$raw_user_agent`, `$host`, `$timezone`, and `$cookieless_extra` to derive the event's distinct id and session id. It drops a cookieless event that is missing `$raw_user_agent`, `$ip`, or `$host`, and without `$timezone` or `$cookieless_extra` the flag call can get a different distinct id and session than the user's other events. The SDK keeps these properties without checking for cookieless mode, because cookieless mode can come from the `$cookieless_mode` property, from the `cookieless_mode` option at any layer, or from a `before_send` hook that runs after the allowlist.
- **Session-initial device properties (client SDKs only):** `$browser`, `$browser_version`, `$os`, `$os_name`, `$os_version`, `$device_type`, `$viewport_width`, and `$viewport_height`, each whenever the full event carries it. Ingestion copies `$os_name` into `$os` when the event has no `$os`, so an SDK that reports the OS as `$os_name` keeps `$os_name`. Sessions v2, the default sessions table, stores a session's initial browser, browser version, OS, OS version, device type, and viewport size from the **first event in the session**, and a minimized event can be that first event. Sessions v2 stores a missing property as an empty string (or `0` for the viewport size) rather than skipping the event, so stripping these would blank those session properties for the whole session. Sessions v3 stores a missing value as null, but these categories stay because sessions v2 is the default.
- **Session entry and end URL (client SDKs only):** `$current_url`, whenever the full event carries it. Sessions v2 reads the entry URL from the first event in the session and the end URL from the last, so stripping it blanks them the same way as the device properties above. Sessions v3 takes entry and end URLs from `$pageview` and `$screen` events first.

A server SDK SHALL strip `$current_url` and the session-initial device properties, except the ones the platform/runtime category keeps (such as `$os` and `$os_version`). That exception covers only values that describe the server's own host and runtime, not values taken from the request it is handling. On a server, `$current_url` is the URL of the backend request, which can be an API endpoint, so keeping it could make that endpoint a session's end URL.

Everything else — including super properties, custom event properties passed by the caller, and other enriched context tags — SHALL be stripped from a minimized event. The team's keep list overrides every stripping rule in this requirement (see "Per-team keep list for minimal flag-called events").

> Note (non-normative): the exact property allowlist is stated here at the category level, not as one fixed literal list, because SDKs differ in exactly which static platform fields they attach. posthog-python's allowlist (`$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`, `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`, `$groups`, `$process_person_profile`, `$session_id`, `$lib`, `$lib_version`, `$is_server`, `$geoip_disable`, `$os`, `$os_version`, `$os_distro`, `$python_runtime`, `$python_version`) is the reference implementation other SDKs describe mirroring. For config version 2 events only, every SDK's allowlist also includes the config version 2 attribution properties listed above; config version 1 events use the allowlist above unchanged. `$feature_flag_reason` stays on the allowlist for config version 1 events; config version 2 events never carry it.

> Note (non-normative): posthog-python's list does not yet include `$ip` or the cookieless inputs, so an SDK that mirrors it still has to add every ingestion input listed above.

> Note (non-normative): the scenario step "the SDK attaches these properties to every event" means the SDK adds the values itself, as it does for its own platform, device, and request context. A harness binds it by setting the values where the SDK collects them, such as a stubbed device or request context, and not with `register()`. A harness binds only the rows its SDK collects and asserts only those rows.

> Note (non-normative): the scenario step "the server reports the minimal-event gate as enabled" means `minimalFlagCalledEvents: true` on the `/flags` response, or `minimal_flag_called_events: true` on the definitions payload, with no keep list. The step "the server reports the minimal-event gate with ..." names the exact gate fields instead. For both steps, the harness sets the gate fields together with the cached flags, so the gate and the list come from one source. The step "the flags response carries ..." sets the mock server's next `/flags` response, which the SDK reads only when a later step loads flags.

If the gate is off, the `has_experiment` signal is missing/unknown, or the flag is linked to an experiment, the SDK SHALL send the full, unminimized event unchanged — minimization fails safe to "send everything" rather than risk silently dropping properties a consumer depends on.

The gate SHALL persist alongside cached flag/local-evaluation definition state (including through external/shared `flag_definition_cache`-style provider round-trips) so it survives polls, `304 Not Modified` responses, and cache reloads without requiring a fresh network round trip to re-learn it. The keep list persists with the gate under the same rules.

#### Scenario: Full event when the server does not report the gate (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" has no reported `has_experiment` and the server reports no minimal-event gate
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: Full event when the flag's experiment linkage is unknown (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" has no reported `has_experiment` value
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: Full event when the flag is linked to an experiment (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key           | value |
  | experiment-ui | true  |
- **AND** the flag "experiment-ui" reports `has_experiment` as true
- **WHEN** get feature flag "experiment-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: Minimal event when gated on and the flag has no experiment (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property     | value   |
  | $feature_flag | beta-ui |
  | $feature_flag_response | true |
  | $feature_flag_has_experiment | false |
- **AND** the enqueued event properties should not include "team"

#### Scenario: Minimal event preserves session-attribution properties but not the full referrer (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "$referring_domain" with value "google.com" is registered
- **AND** a super property "utm_source" with value "google" is registered
- **AND** a super property "$referrer" with value "https://google.com/search?q=posthog" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property           | value      |
  | $referring_domain  | google.com |
  | utm_source         | google     |
- **AND** the enqueued event properties should not include "$referrer"

#### Scenario: Minimal event keeps the GeoIP opt-out the SDK attaches (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property       | value |
  | $geoip_disable | true  |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property       | value |
  | $geoip_disable | true  |

#### Scenario: Minimal event keeps the cookieless inputs in cookieless mode (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property         | value                                       |
  | $cookieless_mode | true                                        |
  | $raw_user_agent  | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host            | app.example.com                             |
  | $timezone        | Europe/London                               |
- **AND** a super property "$cookieless_extra" with value "tenant-42" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property          | value                                       |
  | $cookieless_mode  | true                                        |
  | $raw_user_agent   | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host             | app.example.com                             |
  | $timezone         | Europe/London                               |
  | $cookieless_extra | tenant-42                                   |

#### Scenario: Minimal event keeps the ingestion inputs outside cookieless mode (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |

#### Scenario: Minimal event keeps the ingestion inputs when cookieless mode is an option (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK-level default options carry "cookieless_mode" equal to true
- **AND** the SDK attaches these properties to every event:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property        | value                                       |
  | $ip             | 203.0.113.7                                 |
  | $raw_user_agent | Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) |
  | $host           | app.example.com                             |
  | $timezone       | Europe/London                               |

#### Scenario: Minimal event keeps the session-initial device properties (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property         | value     |
  | $browser         | Chrome    |
  | $browser_version | 120       |
  | $os              | Mac OS X  |
  | $os_version      | 14.0      |
  | $device_type     | Desktop   |
  | $viewport_width  | 1440      |
  | $viewport_height | 900       |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property         | value     |
  | $browser         | Chrome    |
  | $browser_version | 120       |
  | $os              | Mac OS X  |
  | $os_version      | 14.0      |
  | $device_type     | Desktop   |
  | $viewport_width  | 1440      |
  | $viewport_height | 900       |

#### Scenario: Minimal event keeps the mobile OS and device properties (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property     | value   |
  | $os_name     | Android |
  | $os_version  | 14      |
  | $device_type | Mobile  |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property     | value   |
  | $os_name     | Android |
  | $os_version  | 14      |
  | $device_type | Mobile  |

#### Scenario: Server minimal event strips the request URL and browser properties (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property     | value                                |
  | $current_url | https://api.example.com/api/checkout |
  | $browser     | Chrome                               |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should not include "$current_url"
- **AND** the enqueued event properties should not include "$browser"

#### Scenario: Minimal event keeps the current URL (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** the SDK attaches these properties to every event:
  | property     | value                            |
  | $current_url | https://app.example.com/pricing  |
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property     | value                            |
  | $current_url | https://app.example.com/pricing  |

#### Scenario: Gate persists across a local-evaluation definitions refresh (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events` as true
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **WHEN** the local-evaluation definitions are refreshed via a `304 Not Modified` response
- **AND** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist

#### Scenario: Minimal event keeps config version 2 attribution (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** the loaded record for "checkout-flow" has value true, reason code `experiment_split`, config version 2, rule type `experiment`, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13", variant key "test" and `has_experiment` false
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "checkout-flow" is called
- **THEN** the enqueued "$feature_flag_called" event properties should include:
  | property                     | value                                |
  | $feature_flag                | checkout-flow                        |
  | $feature_flag_response       | true                                 |
  | $feature_flag_config_version | 2                                    |
  | $feature_flag_reason_code    | experiment_split                     |
  | $feature_flag_rule_id        | 3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13 |
  | $feature_flag_rule_type      | experiment                           |
  | $feature_flag_variant_key    | test                                 |
- **AND** the enqueued event properties should not include "team"
- **AND** the enqueued event properties should not include "$feature_flag_reason"

#### Scenario: A minimized config version 1 event does not keep attribution names (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate as enabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" is a config version 1 flag that reports `has_experiment` as false
- **AND** a super property "$feature_flag_rule_id" with value "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "$feature_flag_rule_id"
- **AND** the enqueued event properties should not include "$feature_flag_config_version"

### Requirement: Config version 2 attribution on `$feature_flag_called`

When the evaluation details that supplied a read's value come from a config version 2 record that the SDK read without a parse error, the `$feature_flag_called` event SHALL carry these properties:

| Property | Source | Presence |
| --- | --- | --- |
| `$feature_flag_config_version` | `metadata.config_version`, the number `2` | always |
| `$feature_flag_reason_code` | `reason.code` | whenever the record has a reason code |
| `$feature_flag_rule_id` | `metadata.rule_id` | by the table below |
| `$feature_flag_rule_type` | `metadata.rule_type` | by the table below |
| `$feature_flag_variant_key` | `metadata.variant_key` | by the table below |

`$feature_flag_config_version` is the flag's config version. It is distinct from `$feature_flag_version`, the version of the flag's row. `$feature_flag_reason_code` is the machine-readable reason code, and it replaces `$feature_flag_reason`, the human-readable description of the reason: a config version 2 event SHALL NOT carry `$feature_flag_reason`. Config version 1 events keep `$feature_flag_reason` where the SDK sends it today.

The rule fields depend on the reason code:

| Reason code | `$feature_flag_rule_id` and `$feature_flag_rule_type` | `$feature_flag_variant_key` |
| --- | --- | --- |
| `experiment_split` with rule type `experiment`, a rule ID and a variant key | sent | sent |
| `experiment_split` with any of those three missing (a malformed split, see `experiment-exposure`) | not sent | not sent |
| `targeting_match` with rule type `targeted_release` or `percentage_rollout` and a rule ID | sent | not sent |
| `rollout_miss` with rule type `percentage_rollout` or `experiment` and a rule ID | sent | not sent |
| `experiment_paused` with rule type `experiment` and a rule ID | sent | not sent |
| `targeting_match`, `rollout_miss` or `experiment_paused` with no rule ID, no rule type, or a rule type the row above does not allow (for example `targeting_match` with rule type `experiment`) | not sent | not sent |
| `holdout`, `no_rule_match`, `missing_group_key`, `flag_disabled`, `dependency_error`, `error`, any `failed` record, any other reason code, and a record with no reason code | not sent | not sent |

In this table a rule ID counts as present only when it is a string in the hyphenated 8-4-4-4-12 hexadecimal UUID form, the form the event schemas require. A rule ID in any other form counts as missing, so its event omits the rule pair. The SDK SHALL take these values only from the record that supplied the value. It SHALL NOT send a field that the table marks "not sent", even when the record carries it.

A holdout belongs to the flag and is checked before its rules, so a `holdout` result names no rule.

A config version 2 record whose reason code is missing or is not one this table names (for example a code a newer server adds) is still a config version 2 result. Its `$feature_flag_called` event SHALL carry `$feature_flag_config_version` 2 and, when the record has a reason code, that code unchanged in `$feature_flag_reason_code`. It SHALL carry no `$feature_flag_rule_id`, `$feature_flag_rule_type` or `$feature_flag_variant_key`, and the read SHALL NOT emit `$experiment_exposure`. The SDK SHALL NOT map the code to another code. Contract 9.0.0 ([posthog-sdk-test-harness#101](https://github.com/PostHog/posthog-sdk-test-harness/pull/101)) accepts these events.

`$feature_flag_rule_id` and `$feature_flag_rule_type` SHALL be sent together or not at all. A record whose rule fields do not form one of the pairs above is invalid producer output: its event keeps `$feature_flag_config_version` and `$feature_flag_reason_code`, omits both rule fields and `$feature_flag_variant_key`, and the value the read returns does not change. The SDK SHALL NOT fill in a missing rule field from the value, the flag key, another flag's record or an earlier result. A rule ID without its rule type, or a pair that names the wrong kind of rule, would look like real attribution in flag analytics; dropping it leaves the reason code to show the gap.

A config version 2 `$feature_flag_called` event SHALL NOT carry `$feature_flag_experiment_id`, a holdout ID, `$feature_flag_forced_variant`, or an assignment seed anywhere in the event.

For a config version 2 record, `$feature_flag_response` SHALL be the legacy rendering of the record's value on every read path, including typed reads: `true` or `false` for a boolean, the string for a string, `false` for `null`, and `true` for a number or an object. It SHALL NOT be a caller default. This holds until an event schema for number and object values is decided.

The SDK SHALL NOT add any of these properties for a config version 1 record, a record from a server that does not send typed values, a missing flag, a bootstrapped value or a client-side override. Those events do not change.

#### Scenario: An experiment split carries the full rule tuple
- **GIVEN** the record for "checkout-flow" has value "blue", reason code `experiment_split`, and metadata config version 2, rule type `experiment`, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event properties include:
  | property                     | value                                |
  | $feature_flag                | checkout-flow                        |
  | $feature_flag_response       | blue                                 |
  | $feature_flag_config_version | 2                                    |
  | $feature_flag_reason_code    | experiment_split                     |
  | $feature_flag_rule_id        | 3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13 |
  | $feature_flag_rule_type      | experiment                           |
  | $feature_flag_variant_key    | test                                 |
- **AND** it has no `$feature_flag_reason`

#### Scenario: A config version 2 event carries the reason code, not the description
- **GIVEN** the record for "beta-ui" has value true, reason code `targeting_match` with description "Matched rule 1", config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_reason_code` "targeting_match"
- **AND** it has no `$feature_flag_reason`

#### Scenario Outline: A holdout carries no rule identity
- **GIVEN** the record for "checkout-flow" has value false, reason code `holdout`, config version 2 and <rule fields>
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "holdout"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

  | rule fields |
  | no rule type or rule id |
  | rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13", which a holdout record should not have |
  | variant key "test", which a holdout record should not have |

#### Scenario: A terminal rollout exclusion names the rule but no variant
- **GIVEN** the record for "checkout-flow" has value false, reason code `rollout_miss`, config version 2, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_reason_code` "rollout_miss" and `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **AND** it has no `$feature_flag_variant_key`

#### Scenario: A paused experiment names the rule but no variant
- **GIVEN** the record for "checkout-flow" has value false, reason code `experiment_paused`, config version 2, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_reason_code` "experiment_paused" and `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **AND** it has no `$feature_flag_variant_key`

#### Scenario: Targeted and percentage matches have no variant
- **GIVEN** the record for "beta-ui" has value true, reason code `targeting_match`, config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **AND** the record for "new-nav" has value true, reason code `targeting_match`, config version 2, rule type `percentage_rollout` and rule id "5a7e3b90-6c1d-4f2e-8b4a-9d0c1e2f3a45"
- **WHEN** reads of "beta-ui" and "new-nav" emit `$feature_flag_called`
- **THEN** each event has `$feature_flag_reason_code` "targeting_match" and its record's rule type and rule id
- **AND** neither event has `$feature_flag_variant_key`

#### Scenario: A no-rule match carries no rule identity
- **GIVEN** the record for "beta-ui" has value false, reason code `no_rule_match` and config version 2
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "no_rule_match"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

#### Scenario: A failed record carries no rule identity
- **GIVEN** the record for "beta-ui" has `failed` true, reason code `dependency_error` and config version 2
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "dependency_error"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

#### Scenario: An unknown reason code is sent unchanged without rule identity
- **GIVEN** the record for "beta-ui" has value true, reason code "future_reason", config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the read returns true
- **AND** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "future_reason"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is enqueued

#### Scenario: A record without a reason code keeps its config version
- **GIVEN** the record for "beta-ui" has value true, config version 2 and no reason
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2
- **AND** it has none of `$feature_flag_reason_code`, `$feature_flag_reason`, `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is enqueued

#### Scenario: A rule ID without a rule type is not sent
- **GIVEN** the record for "beta-ui" has value true, reason code `targeting_match`, config version 2 and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96", and no rule type
- **WHEN** a read of "beta-ui" emits `$feature_flag_called`
- **THEN** the read returns true
- **AND** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "targeting_match"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`

#### Scenario: A targeting match that names an experiment rule is not attributed
- **GIVEN** the record for "checkout-flow" has value true, reason code `targeting_match`, config version 2, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_config_version` 2 and `$feature_flag_reason_code` "targeting_match"
- **AND** it has none of `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** no `$experiment_exposure` event is enqueued

#### Scenario: A forbidden field in the record is not sent
- **GIVEN** the record for "checkout-flow" has reason code `experiment_paused`, config version 2, rule type `experiment`, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and also a variant key "test"
- **WHEN** a read of "checkout-flow" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **AND** it has no `$feature_flag_variant_key`

#### Scenario: A number value is reported with its legacy rendering
- **GIVEN** the record for "search-ranking" has the number value 25, reason code `targeting_match`, config version 2, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **WHEN** a read of "search-ranking" emits `$feature_flag_called`
- **THEN** the event has `$feature_flag_response` true

#### Scenario: Config version 1 events do not change
- **GIVEN** the record for "legacy-layout" has value "compact", reason code `condition_match` with description "Matched condition set 1", config version 1 and variant key "compact"
- **WHEN** a read of "legacy-layout" emits `$feature_flag_called`
- **THEN** the event has none of `$feature_flag_config_version`, `$feature_flag_reason_code`, `$feature_flag_rule_id`, `$feature_flag_rule_type` and `$feature_flag_variant_key`
- **AND** in an SDK that sends `$feature_flag_reason`, the event has `$feature_flag_reason` "Matched condition set 1"

### Requirement: Config version 2 dedupe key

For a `$feature_flag_called` event that carries `$feature_flag_config_version` 2, the tracker key SHALL include, in addition to its existing inputs (the flag key, the `$feature_flag_response` value, and the distinct ID and canonical group context where the SDK includes them):

- the config version;
- the reason code, as sent on the event;
- the rule ID, as sent on the event;
- the rule type, as sent on the event;
- the variant key, as sent on the event.

An absent reason code, rule ID, rule type or variant key SHALL be a key component distinct from every present value. The key SHALL be the same on every read path, so typed and legacy reads of the same flag and outcome dedupe together. The local or remote source, the request ID and the evaluation time SHALL NOT be part of the key. For these events the tracker SHALL add the key only after capture handles the event (accepts it, or the application's before-send hook discards it), and a failed capture (a throw, a full or closed queue, opt-out or a disabled SDK) adds no key, as "Exposure capture is built in one best-effort step" in `experiment-exposure` defines. The key for every other event, including every config version 1 event, does not change, and the tracker's reset, eviction and event-decision rules do not change.

As a result, a repeated read of the same outcome emits no second event, while each of these emits a new event for the same identity, flag and value: another variant of an A/A test, another experiment rule, a holdout after a variant, another outcome of the same rule with no variant (for example a rollout exclusion, then a paused experiment), a release rule that ships an experiment's winning value, and a flag that moves from config version 1 to config version 2. A holdout names no rule, so a change of the flag's rules does not change the key of an identity that stays held out. A tracker reset or an eviction can still let the same outcome emit again.

#### Scenario: A repeated read of the same outcome emits one event
- **GIVEN** the record for "checkout-flow" is a complete config version 2 experiment split with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** "checkout-flow" is read twice for distinct id "user-123"
- **THEN** exactly one `$feature_flag_called` event is enqueued for "checkout-flow"

#### Scenario: Another A/A variant with the same value emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "pricing-page" with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "control"
- **WHEN** a later evaluation assigns "user-123" variant key "test" in the same rule, still with value true
- **AND** "pricing-page" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_variant_key` "test"

#### Scenario: A holdout after a variant emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value false, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "control"
- **WHEN** a later evaluation for "user-123" reports reason code `holdout` and no rule, with value false
- **AND** "checkout-flow" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_reason_code` "holdout" and no `$feature_flag_variant_key`

#### Scenario: A paused experiment after a holdout emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value false, reason code `holdout` and no rule
- **WHEN** a later evaluation for "user-123" reports reason code `experiment_paused`, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13", with value false
- **AND** "checkout-flow" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_reason_code` "experiment_paused" and `$feature_flag_rule_id` "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"

#### Scenario: A pause after a rollout exclusion emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value false, reason code `rollout_miss`, rule type `experiment` and rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13"
- **WHEN** a later evaluation for "user-123" reports reason code `experiment_paused` for the same rule, with value false
- **AND** "checkout-flow" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_reason_code` "experiment_paused"

#### Scenario: Shipping the winner emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for "checkout-flow" with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** the experiment rule is replaced by a targeted release rule with rule id "d2b8c6f4-1e3a-4c5d-9f07-6a8b2c4e0d13" that returns true
- **AND** "checkout-flow" is read again for "user-123"
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_rule_id` "d2b8c6f4-1e3a-4c5d-9f07-6a8b2c4e0d13"

#### Scenario: Moving a flag to config version 2 emits a new event
- **GIVEN** a read for distinct id "user-123" emitted `$feature_flag_called` for the config version 1 flag "beta-ui" with value true
- **WHEN** "beta-ui" becomes a config version 2 flag whose record for "user-123" has value true, reason code `targeting_match`, rule type `targeted_release` and rule id "c41f9e07-2d6b-4a83-b5e1-7f0a3c8d2e96"
- **AND** "beta-ui" is read again
- **THEN** a second `$feature_flag_called` event is enqueued with `$feature_flag_config_version` 2

### Requirement: Failed direct getter evaluations report evaluation_failed

When a direct single-flag getter has no successfully evaluated value for its context because its detailed remote record is marked `failed: true`, a `$feature_flag_called` event emitted for that read SHALL include `evaluation_failed` in `$feature_flag_error`. A present-but-failed record MUST NOT be classified as `flag_missing` merely because it supplies no value. This per-flag classification SHALL NOT depend on the response-wide `errorsWhileComputingFlags` bit; existing response-level errors remain independently reportable.

For a failed direct read without a successful fallback, `$feature_flag_response` SHALL use the platform's documented missing response sentinel, meaning the null, false, or omitted response field it uses when no value is available. It MUST NOT use a caller default or treat a failed placeholder as an evaluated value. This also applies to failed config version 2 records instead of the ordinary evaluated-value rendering. Their diagnostic config-version and reason metadata SHALL remain governed by the existing attribution rules.

The SDK SHALL preserve its existing dedupe behavior and feature flag event controls. This requirement MUST NOT cause an event when the read's event decision is false. A successfully evaluated value from the source actually used for the read MUST NOT acquire `evaluation_failed` solely because an unused remote record or another key failed. Snapshot missing/unresolved access rules remain governed by `evaluate-flags`.

#### Scenario: A present failed flag is not reported as missing (@both)
- **GIVEN** a fresh SDK instance has no successful fallback for "checkout"
- **AND** remote evaluation returns "checkout" with enabled false and failed true
- **AND** the read's feature flag event decision is true
- **WHEN** get feature flag result "checkout" is called
- **AND** the public flush completes delivery to an isolated mock ingestion service
- **THEN** the received "$feature_flag_called" event for "checkout" reports "evaluation_failed" in "$feature_flag_error"
- **AND** it does not report "flag_missing"
- **AND** "$feature_flag_response" uses the platform's documented missing response sentinel

#### Scenario: Failed flag diagnostics coexist with response-wide errors (@both)
- **GIVEN** a fresh SDK instance has no successful fallback for "checkout"
- **AND** remote evaluation returns "checkout" with failed true and reports errorsWhileComputingFlags true
- **AND** the read's feature flag event decision is true
- **WHEN** get feature flag result "checkout" is called
- **AND** the public flush completes delivery to an isolated mock ingestion service
- **THEN** the received "$feature_flag_called" event for "checkout" reports "evaluation_failed"
- **AND** "$feature_flag_error" also contains "errors_while_computing_flags"

#### Scenario: A healthy sibling does not inherit another flag's failure (@both)
- **GIVEN** remote evaluation returns "checkout" with failed true and "beta-ui" with enabled false and failed false
- **AND** the read's feature flag event decision is true
- **WHEN** get feature flag result "beta-ui" is called
- **AND** the public flush completes delivery to an isolated mock ingestion service
- **THEN** the received "$feature_flag_called" event for "beta-ui" reports response false
- **AND** it does not report "evaluation_failed"

#### Scenario: Event suppression also applies to failed direct getter reads (@both)
- **GIVEN** remote evaluation returns "checkout" with failed true and no successful fallback supplies a value
- **AND** the read's feature flag event decision is false
- **WHEN** get feature flag result "checkout" is called
- **AND** the public flush completes for an isolated mock ingestion service
- **THEN** no "$feature_flag_called" event for "checkout" is received

#### Scenario: Failed remote fallback reports evaluation_failed after inconclusive local evaluation (@server)
- **GIVEN** local evaluation for "checkout" is inconclusive and remote fallback is enabled
- **AND** the fallback returns "checkout" with enabled false and failed true
- **AND** no successful fallback supplies a value
- **AND** the read's feature flag event decision is true
- **WHEN** get feature flag result "checkout" is called for that evaluation context
- **AND** the public flush completes delivery to an isolated mock ingestion service
- **THEN** the received "$feature_flag_called" event for "checkout" reports "evaluation_failed" in "$feature_flag_error"
- **AND** it does not report "flag_missing"
- **AND** "$feature_flag_response" uses the platform's documented missing response sentinel

### Requirement: Client-level feature flag event default

A client SDK that exposes a client-level feature flag event configuration option (`sendFeatureFlagEvent`, in platform casing) SHALL apply it to every flag read that can emit `$feature_flag_called`, including the value getter, the enablement getter, and the structured result getter.

Each read SHALL decide whether to emit in this order: the per-call option when the caller supplied one, then the client-level configuration value, then `true`. A read SHALL NOT default its per-call option to `true` and thereby bypass a disabled client-level configuration. A wrapper SDK that forwards the read to an underlying native or browser SDK SHALL omit the per-call override when the caller supplied none, so the underlying SDK applies its own configured default. Payload-only getters that never emit `$feature_flag_called` take no option and are unaffected.

When the decision is `false`, the read SHALL emit no `$feature_flag_called` event and SHALL NOT consult or update the dedupe tracker, so a later opted-in read of the same flag and value still emits.

#### Scenario: Client-level event default off silences flag reads (@client @requires:flag_event_default)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and its client-level feature flag event default disabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag result "beta-ui" is called
- **AND** get feature flag "beta-ui" is called
- **AND** is feature enabled "beta-ui" is called
- **THEN** no event named "$feature_flag_called" should be enqueued

#### Scenario: Per-call tracking option overrides a disabled client-level default (@client @requires:flag_event_default)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and its client-level feature flag event default disabled
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag result "beta-ui" is called with tracking enabled
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "beta-ui"

#### Scenario: Suppressed read leaves the dedupe tracker untouched (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** get feature flag result "beta-ui" is called with tracking disabled
- **AND** get feature flag result "beta-ui" is called
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "beta-ui"

### Requirement: A read made while opted out stays reportable

A flag read made while the SDK is opted out SHALL NOT emit `$feature_flag_called`, because capture is
gated by the opt-out state (see `opt-in`). That read SHALL NOT mark the flag and value as reported in
the dedupe tracker either, so opting out cannot permanently suppress the flag's exposure.

After `optIn()`, the SDK SHALL report the read exactly once, by either of these paths:

- the next read of the same flag and value emits `$feature_flag_called`, as an unseen outcome would; or
- the SDK replays the suppressed read at opt-in, emits the event there, and marks the dedupe key then,
  so a later read of the same flag and value dedupes against it.

Which of the two an SDK takes is currently SDK-specific, and the SDKs diverge. What an SDK SHALL NOT do
is mark the dedupe tracker for a read whose event capture dropped, leaving the flag unreported until the
next tracker reset. This mirrors "Client-level feature flag event default", where a read that emits no
event also leaves the tracker untouched.

Dropping the event is the same decision as in `opt-in`: opt-in restores capture for future calls, and an
SDK that does not replay the read does not recreate the dropped event.

#### Scenario: A flag read while opted out emits no event (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** opt out is called
- **AND** get feature flag result "beta-ui" is called
- **THEN** no event named "$feature_flag_called" should be enqueued

#### Scenario: The flag is reported after opting back in (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **WHEN** opt out is called
- **AND** get feature flag result "beta-ui" is called
- **AND** opt in is called
- **AND** get feature flag result "beta-ui" is called
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "beta-ui"

### Requirement: Flag definition identity on flag-called events

A `$feature_flag_called` event SHALL identify the flag definition that produced the value through
`$feature_flag_id` and `$feature_flag_version`, whether the value came from a remote evaluation
response or from local evaluation.

- A remotely evaluated read SHALL take both values from the flag's evaluation metadata in the response.
- A locally evaluated read SHALL take them from the `id` and `version` of the local flag definition that
  produced the value. An SDK SHALL NOT treat local definitions as carrying no version.
- The SDK SHALL read the local definition from the same definitions snapshot that produced the value,
  not from its current definitions state, so a definitions refresh between evaluation and capture cannot
  report another revision's identity.
- Each property SHALL be omitted when its source does not carry it. A missing `version` SHALL NOT
  suppress `$feature_flag_id`, and an absent definition SHALL NOT fail the read or the event.
- Every read path that emits `$feature_flag_called` SHALL follow this rule, including value-only,
  enabled-state and structured-result getters, and a payload read that the caller opted into tracking.
- A structured snapshot read (`evaluate-flags`) SHALL record the same `id` and `version` on the locally
  evaluated flag record it exposes, so an exposure captured from the snapshot carries them too.

`$feature_flag_id` and `$feature_flag_version` are already on the minimal-event allowlist, so a minimized
event carries whichever of them the read resolved.

Known gap: posthog-node sends `$feature_flag_id` but not `$feature_flag_version` on a locally evaluated
read, and its snapshot record hardcodes `version: undefined` for a locally evaluated flag. posthog-go sends
neither property on a locally evaluated read, because it reads both from the remote `FlagDetail` only, and
its snapshot record for a locally evaluated flag leaves both unset. A follow-up should take them from the
local definition in both SDKs.

#### Scenario: A locally evaluated read reports the definition's id and version (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** local feature flag definitions include a flag "local-flag" with id 4211 and version 7 rolled out to distinct id "user-123"
- **WHEN** get feature flag "local-flag" is called for distinct id "user-123"
- **THEN** no remote flag evaluation request should be sent
- **AND** one event named "$feature_flag_called" should be enqueued
- **AND** the enqueued event properties should include:
  | property                | value      |
  | $feature_flag           | local-flag |
  | locally_evaluated       | true       |
  | $feature_flag_id        | 4211       |
  | $feature_flag_version   | 7          |

#### Scenario: A local definition without a version still reports its id (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** local feature flag definitions include a flag "unversioned-flag" with id 4212 and no version rolled out to distinct id "user-123"
- **WHEN** get feature flag "unversioned-flag" is called for distinct id "user-123"
- **THEN** one event named "$feature_flag_called" should be enqueued
- **AND** the enqueued event properties should include:
  | property         | value |
  | $feature_flag_id | 4212  |
- **AND** the enqueued event properties should not include "$feature_flag_version"

#### Scenario: A snapshot read carries the local definition's identity (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** local feature flag definitions include a flag "local-flag" with id 4211 and version 7 rolled out to distinct id "user-123"
- **WHEN** flags are evaluated once for distinct id "user-123"
- **AND** the enabled state of "local-flag" is read from the resulting snapshot
- **THEN** one event named "$feature_flag_called" should be enqueued
- **AND** the enqueued event properties should include:
  | property                | value |
  | $feature_flag_id        | 4211  |
  | $feature_flag_version   | 7     |

### Requirement: Per-team keep list for minimal flag-called events

The SDK SHALL read a per-team list of event property keys that a minimized `$feature_flag_called` event keeps on top of the SDK's minimal allowlist. The list arrives in these fields:

| Source | Field | Type |
| --- | --- | --- |
| Remote `/flags` response, API `v=2` and later | `minimalFlagCalledEventsKeep` | array of strings |
| Local-evaluation definitions payload, legacy and version 2 feeds | `minimal_flag_called_events_keep` | array of strings |

For context, the server fills the fields in this way, except when it fails closed as the note below describes. The SDK follows the gate rule below for every combination, including ones that the server does not send:

- A team with minimal events on and at least one key to keep gets the list. Its `/flags` response does not carry `minimalFlagCalledEvents`, and its definitions payload carries `minimal_flag_called_events` as `false` or not at all. An SDK that predates the list therefore sees the gate as off and sends full events.
- A team with minimal events on and no key to keep gets `minimalFlagCalledEvents: true` (`minimal_flag_called_events: true` on the definitions payload) and no list.
- A team with minimal events off gets neither the list nor a `true` boolean.

**Gate.** The SDK SHALL treat the minimal-event gate as on when `minimalFlagCalledEvents` is exactly `true`, or when `minimalFlagCalledEventsKeep` is a valid list with at least one entry, whatever the boolean says. Otherwise the gate is off. A valid list is an array whose entries are all strings. The SDK SHALL treat an invalid list as absent, and an invalid list SHALL NOT make the SDK reject the rest of the `/flags` response or definitions payload. For local evaluation the same rules apply to `minimal_flag_called_events` and `minimal_flag_called_events_keep`.

**Allowlist.** When the gate is on and the evaluated flag's `has_experiment` is exactly `false`, the minimized event SHALL keep every property of the SDK's minimal allowlist (see "Minimal event mode for non-experiment flags") and every top-level property of the event's own whose key equals an entry of the list. Keys match exactly and case-sensitively. In a language with prototype inheritance, a listed key such as `toString` or `__proto__` SHALL NOT match an inherited member or change the event's prototype.

- The SDK SHALL keep a listed key only when the full event carries it, and SHALL keep the full event's value. It SHALL NOT add a listed key that the full event lacks, set it to `null`, or fill in a default.
- A listed key SHALL be kept even when another rule for minimized events, in this spec or another one, would strip it. Examples are the rule that a server SDK strips `$current_url` and the session-initial device properties, the rule that a config version 1 event strips the config version 2 attribution names, and the rule in `session-replay-debug-properties` that strips `$recording_status` and every `$sdk_debug_*` key.
- The SDK SHALL use every entry as sent. It SHALL NOT drop, rewrite, or expand an entry, including a key the SDK sets itself.

**Experiment-linked flags.** The list can turn the gate on, but it does not change the `has_experiment` condition in "Minimal event mode for non-experiment flags". A flag whose `has_experiment` is not exactly `false` SHALL still send the full event.

**Source and lifecycle.**

- The SDK SHALL take the gate and the list from the same source: the same `/flags` response, or the same definitions snapshot. It SHALL NOT combine the gate from one source with the list from another. An SDK that keeps one current gate for the whole client SHALL replace the gate and the list together, whichever source it last read.
- A client SDK SHALL store the list with the stored gate, in persistent storage when it persists the gate. Each time it stores the gate from a `/flags` response, it SHALL replace the stored list with that response's list. A response without the list clears the stored list, even when it still carries `minimalFlagCalledEvents: true`. Whatever leaves the stored gate in place, such as a failed request, SHALL leave the stored list in place too. Whatever clears the stored gate, such as `reset()`, SHALL clear the stored list too, because a list that stays behind turns the gate on by itself. An SDK that stores the boolean where an earlier version of the SDK reads it SHALL store the boolean from the response, not the gate computed from the list.
- When an earlier version of a client SDK can write the same persistent storage, the SDK SHOULD tie the stored list to the stored flags it came with, for example by a request ID, and ignore the list when they don't match. The earlier version replaces the flags and leaves a list it doesn't know in place, and that list would apply until the next successful `/flags` response.
- A server SDK that uses local evaluation SHALL take the list from each definitions payload it loads, together with the gate. A loaded payload without the list clears the list. A `304 Not Modified` response keeps the current snapshot and its list. Whatever clears the loaded definitions or the gate, such as an unauthorized or quota-limited response, SHALL clear the list too. Definitions that pass through an external flag definition cache provider carry the list in `minimal_flag_called_events_keep` (see `flag-definition-loader`, "External flag definition cache providers").

> Note (non-normative): how the server builds the list. SDKs must not depend on any of it. The list names the event properties that the team's test-account filter (`Team.test_account_filters`, edited under "Filter out internal and test users") reads. The filter can read a property directly, or through capture and ingestion, which can derive a filtered property from other properties. The list holds names only and never filter values, because anyone with the public project token can read the flags responses, and filter values can hold emails and IP addresses. The server fails closed when it cannot show that the list is complete for a team with minimal events on, or when the list would name something that a reader of the flags responses may not see. It then sends neither the list nor a `true` boolean, so SDKs send full events.

Why: queries with "filter test accounts" on check each event-property entry of the test-account filter against each event row. A missing property passes an `is_not`, `not_icontains` or `not_regex` check, so a minimized event from localhost, staging, or internal traffic that drops the filtered property counts as real traffic. Filters read customer super properties such as `environment` or `is_internal`, which no fixed allowlist can name, and an admin can add an entry after minimal events are on. Sending the list with the flags payloads keeps it current with the filter.

#### Scenario: A keep list alone turns minimal events on and keeps its keys (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment", "realm"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** a super property "realm" with value "eu" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
  | realm       | eu      |
- **AND** the enqueued event properties should not include "team"

#### Scenario: The boolean alone keeps only the minimal allowlist (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and no `minimalFlagCalledEventsKeep`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"
- **AND** the enqueued event properties should not include "team"

#### Scenario: The boolean and a keep list together keep the listed keys (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and `minimalFlagCalledEventsKeep` as `["environment"]`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: An empty keep list alone does not turn minimal events on (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `[]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
  | team        | growth  |

#### Scenario: An empty keep list with the boolean keeps only the minimal allowlist (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and `minimalFlagCalledEventsKeep` as `[]`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"

#### Scenario: A keep list that is not an array is ignored (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as the string "environment" and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: A listed key the event lacks is not added (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment", "is_internal"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "is_internal"
- **AND** the enqueued event properties should not include "team"

#### Scenario: An experiment-linked flag sends the full event despite a keep list (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized
- **AND** the enqueued event properties should include:
  | property | value  |
  | team     | growth |

#### Scenario: A later flags response without the keep list clears it (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** the flags response carries `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`, with "beta-ui" true and `has_experiment` false
- **AND** feature flags are loaded from the remote flags endpoint
- **AND** get feature flag "beta-ui" is called
- **WHEN** the next flags response carries `minimalFlagCalledEvents` as true and no `minimalFlagCalledEventsKeep`, with "beta-ui" false and `has_experiment` false
- **AND** feature flags are reloaded
- **AND** get feature flag "beta-ui" is called
- **THEN** the "$feature_flag_called" event for response true should include "environment"
- **AND** the "$feature_flag_called" event for response true should not include "team"
- **AND** the "$feature_flag_called" event for response false should be minimized per the allowlist
- **AND** the "$feature_flag_called" event for response false should not include "environment"

#### Scenario: A failed flags request keeps the stored keep list (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** the flags response carries `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`, with "beta-ui" true and `has_experiment` false
- **AND** feature flags are loaded from the remote flags endpoint
- **WHEN** the mock server will fail the next feature flag request with status 500
- **AND** feature flags are reloaded
- **AND** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: Local evaluation reads the keep list from the definitions payload (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["environment"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property          | value   |
  | locally_evaluated | true    |
  | environment       | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: The keep list persists across a definitions 304 (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["environment"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** the local-evaluation definitions are refreshed via a `304 Not Modified` response
- **AND** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario: A refreshed definitions payload without the keep list clears it (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["environment"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** the local-evaluation definitions are refreshed with a `200` payload that carries `minimal_flag_called_events` as true and no `minimal_flag_called_events_keep`
- **AND** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"

#### Scenario: A listed key overrides the server strip rule (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and a personal API key for local evaluation
- **AND** the local-evaluation definitions payload reports `minimal_flag_called_events_keep` as `["$current_url"]` and `minimal_flag_called_events` as false
- **AND** local feature flag definitions include a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "$current_url" with value "https://api.example.com/api/checkout" is registered
- **AND** a super property "$browser" with value "Chrome" is registered
- **WHEN** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued event properties should include:
  | property     | value                                |
  | $current_url | https://api.example.com/api/checkout |
- **AND** the enqueued event properties should not include "$browser"

#### Scenario: A keep list with a non-string entry is ignored (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["environment", 42]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should include the full enriched property set, unminimized

#### Scenario: An invalid keep list with the boolean keeps only the minimal allowlist (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEvents` as true and `minimalFlagCalledEventsKeep` as `["environment", 42]`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"

#### Scenario: Keep-list keys match case-sensitively (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["Environment"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" reports `has_experiment` as false
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should not include "environment"
- **AND** the enqueued event properties should not include "Environment"

#### Scenario: A listed key overrides the config version 1 attribution strip (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the server reports the minimal-event gate with `minimalFlagCalledEventsKeep` as `["$feature_flag_variant_key"]` and no `minimalFlagCalledEvents`
- **AND** cached feature flags are:
  | key     | value |
  | beta-ui | true  |
- **AND** the flag "beta-ui" is a config version 1 flag that reports `has_experiment` as false
- **AND** a super property "$feature_flag_variant_key" with value "test" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** get feature flag "beta-ui" is called
- **THEN** the enqueued event properties should include:
  | property                  | value |
  | $feature_flag_variant_key | test  |
- **AND** the enqueued event properties should not include "$feature_flag_config_version"
- **AND** the enqueued event properties should not include "team"

#### Scenario: A persisted keep list survives a restart (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the flags response carries `minimalFlagCalledEventsKeep` as `["environment"]` and no `minimalFlagCalledEvents`, with "beta-ui" true and `has_experiment` false
- **AND** feature flags are loaded from the remote flags endpoint
- **WHEN** the mock server will fail the next feature flag request with status 500
- **AND** the SDK is restarted against the same persistent storage
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **AND** get feature flag "beta-ui" is called
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist and the keep list
- **AND** the enqueued event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"
