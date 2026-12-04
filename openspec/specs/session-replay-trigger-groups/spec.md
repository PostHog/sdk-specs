# Session Replay Trigger Groups Specification

## Purpose

`session-replay-trigger-groups` is the client-side decision logic for the **V2** session replay trigger configuration: a `triggerGroups` array delivered in the remote `sessionRecording` config with `version: 2`. Each group carries its own conditions (events with property filters, URLs or screens, a feature flag), its own match type, its own sample rate, and its own minimum duration. A session records when any activated group is sampled in.

It exists because V2 changes the combination model of `session-replay-ingestion-controls`. V1 combines one set of controls with AND or OR. V2 is a union of independent groups, so most V1 requirements (sampling, event triggers, minimum duration, AND/OR) do not apply while groups are selected. This spec owns the version-selection rule. The shared gates stay in `session-replay-ingestion-controls`: replay enablement, the URL blocklist, the interaction hold, and the hybrid coordination rules.

## Applicability

`client` — browser and UI/mobile SDKs that own session replay capture. Server SDKs are out of scope. Hybrid SDKs that embed a native replay SDK (`posthog-react-native`, `posthog-flutter`) are in scope through "Hybrid SDKs". An SDK that does not implement this capability keeps working on the V1 fields, which the server sends alongside the groups.

## Public signature(s)

No public API. The groups arrive in the remote `sessionRecording` config and gate replay automatically:

```ts
// remote sessionRecording config (resolved with feature flags)
sessionRecording: {
  version: 2
  triggerGroups: {
    id: string
    name: string
    sampleRate: number                 // 0.0–1.0; see "Coerce a group sample rate"
    minDurationMs?: number
    conditions: {
      matchType: 'any' | 'all'
      events?: { name: string; properties?: TriggerPropertyFilter[] }[]
      urls?: { url: string; matching: 'regex' }[]   // URLs on web, screen names on mobile
      flag?: string | { flag: string; variant: string }
      properties?: TriggerPropertyFilter[]          // group-level filters
    }
  }[]
  // The V1 fields (linkedFlag, sampleRate, eventTriggers, urlTriggers, urlBlocklist,
  // triggerMatchType, minimumDurationMilliseconds) are sent alongside for older SDKs.
}

type TriggerPropertyFilter = {
  key: string
  type: 'event' | 'person'
  operator?: 'exact' | 'is_not' | 'icontains' | 'not_icontains' | 'regex' | 'not_regex' | 'gt' | 'lt'
  value?: string | number | boolean | (string | number | boolean)[]
}
```

Reference shape: posthog-js `origin/main` `480395c443` `packages/browser-common/src/types/remote-config.ts:19-50`. The `value` array follows the matcher's filter type at `packages/browser-common/src/utils/property-utils.ts:13`, which is wider than the `string[]` at `remote-config.ts:32`. Server: PostHog/posthog `origin/master` `0280b22a` `posthog/models/remote_config.py:203-243`.

## Behavior

1. **Select the model.** Use trigger groups when `version` is `2` and `triggerGroups` is non-empty. Otherwise use the V1 fields of `session-replay-ingestion-controls`. On mobile, a non-empty `triggerGroups` with no usable group keeps the trigger group model with no groups: the V1 fields stay ignored and nothing records.
2. **Build the groups.** Read each group's conditions, match type, sample rate, and minimum duration. A group with no events, URLs, or flag activates at once.
3. **Evaluate the legs.** Match captured events by name and property filters, URLs (web) or `$screen_name` (mobile) by regex, and the flag by the rules in "Flag leg". Combine a group's configured legs with AND (`all`) or OR (`any`). Group-level property filters gate the event and URL or screen legs only, never the flag leg or a group with no conditions.
4. **Persist leg matches per group and session.** Store event, URL, and screen matches, never the flag leg, which follows the current flag value. Re-arm on a new session id.
5. **Sample per group.** Decide once per session and group with a deterministic hash of `sessionId + groupId`. Re-decide on a new session or a changed rate.
6. **Take the union.** Record when any activated group is sampled in. Buffer (web) or wait (mobile) while any group is pending. Otherwise do not record. On mobile, a local sample rate then caps the result.
7. **Apply the effective minimum.** Hold replay data below the lowest `minDurationMs` among activated groups, and re-check it on every flush.
8. **Keep the shared gates.** Replay enablement, the URL blocklist, and the interaction hold apply as in `session-replay-ingestion-controls`. An explicit `stopSessionRecording()` holds until `startSessionRecording()`.
9. **Report debug state.** Attach the trigger-group debug properties defined here and in `session-replay-debug-properties`.

## State & lifecycle

### State read

- `version` and `triggerGroups` from the remote config
- the captured event name and properties, the current URL (web) or screen name (mobile)
- the resolved feature flags and the stored person properties
- the current session id
- the buffered duration of captured activity

### State written

- per-group activation, keyed by group id and session id
- per-group sampling decision with its session id and sample rate
- on mobile, the screen of the latest `$screen` event
- the trigger-group debug properties

### Lifecycle behavior

- **Remote-config update:** the model is re-selected and the groups are rebuilt. On mobile, a non-empty `triggerGroups` with no usable group selects the trigger group model with no groups. A changed group rate re-decides that group's sampling.
- **Capture:** each captured event is checked against every group's event and screen legs.
- **Navigation (web):** each URL is checked against the URL blocklist and every group's URL leg.
- **Session rotation:** activation is re-armed and sampling is re-decided for each group. On mobile, the new session is checked once against the remembered screen.
- **Explicit stop:** nothing restarts recording until `startSessionRecording()`.

## Error handling

- The gating decision never throws into the host app.
- A group the SDK cannot read is skipped. The server already drops groups that posthog-js cannot read.
- On mobile, when `version` is `2` and every entry of a non-empty `triggerGroups` is skipped, the SDK does not return to the V1 fields: it records nothing and logs it.
- A regex pattern that fails to compile never throws into the host app. A filter with such a pattern does not match under `regex` and matches under `not_regex`. Every SDK skips such a `urls` pattern, keeps the group, and keeps evaluating the other patterns and groups.
- A group sample rate that is not a number samples in. A blank string or JSON `null` is 0.
- A missing flag leaves the flag leg unsatisfied. A quota-limited response is handled as for the V1 linked flag ("Linked feature flag gating" in `session-replay-ingestion-controls`).

## Concurrency & ordering guarantees

- The sampling decision is deterministic for a given session id, group id, and rate.
- Activation persists for the session and is re-armed on rotation.
- Event-capture and session-change listeners may fire from any thread. Replay-state writes are serialized onto the replay integration's thread where the platform requires it.

## Interactions

- **session-replay-ingestion-controls** — owns the V1 fields, replay enablement, the URL blocklist, the interaction hold, and the hybrid coordination rules that this spec relies on.
- **session-replay-debug-properties** — defines how the trigger-group debug keys reach events.
- **remote config** — delivers `version` and `triggerGroups`, resolved together with feature flags.
- **feature flags** — supply the flag-leg value.
- **session manager** — supplies the session id that keys activation and sampling.
- **before-send hook** — an event it drops cannot activate a group.
- **`start-session-recording` / `stop-session-recording`** — the explicit override above every control here.
- **hybrid / embedded native SDK** — the managed layer that owns capture evaluates the groups and hands the effective minimum to native.

## Requirements

### Requirement: Select trigger groups over the V1 fields

The SDK SHALL evaluate replay ingestion with trigger groups when the remote `sessionRecording`
config carries `version: 2` **and** a `triggerGroups` array with at least one entry. In every other
case — `version` absent or `1`, `triggerGroups` absent, or `triggerGroups` an empty array — the SDK
SHALL evaluate the flat V1 fields as `session-replay-ingestion-controls` specifies. The selection
SHALL be re-made each time the remote config is resolved, so a config that gains or loses groups
switches the SDK between the two models. The server sends both shapes in one config: a team with
groups receives `version: 2`, `triggerGroups`, and the V1 fields side by side, so an SDK that does
not implement this capability keeps working on the V1 fields.

The selection reads the array as the server sent it, not the groups the SDK could use. When
`version` is `2` and `triggerGroups` is a non-empty array but the SDK finds no usable group in it
(see "Trigger group shape"), a mobile SDK SHALL stay in the trigger group model with no groups: it
SHALL NOT evaluate the V1 fields, the V1 gating fields SHALL stay ignored (see "Ignore the V1
gating fields under trigger groups"), no session SHALL record because no group can activate, and
the SDK SHALL log that the config has no usable trigger group. An absent or empty `triggerGroups`
array still selects the V1 fields. The browser SDK selects by the length of the array alone and
keeps a group without an `id`, so the mobile `id` rule of "Trigger group shape" does not apply to
it.

This requirement applies to all replay-capable SDKs. The rule for a config with no usable group
applies to mobile SDKs and to hybrid SDKs over them.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:1247-1268`:
`isV2 = config?.version === 2 && config?.triggerGroups && config.triggerGroups.length > 0`, then
`V2TriggerGroupStrategy` or `V1RecordingStrategy`). The strategy warns and returns when it is
given no groups (`recording-strategies.ts:370-374`). Every posthog-js file cited in this capability
is byte-identical at the current `origin/main` `f216d94acb`. Server: PostHog/posthog
`origin/master` `0280b22a` `posthog/models/remote_config.py:231-243` returns `version: 2`,
`triggerGroups`, and the V1 fields together, and falls back to a V1-only config when no readable
group remains (`:234-235`, "posthog-js uses the V1 fields when triggerGroups is empty").

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:8762-9583`
(`describe('V2 Trigger Groups Integration')`) exercises the V2 path end to end. The fallback
(`version: 2` with an empty or missing `triggerGroups`): No posthog-js test on `origin/main`
covers this; decision-based (source only: `lazy-loaded-session-recorder.ts:1247-1268` and the server
comment at `remote_config.py:231-235`).

No usable group: the mobile rule is mobile-only and decision-based, with no posthog-js test. It
stands in for the web selection, which tests only the length of the array
(`lazy-loaded-session-recorder.ts:1250` at `origin/main` `f05a993f9d`:
`config?.version === 2 && config?.triggerGroups && config.triggerGroups.length > 0`) and builds a
matcher for every entry without a check of its `id` (`recording-strategies.ts:526`:
`const groupId = group.id`, used as it is in the storage key at `:530`). A web config with a non-empty
array therefore never returns to the V1 fields, and the mobile rule keeps that outcome when the
mobile `id` rule leaves no group.

#### Scenario: Version 2 with groups ignores the V1 sample rate
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and a V1 `sampleRate` of 0.0
- **AND** the remote config configures one trigger group with a sample rate of 1.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: Version 2 with an empty group list uses the V1 fields
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and an empty `triggerGroups` array
- **AND** the remote config sets the V1 `sampleRate` to 0.0
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: Version 2 with no usable group stays in the trigger group model on mobile
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and a `triggerGroups` array whose only entry has no `id`
- **AND** the remote config sets the V1 `sampleRate` to 1.0 and no other V1 gating field
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** the SDK should not evaluate the V1 fields
- **AND** the SDK should log that the config has no usable trigger group

#### Scenario: A V1 event trigger does not record when no group is usable on mobile
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and a `triggerGroups` array whose only entry has no `id`
- **AND** the remote config configures V1 event trigger "$pageview"
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should not be active

#### Scenario: A reload with a usable group records again on mobile
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and a `triggerGroups` array whose only entry has no `id`
- **AND** session recording is not active
- **WHEN** the remote config is reloaded and configures one trigger group with id "g1", a sample rate of 1.0, and no conditions
- **THEN** session recording should be active

### Requirement: Ignore the V1 gating fields under trigger groups

While trigger groups are selected, the SDK SHALL NOT apply the remote `linkedFlag`, `sampleRate`,
`eventTriggers`, `urlTriggers`, `triggerMatchType`, or `minimumDurationMilliseconds` fields. The
groups alone decide whether the session records, which events, URLs, and flags activate it, how it
is sampled, and which minimum duration applies. The replay enablement gate and the `urlBlocklist`
(see "URL blocklist stays global") are not V1 gating fields and stay in force.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:370-386`: the V2
strategy configures only the URL blocklist from the remote config, "V2 needs URL blocklist (but
not URL triggers)"; `triggerMatching.ts:799-861`: `triggerGroupsMatchSessionRecordingStatus`
reads the blocklist, the group matchers, and the per-group sampling results, never the V1
`isSampled`, linked-flag, event-trigger, or URL-trigger status; `recording-strategies.ts:404-422`:
the minimum comes from the groups).

Covering test: No posthog-js test on `origin/main` covers this; decision-based (no V2 test sets a
V1 field alongside groups).

#### Scenario: A V1 linked flag does not block a group
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and links recording to boolean flag "replay-flag"
- **AND** feature flag "replay-flag" is not enabled for the user
- **AND** the remote config configures one trigger group with a sample rate of 1.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: A V1 event trigger does not activate recording under groups
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures V1 event trigger "$pageview"
- **AND** the remote config configures one trigger group with event condition "checkout_started" and a sample rate of 1.0
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should not be active

### Requirement: Local sample rate under trigger groups

A web SDK SHALL NOT apply a local sample rate while trigger groups are selected; the per-group
rates alone sample the session. A mobile SDK that exposes a local `sessionReplayConfig.sampleRate`
SHALL apply it as a cap after the group decision: a session SHALL record only when the trigger
groups permit it (see "Union across groups") **and** the local rate samples the session id in, with
the same session-id-keyed decision the V1 sampling requirement of `session-replay-ingestion-controls`
uses. The local rate SHALL never record a session the groups refused. When no local rate is set,
the group decision alone applies. The local rate is an app-level knob, not the V1 remote
`sampleRate`, which "Ignore the V1 gating fields under trigger groups" still forbids.

This requirement applies to all replay-capable SDKs. The cap applies only to mobile SDKs with a
local sample-rate option, and to hybrid SDKs over them (see "Hybrid SDKs").

Reference (web half): posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/session-recording.ts:267-275` resolves
`localSampleRate ?? remoteSampleRate` into the persisted config; `lazy-loaded-session-recorder.ts:626-629`
exposes only that remote-config value as `_sampleRate`; the V2 status function
`triggerMatching.ts:799-861` and the V2 strategy `recording-strategies.ts:519-588` never read it).
These lines are unchanged at `origin/main` `b4bbe65d55`.

Mobile half: decision-based, with no posthog-js reference (web has no local rate under V2). It
records cross-SDK decision D1. posthog-ios `feat/replay-v2-trigger-groups` `b3db5efb8a`
`PostHog/Replay/PostHogReplayIntegration.swift:486-495` (`shouldRecordSession`: refuse when the
groups do not permit the session, then sample the session id with the local rate) and
posthog-android `feat/replay-v2-trigger-groups` `f1fb970362`
`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:1459-1472`
(`makeSamplingDecision`: the group decision first, then `localSampleRate`, with the remote rate
dropped under groups) implement it.

Covering test: No posthog-js test on `origin/main` covers the web half; decision-based (source
only). The mobile half has no posthog-js analog; decision-based (D1).

#### Scenario: A web SDK ignores the local sample rate under groups
- **GIVEN** posthog-js is initialized with a local `session_recording.sampleRate` of 0.0
- **AND** the remote config sets `version` to 2 and configures one trigger group with a sample rate of 1.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: A mobile local sample rate caps the group decision
- **GIVEN** a mobile SDK initialized with a local replay sample rate of 0.0
- **AND** the remote config sets `version` to 2 and configures one trigger group with a sample rate of 1.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: A mobile local sample rate never records a session the groups refused
- **GIVEN** a mobile SDK initialized with a local replay sample rate of 1.0
- **AND** the remote config sets `version` to 2 and configures one trigger group with a sample rate of 0.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

### Requirement: Trigger group shape

The SDK SHALL read each entry of `triggerGroups` as an object with `id` (string), an optional
`name` (string), `sampleRate` (decimal between 0 and 1; see "Coerce a group sample rate" for other
wire forms), an optional `minDurationMs` (milliseconds), and `conditions`. A missing or `null`
`name` SHALL be read as the empty string; the name is a display field only, so matching never
depends on it, and a debug entry for an unnamed group carries the empty string where the name goes.
`conditions` SHALL be read as an optional `matchType`: only the literal `any` SHALL select OR, and
a missing `matchType`, or any other value, SHALL be read as `all`. `conditions` also carries an
optional `events` list of `{ name, properties? }` objects, an optional `urls`
list of `{ url, matching: 'regex' }` objects, an optional `flag` (a flag key string or
`{ flag, variant }`), and optional group-level `properties` (property filters, see "Property
filter semantics"). A missing `events`, `urls`, or `flag` SHALL be read as that leg being
unconfigured. The server normalizes bare event-name strings to `{ name }` and flag objects to the
SDK form before sending, so the SDK does not need to accept bare strings in `events`; an SDK MAY
accept them as a tolerance.

A mobile SDK SHALL use only a usable group: an entry that is an object with an `id` that is a
non-empty string. It SHALL skip every other entry, SHALL log the skipped entry, and SHALL keep the
other groups of the array. The `id` keys the stored activation and the sampling decision of a
group, so a mobile SDK does not evaluate a group without one. This `id` rule is mobile-only: the
browser SDK keeps a group without an `id`. When the rule leaves no group, "Select trigger groups
over the V1 fields" applies.

This requirement applies to all replay-capable SDKs. The `id` rule applies to mobile SDKs and to
hybrid SDKs over them.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser-common/src/types/remote-config.ts:19-50`: `SessionRecordingEventTrigger`,
`SessionRecordingTriggerPropertyFilter`, `SessionRecordingTriggerGroup`). Server: PostHog/posthog
`origin/master` `0280b22a` `posthog/models/remote_config.py:203-222` normalizes `events` entries
to `{ "name": e }` and a stored flag object to the SDK flag form, and drops a group whose
`conditions` is not an object or whose `events` is neither null nor a list. The validator at
`posthog/api/team/session_recording_settings.py:136` requires only `id`, `sampleRate`, and
`conditions` on a group (its docstring at `:95` marks `name` optional, and `:99` documents
`matchType` without requiring it). posthog-js combines a group's legs with
`group.conditions.matchType === 'any' ? new OrTriggerMatching(matchers) : new AndTriggerMatching(matchers)`
(`packages/browser/src/extensions/replay/external/triggerMatching.ts:607-610`, unchanged at
`eb2f69258`), so a missing value means AND. For a missing `name`, posthog-js renders the pending
debug entry from `matcher.group.name` (`recording-strategies.ts:656`), which prints `undefined`;
reading it as the empty string is a debug-only difference that every mobile port already makes.
The mobile `id` rule is mobile-only and decision-based, with no posthog-js reference: posthog-js
builds a matcher for every entry and uses `group.id` as it is
(`recording-strategies.ts:526` and `:530` at `origin/main` `f05a993f9d`), and the server validator
already requires `id` on a stored group.

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:66`
("should create matcher with event triggers and ANY match type"), `:81` ("should create matcher
with URL triggers and ALL match type"), `:97` ("should create matcher with feature flag"), `:135`
("should create matcher with minDurationMs").

#### Scenario: A full group is read with every leg
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2
- **AND** the remote config configures a trigger group with id "g1", name "Checkout errors", sample rate 1.0, minimum duration 2000 milliseconds, match type "all", event condition "$exception", URL condition matching "/checkout", and boolean flag condition "replay-flag"
- **WHEN** the SDK reads the remote config
- **THEN** the SDK should track one trigger group whose event, URL, and flag legs are configured
- **AND** the group's minimum duration should be 2000 milliseconds

#### Scenario: A group without a name is read and evaluated
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with id "g1", no name, no conditions, and a sample rate of 1.0
- **WHEN** the SDK resolves whether to record the current session
- **THEN** the SDK should track one trigger group whose name is the empty string
- **AND** session recording should be active

#### Scenario: A mobile SDK skips a group without an id and keeps the others
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures one trigger group with no `id` and one trigger group with id "g1", no conditions, and a sample rate of 1.0
- **WHEN** the SDK resolves whether to record the current session
- **THEN** the SDK should track one trigger group with id "g1"
- **AND** session recording should be active

#### Scenario: An omitted match type requires every configured leg
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with no match type, event condition "$exception", boolean flag condition "replay-flag", and a sample rate of 1.0
- **AND** feature flag "replay-flag" is not enabled for the user
- **WHEN** the client captures an event named "$exception"
- **THEN** session recording should not be active
- **WHEN** feature flag "replay-flag" becomes enabled for the user
- **THEN** session recording should be active

#### Scenario: A missing leg is read as unconfigured
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2
- **AND** the remote config configures a trigger group with match type "all", event condition "$exception", and no `urls` or `flag`
- **WHEN** the client captures an event named "$exception"
- **THEN** session recording should be active

### Requirement: A group with no conditions activates at once

A trigger group whose `conditions` configure no events, no URLs, and no flag SHALL count as
activated for every session as soon as the config is read, before any event is captured. Such a
group records every session its sample rate samples in.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/triggerMatching.ts:582-589`: "Empty conditions
= trigger immediately on session start", `AlwaysActivatedTriggerMatching`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:8974`
("triggers immediately when trigger group has empty conditions").

#### Scenario: A group with no conditions records at once
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures one trigger group with a sample rate of 1.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session before any event is captured
- **THEN** session recording should be active

### Requirement: Combine a group's legs by its match type

Within one group the SDK SHALL combine the configured legs (event, URL or screen, flag) by the
group's `matchType`: with `all` the group activates only when every configured leg is satisfied;
with `any` it activates when at least one configured leg is satisfied. A leg that is not configured
SHALL be ignored by the combination and SHALL neither satisfy nor block the group. While a group
with `all` has at least one configured leg satisfied and another pending, the group is pending, not
activated.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/triggerMatching.ts:607-612`: `OrTriggerMatching`
for `any`, `AndTriggerMatching` otherwise; `:130-152`: `orTriggerStatus` and `andTriggerStatus`,
where `trigger_disabled` — an unconfigured leg — is dropped before combining).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:66`
("should create matcher with event triggers and ANY match type"), `:81` ("should create matcher
with URL triggers and ALL match type");
`packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9183` ("matchType
all requires ALL conditions to match before triggering").

#### Scenario: A group with match type `all` needs every configured leg
- **GIVEN** a URL-capable SDK with session replay enabled
- **AND** the remote config sets `version` to 2
- **AND** the remote config configures a trigger group with match type "all", event condition "error", URL condition matching "/checkout", and a sample rate of 1.0
- **WHEN** the client captures an event named "error" while the current URL does not match "/checkout"
- **THEN** session recording should not be active
- **WHEN** the current URL changes to one matching "/checkout"
- **THEN** session recording should be active

#### Scenario: A group with match type `any` needs one leg
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2
- **AND** the remote config configures a trigger group with match type "any", event condition "error", boolean flag condition "replay-flag", and a sample rate of 1.0
- **AND** feature flag "replay-flag" is not enabled for the user
- **WHEN** the client captures an event named "error"
- **THEN** session recording should be active

### Requirement: Event leg

A client-captured event SHALL satisfy a group's event leg when its name equals the `name` of a
configured `events` entry **and** that entry's `properties` filters pass against the event (see
"Property filter semantics"). An entry with no `properties`, or an empty list, SHALL match on name
alone. When a group lists the same event name more than once, the entries SHALL be a disjunction:
the leg is satisfied when any one of them matches. Events are observed as they pass through the
capture pipeline, after the before-send hook, exactly as the V1 event trigger in
`session-replay-ingestion-controls` observes them.

The SDK's own `$feature_flag_called` report of a flag leg's flag (see "Flag leg") is a
client-captured event too, so it SHALL satisfy an event leg that names `$feature_flag_called`. For
example, a group with match type `any`, an event leg on `$feature_flag_called`, and a flag leg whose
flag is `false` activates: the flag leg fails, but the report of the `false` value satisfies the
event leg.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:474-509`: per-group
`checkEventTriggerConditions`, then "Treat same-name entries as a disjunction", "An entry with no
properties is treated as an unconditional match", `matchTriggerPropertyFilters(t.properties,
event.properties, personProperties)`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9315`
("blocks event trigger activation when per-event property filters fail"), `:9354` ("treats
multiple same-name event entries as a disjunction of property filters"), `:9402` ("does not
activate when all same-name event clauses fail");
`packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:356-410` (`describe('Event
trigger property evaluation')`).

The own-report rule is decision-based; no merged test covers it. Merged code passes the report to the trigger matcher like any other captured event: posthog-js `origin/main` `1047cd7a18` captures it through the client (`packages/browser-common/src/feature-flags.ts:1905`), emits `eventCaptured` for every capture (`packages/browser/src/posthog-core.ts:2262`), and the recorder matches by name (`packages/browser-common/src/replay/recording-strategies.ts:251-253`, `:481`); posthog-ios `origin/main` `08ba80f8e6` invokes `onEventCaptured` for each queued event (`PostHog/PostHogSDK.swift:2907`), which replay forwards to V1 and group matching (`PostHog/Replay/PostHogReplayIntegration.swift:240-243`); posthog-android `origin/main` `1e5456b1e3` forwards each queued event to the replay handler (`posthog/src/main/java/com/posthog/PostHog.kt:1538-1540`).

#### Scenario: An event leg activates its group
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "checkout_started" and a sample rate of 1.0
- **AND** session recording is not active because no group has activated
- **WHEN** the client captures an event named "checkout_started"
- **THEN** session recording should be active

#### Scenario: An event leg with failing property filters does not activate
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "purchase" filtered on event property "amount" greater than 100, and a sample rate of 1.0
- **WHEN** the client captures an event named "purchase" with property "amount" set to 50
- **THEN** session recording should not be active
- **WHEN** the client captures an event named "purchase" with property "amount" set to 200
- **THEN** session recording should be active

#### Scenario: Same-name event entries are a disjunction
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with two event conditions named "purchase": one filtered on event property "amount" greater than 100 and one filtered on person property "plan" equal to "vip"
- **AND** the current person has property "plan" set to "vip"
- **WHEN** the client captures an event named "purchase" with property "amount" set to 50
- **THEN** session recording should be active

#### Scenario: The SDK's own flag-called report satisfies an event leg
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with match type "any", event condition "$feature_flag_called", boolean flag condition "replay-flag", and a sample rate of 1.0
- **WHEN** a flags response arrives in which feature flag "replay-flag" is evaluated as false for the user
- **THEN** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "false"
- **AND** session recording should be active

### Requirement: URL leg (URL-capable SDKs)

The current URL SHALL satisfy a group's URL leg when it matches any of the group's `urls` regex
patterns. The leg is evaluated when the config is read and on each navigation, and its activation
persists for the session like the event leg's.

This requirement applies only to SDKs with a URL / navigation concept (for example the browser SDK).
SDKs without URLs match the same patterns against screen names instead; see "Screen leg (mobile)".

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:436-453`: per-group
`checkUrlTriggerConditions` with the group-level property check; `triggerMatching.ts:364`:
`URLTriggerMatching.checkUrlTriggerConditions`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9183`
("matchType all requires ALL conditions to match before triggering" — the URL leg is the second
condition).

#### Scenario: A matching URL activates a group
- **GIVEN** a URL-capable SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "/checkout" and a sample rate of 1.0
- **AND** session recording is not active
- **WHEN** the current URL changes to one matching "/checkout"
- **THEN** session recording should be active

### Requirement: Screen leg (mobile)

A mobile SDK SHALL evaluate a group's `urls` patterns against the `$screen_name` property of
captured `$screen` events: the leg is satisfied when a captured `$screen` event's `$screen_name`
matches any of the group's regex patterns. A `$screen` event without a `$screen_name` SHALL NOT
satisfy the leg. The screen leg is the mobile reading of the URL leg; a group's `urls` therefore
have one meaning on every platform (where the user is), and the UI does not need a mobile-specific
condition kind.

This requirement applies only to SDKs without a URL concept that capture `$screen` events
(`posthog-ios`, `posthog-android`, and hybrid SDKs over them).

Reference: no posthog-js analog (web has URLs). posthog-ios `feat/replay-v2-trigger-groups`
`23ffc5a905` `PostHog/Replay/PostHogTriggerGroupsEvaluator.swift:89-97` matches
`eventProperties["$screen_name"]` of a `$screen` event against `conditions.urls`. Lines `:95-96`
also gate the screen leg with the group-level filters against the event's properties, which
diverges from the URL leg in posthog-js and changes to match "Group-level property filters".

Covering test: No posthog-js test on `origin/main` covers this; decision-based (mobile adaptation
with no js analog; contract C8/C9 context, iOS `:89-97`).

#### Scenario: A screen leg activates on `$screen_name`
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **AND** session recording is not active
- **WHEN** the client captures a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **THEN** session recording should be active

#### Scenario: A screen event without a screen name does not activate the leg
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **WHEN** the client captures a "$screen" event with no "$screen_name" property
- **THEN** session recording should not be active

### Requirement: Remembered screen (mobile)

A mobile SDK has no current URL to read, so it SHALL remember the screen of the latest captured
`$screen` event and check it against the screen legs at the points below. Each check SHALL use the
rules of a live `$screen` event: the patterns of "Screen leg (mobile)", and the group-level filters
with no event properties and the current stored person properties (see "Group-level property
filters").

1. **Remember every screen.** The SDK SHALL remember the screen of every captured `$screen` event,
   also while the application has stopped replay, while no trigger group is loaded, and before
   replay is installed.
2. **Check a new session once.** When the session id changes, the SDK SHALL check the new session
   against the remembered screen once, before the recording decision for that session.
3. **A screen event that changes the session.** When a `$screen` event itself changes the session
   id, the SDK SHALL check the new session against that event's own screen only, never against the
   screen the application left.
4. **Check on an explicit start.** `startSessionRecording()` SHALL check a remembered screen that
   no group was checked against, once per `$screen` event.
5. **Do not repeat a live check.** A screen that was evaluated live, when its `$screen` event was
   captured, SHALL NOT be checked again in the same session by an explicit start or by a later
   event.
6. **Check on every load of trigger groups.** Every load of trigger groups from the remote config,
   the first load and each reload, SHALL check the remembered screen against the loaded groups for
   the current session, before the recording decision. This check also covers a screen that was
   evaluated live. A feature flags reload is not a load of trigger groups.
7. **No check while stopped.** None of these checks SHALL run while the application has stopped
   replay (see "Explicit stop and start"); the next explicit start runs the check.

A match found by one of these checks is stored like a live screen match (see "Group activation
lasts for the session").

Difference from web that remains: a screen that was evaluated live and did not match is not
checked again when the person properties change inside one session, except through rule 6. The
browser SDK reads the live page URL on each check, skips a URL it already checked, and forgets
that URL when the recorder stops, so it checks the same URL again after a recorder restart.

This requirement applies only to SDKs without a URL concept that capture `$screen` events
(`posthog-ios`, `posthog-android`, and hybrid SDKs over them).

Reference: mobile-only and decision-based, with no posthog-js reference. It stands in for the web
URL check: posthog-js `origin/main` `f05a993f9d`
`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:2004` calls
`checkUrlTriggers` on recorder emissions; `recording-strategies.ts:428-455` checks every group with
the group-level filters and no event properties; `triggerMatching.ts:370` reads the live URL
(`getTargetingUrl`), `:377-380` skips a URL that was already checked, and `:402-404` forgets it on
`stop()`. A mobile SDK has no live URL to read between `$screen` events, so the remembered screen
takes its place.

Covering test: No posthog-js test on `origin/main` covers this; decision-based (mobile adaptation
with no js analog).

#### Scenario: A screen captured while the application stopped replay is remembered
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **AND** the application has called `stopSessionRecording()`
- **WHEN** the client captures a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **THEN** session recording should not be active
- **WHEN** the application calls `startSessionRecording()`
- **THEN** session recording should be active

#### Scenario: A screen captured before trigger groups load is remembered
- **GIVEN** a mobile SDK with session replay enabled and no remote config loaded
- **WHEN** the client captures a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **AND** the remote config then sets `version` to 2 and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **THEN** session recording should be active

#### Scenario: A new session is checked against the remembered screen
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **WHEN** the session id rotates to a new session and no "$screen" event is captured
- **THEN** session recording should be active for the new session

#### Scenario: The new-session check uses the current person properties
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout", group-level filter on person property "plan" equal to "vip", and a sample rate of 1.0
- **AND** the current person has property "plan" set to "free"
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **AND** session recording is not active
- **WHEN** the person property "plan" is set to "vip"
- **THEN** session recording should still not be active
- **WHEN** the session id rotates to a new session
- **THEN** session recording should be active for the new session

#### Scenario: A screen event that changes the session is checked against its own screen
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **WHEN** the client captures a "$screen" event with "$screen_name" set to "HomeScreen" and that capture rotates the session id
- **THEN** session recording should not be active for the new session

#### Scenario: An explicit start checks a remembered screen once
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **AND** the application has called `stopSessionRecording()`
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **WHEN** the application calls `startSessionRecording()`
- **THEN** the remembered screen should be checked against the group once
- **WHEN** the application calls `stopSessionRecording()` and then `startSessionRecording()` in the same session
- **THEN** the remembered screen should not be checked again

#### Scenario: A screen evaluated live is not checked again by a start
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout", group-level filter on person property "plan" equal to "vip", and a sample rate of 1.0
- **AND** the current person has property "plan" set to "free"
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **WHEN** the person property "plan" is set to "vip"
- **AND** the application calls `stopSessionRecording()` and then `startSessionRecording()` in the same session
- **THEN** session recording should not be active

#### Scenario: A reload of trigger groups checks the remembered screen
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Settings" and a sample rate of 1.0
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **AND** session recording is not active
- **WHEN** the remote config is reloaded and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **THEN** session recording should be active

#### Scenario: A feature flags reload does not check the remembered screen
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Checkout", group-level filter on person property "plan" equal to "vip", and a sample rate of 1.0
- **AND** the current person has property "plan" set to "free"
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **WHEN** the person property "plan" is set to "vip"
- **AND** feature flags reload without a load of trigger groups
- **THEN** session recording should not be active

#### Scenario: No remembered-screen check runs while the application stopped replay
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "Settings" and a sample rate of 1.0
- **AND** the application has called `stopSessionRecording()`
- **AND** the client has captured a "$screen" event with "$screen_name" set to "CheckoutScreen"
- **WHEN** the remote config is reloaded and configures a trigger group with URL condition matching "Checkout" and a sample rate of 1.0
- **AND** the session id rotates to a new session
- **THEN** the group should not be activated
- **AND** session recording should not be active
- **WHEN** the application calls `startSessionRecording()`
- **THEN** session recording should be active

### Requirement: Flag leg

A group's `flag` leg SHALL be satisfied by the following rules, applied to the resolved flag
value. When the value is a boolean, the leg is satisfied by `true` and not by `false`, whether or
not the leg configures a variant. When the value is a string, a `{ flag, variant }` object is
satisfied only when the value equals that variant, and a flag key with no variant is satisfied by
any non-empty string. A missing flag is not satisfied, and a quota-limited response is handled as
for the V1 linked flag. Unlike the V1 linked flag in `session-replay-ingestion-controls`, a boolean
`true` satisfies a leg that configures a variant. This can occur when a flag changes from
multivariate to boolean after the group was saved, because nothing clears the stored variant, or
when the Team API stores a variant for a flag that is not multivariate. The leg is then satisfied
for every user the flag returns `true` for, including users outside the originally configured
variant. This is a deliberate fail-open choice that matches the shipped SDKs. The SDK SHALL read
the flag value from the loaded flags. The leg is re-evaluated when feature flags change.

The SDK SHALL report each flag that a group's flag leg names as called, by every rule of "Linked
feature flag gating" in `session-replay-ingestion-controls`: the ordinary flag-called path and the
switch for flag-called events, the value and no-value rules (with the exception to
`feature-flag-called-tracker`), no skipped flag key, the order after the committed `/flags` state,
the second event on a changed value, the `reset()` SHOULD, the MAY to skip the report during a
failed or stale flags load, and the exposure effect. The flag-leg
report differs from the V1 report only as follows:

- The SDK SHALL report each distinct flag once per evaluation, not once per group. Events cannot
  show this: the tracker dedupe collapses a repeated report of the same value, so no scenario
  covers it.
- A `{ flag, variant }` leg whose flag has a boolean value SHALL be reported with that value. The
  mobile V1 exception does not apply to flag legs.
- posthog-ios and posthog-android SHALL report the flag legs on each path where they report the V1
  linked flag: the cached config at start-up, the remote config, and the `/flags` response. As for
  the V1 linked flag, the report at start-up sends nothing on posthog-ios and posthog-android. This
  holds also when the app has replay off locally. The report does not match the leg, activate a
  group, or start recording.
- The V1 `linkedFlag` is not applied under trigger groups (see "Ignore the V1 gating fields under
  trigger groups"), and the SDK SHALL NOT report it.
- In a hybrid SDK, the layer that owns the replay gating decision for the groups reports the flag
  legs (see "Hybrid (multi-layer) SDK ingestion controls" in `session-replay-ingestion-controls`,
  and "Hybrid SDKs").

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `66c908867a1d6ed86448c9f749360892df3756b1`
(`packages/browser-common/src/replay/trigger-matching.ts:611` constructs a `LinkedFlagMatching`
for the group matcher and `:630` feeds it `linkedFlag: group.conditions.flag`, so the group reuses
the V1 matcher unchanged; the matcher reads the flag from the `variants` map that `onFeatureFlags`
passes to its callback, `:477-501`). `@posthog/browser` builds the same group strategy
(`packages/browser-next/src/products/session-recording/recorder.ts:304-305`).

The report is decided, not taken from posthog-js. posthog-js and `@posthog/browser` at that SHA
send no event for a flag leg: no code under `packages/browser-common/src/replay/`,
`packages/browser/src/extensions/replay/` or `packages/browser-next/src/products/session-recording/`
calls `getFeatureFlag` or `isFeatureEnabled`, the reads that send `$feature_flag_called`. The spec
treats that as a gap. No merged SDK code ships this report for trigger groups yet; posthog-ios and
posthog-android report the V1 `linkedFlag` only (`PostHog/PostHogRemoteConfig.swift:402-456`,
`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295`, read at the SHAs given
in "Linked feature flag gating"). The order after the committed `/flags` state follows
PostHog/posthog-ios#1140 and PostHog/posthog-android#1013, which fix it for the V1 report. The rest
of the requirement is decision-based, and no merged test covers it.

The boolean value with a configured variant: posthog-js `origin/main` `66c908867a1d6ed86448c9f749360892df3756b1`
(`packages/browser-common/src/replay/trigger-matching.ts:483-484`) checks
`isBoolean(variantForFlagKey)` before it compares `linkedVariant`, so a boolean value decides the
match whatever variant is configured.
posthog-android `origin/main` `2096bec46`
(`posthog/src/main/java/com/posthog/internal/replay/PostHogTriggerGroupsEvaluator.kt:325`,
`is Boolean -> value`) and posthog-ios `origin/main` `e0a11adb99`
(`PostHog/Replay/PostHogTriggerGroupsEvaluator.swift:260-261`) do the same. The V1 linked flag
differs across SDKs. posthog-js V1 uses the same `LinkedFlagMatching`, so a boolean `true` matches.
posthog-android `origin/main` `f7c80566f5`
(`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:272-273`), posthog-ios
`origin/main` `c9f13f9d64` (`PostHog/PostHogRemoteConfig.swift:429-430`), and posthog-react-native
at posthog-js `origin/main` `c281db5217` (`packages/react-native/src/posthog-rn.ts:1204`) require
the V1 value to equal the variant string, so a boolean `true` does not satisfy a V1 `{ flag, variant }`. The flags
service also resolves the analogous flag-dependency filter the other way: a string filter never
matches a boolean value (posthog `origin/master` `9b690de036`,
`rust/feature-flags/src/flags/flag_matching_utils.rs:910-911`). At the same ref, the Team API
accepts a `variant` on a group flag without a check of the flag type
(`posthog/api/team/session_recording_settings.py:219-230`). Why the case is
reachable, at posthog `origin/master` `fa4a501d8c`: the flags service returns boolean `true` only
for a match with no variant (`rust/feature-flags/src/flags/flag_matching.rs:139-143`), variant
rollout percentages must sum to 100 (`products/feature_flags/backend/filters_validation.py:82-88`),
and the UI offers a variant only for a multivariate flag
(`frontend/src/lib/components/IngestionControls/triggers/FlagTrigger/VariantSelector.tsx:63`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:97`
("should create matcher with feature flag" — boolean form). The `{ flag, variant }` form inside a
group: No posthog-js test on `origin/main` covers this; decision-based (the source reuses
`LinkedFlagMatching`, whose variant handling the V1 requirement already covers). Boolean `true`
with a configured variant: No posthog-js test on `origin/main` covers this; source only.
posthog-android `origin/main` `f7c80566f5`
(`posthog/src/test/java/com/posthog/internal/replay/PostHogTriggerGroupsEvaluatorTest.kt:275-282`)
and posthog-ios `origin/main` `c9f13f9d64`
(`PostHogTests/PostHogTriggerGroupsEvaluatorTests.swift:287-295`) cover it ("flag leg with variant
matches the variant or a boolean true").

#### Scenario: A boolean flag leg activates a group
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: A flag leg with a variant must match the variant
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with flag condition "replay-flag" variant "test" and a sample rate of 1.0
- **AND** feature flag "replay-flag" resolves to variant "control" for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: A boolean true flag value satisfies a flag leg with a variant
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with flag condition "replay-flag" variant "test" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: One group's flag leg is reported as called
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: A variant flag leg whose flag has a boolean value is reported with that value
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with flag condition "replay-flag" variant "test" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "replay-flag" with value "true"

#### Scenario: Two groups that name two flags produce one report each
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group "A" with boolean flag condition "flag-a" and a sample rate of 1.0
- **AND** the remote config configures a trigger group "B" with boolean flag condition "flag-b" and a sample rate of 1.0
- **AND** feature flag "flag-a" is enabled for the user
- **AND** feature flag "flag-b" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "flag-a"
- **AND** exactly one event named "$feature_flag_called" should be enqueued for flag "flag-b"

#### Scenario: A disabled client-level feature flag event setting suppresses the flag leg report
- **GIVEN** session replay is enabled
- **AND** the client-level feature flag event setting is disabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: A flag leg with no value sends no event
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** the loaded feature flags contain no value for "replay-flag"
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active
- **AND** no event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: Mobile reports a flag leg with replay off locally
- **GIVEN** the SDK is initialized with token "test-token" and session replay disabled in local config
- **AND** the application has not called `startSessionRecording()`
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "session-replay-flag" and a sample rate of 1.0
- **WHEN** a flags response arrives in which feature flag "session-replay-flag" is enabled for the user
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "session-replay-flag"
- **AND** a "$feature_flag_called" event should be enqueued for flag "session-replay-flag" with value "true"
- **AND** session recording should not be active

#### Scenario: Repeated recording decisions send no further event
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "replay-flag" and a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **AND** the SDK resolves whether to record the current session again without a flags load
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "replay-flag"

#### Scenario: The V1 linked flag is not reported under trigger groups
- **GIVEN** session replay is enabled
- **AND** the remote config sets the trigger configuration version to 2
- **AND** the remote config configures a trigger group with boolean flag condition "group-flag" and a sample rate of 1.0
- **AND** the remote config also sets V1 linked flag "v1-flag"
- **AND** feature flag "group-flag" is enabled for the user
- **AND** feature flag "v1-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "group-flag"
- **AND** no event named "$feature_flag_called" should be enqueued for flag "v1-flag"

### Requirement: Group-level property filters

When a group configures `conditions.properties`, the SDK SHALL evaluate those filters before an
event leg or URL/screen leg activates the group, and SHALL NOT activate the group through that leg
while they fail. The filters SHALL NOT gate a flag leg or a group with no event, URL, or flag
conditions (see "A group with no conditions activates at once"). For an event-leg
activation the filters SHALL be evaluated against the captured event's properties (and the stored
person properties). For a URL-leg or screen-leg activation the filters SHALL be evaluated with no
event properties: `type: person` filters read the stored person properties and work as usual, a
positive filter on an event property never matches, and a negative filter (`is_not`,
`not_icontains`, `not_regex`) on an event property matches because the property is absent. Group-
level filters and an event entry's own `properties` are both required for an event-leg activation.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:669-679`:
`_checkGroupLevelProperties(matcher, eventProperties)` with the stored person properties;
`:479-482`: event leg passes `event.properties`; `:442-445`: URL leg passes `undefined`; the
flag callback at `:689-696` does not check them; `triggerMatching.ts:582-589` builds an
`AlwaysActivatedTriggerMatching` for a group with no events, URLs, or flag, and the class at
`:200-207` returns activated with no filter). The `_checkGroupLevelProperties` calls are at `:443`
and `:480` at `480395c443` (`:447` and `:484` at `eb2f69258`). No posthog-js test on `origin/main`
covers a flag-only or conditionless group with `properties`; source only.

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9451`
("blocks trigger activation when group-level property filters fail"), `:9490` ("checks both
group-level and per-event properties (both must pass)"). The URL leg with no event properties: No
posthog-js test on `origin/main` covers this; decision-based (contract C9; `recording-strategies.ts:443`
passes `undefined`).

#### Scenario: A group-level filter gates an event activation
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "$exception", group-level filter on person property "plan" equal to "vip", and a sample rate of 1.0
- **AND** the current person has property "plan" set to "free"
- **WHEN** the client captures an event named "$exception"
- **THEN** session recording should not be active
- **WHEN** the current person's property "plan" changes to "vip" and the client captures an event named "$exception"
- **THEN** session recording should be active

#### Scenario: A group-level person filter gates a URL or screen activation
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with a URL condition matching "Checkout", group-level filter on person property "plan" equal to "vip", and a sample rate of 1.0
- **AND** the current person has property "plan" set to "free"
- **WHEN** the current URL or screen name changes to one matching "Checkout"
- **THEN** session recording should not be active

#### Scenario: A positive event filter never matches a URL or screen activation
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with a URL condition matching "Checkout", group-level filter on event property "amount" greater than 100, and a sample rate of 1.0
- **WHEN** the current URL or screen name changes to one matching "Checkout"
- **THEN** session recording should not be active

#### Scenario: Group-level filters do not gate a flag leg
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group whose only condition is boolean flag "replay-flag", with group-level filter on person property "plan" equal to "vip" and a sample rate of 1.0
- **AND** the current person has property "plan" set to "free"
- **AND** feature flag "replay-flag" is enabled for the user
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be active

#### Scenario: Group-level filters do not gate a group with no conditions
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with no events, URLs, or flag, a group-level filter on person property "plan" equal to "vip", and a sample rate of 1.0
- **AND** the current person has property "plan" set to "free"
- **WHEN** the SDK resolves whether to record the current session before any event is captured
- **THEN** session recording should be active

#### Scenario: A negative event filter matches a URL or screen activation
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with a URL condition matching "Checkout", group-level filter on event property "country" not equal to "EU", and a sample rate of 1.0
- **WHEN** the current URL or screen name changes to one matching "Checkout"
- **THEN** session recording should be active

### Requirement: Property filter semantics

A property filter list SHALL match only when every filter matches (implicit AND); an absent or
empty list SHALL match. Each filter SHALL be read as `key`, `type` (`event` or `person`), an
optional `operator`, and `value`. A `type: person` filter SHALL read the SDK's stored person
properties (the properties set through identify / person-property APIs); any other type SHALL read
the event's properties. `operator` SHALL default to `exact`. The supported operators SHALL be
`exact`, `is_not`, `icontains`, `not_icontains`, `regex`, `not_regex`, `gt`, and `lt`; an unknown
operator SHALL NOT match. The SDK SHALL check the property's absence before anything else: when
the property is missing or `null`, the filter SHALL match if its operator is one of the negative
operators `is_not`, `not_icontains`, or `not_regex`, and SHALL NOT match otherwise, whatever the
filter's `value`. Only for a present property SHALL an unknown operator, or a filter whose `value`
is missing or `null`, fail to match. Values SHALL be normalized to string arrays: a
scalar becomes a one-element array and each element is converted to a string. A filter `value`
array MAY hold strings, numbers, and Booleans in any mix; the SDK SHALL convert each element the
way it converts a scalar of that type, and SHALL NOT skip the filter or its group because an
element is not a string. For the positive
operators `exact`, `icontains`, `regex`, `gt`, and `lt`, the filter SHALL match when any property
element matches any filter value. For the negative operators `is_not`, `not_icontains`, and
`not_regex`, the filter SHALL match only when every property element fails to match every filter
value, so one match rejects. `exact` and `is_not` SHALL compare the strings for equality, `icontains`
and `not_icontains` SHALL compare them case-insensitively, and `regex` and `not_regex` SHALL test the
property string against the filter value as a pattern. "Regex patterns use the platform
engine" defines the dialect and the result of a pattern that fails to compile. `gt` and `lt` SHALL parse both the property
value and the filter value with JavaScript `parseFloat` semantics and compare the numbers; a
property value that does not parse SHALL NOT match, and a filter value that does not parse never
matches either.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser-common/src/utils/property-utils.ts:30`: `NEGATIVE_OPERATORS`; `:36-72`:
`matchTriggerPropertyFilters` — `every`, `type === 'person' ? personProperties :
eventProperties`, default `exact`; `:53-55` returns `NEGATIVE_OPERATORS.has(operator)` for a
missing or null property before the operator lookup and the filter-value check; then unknown
operator returns false, missing filter value returns false, `.map(String)` string-array
normalization at `:57-70`, then `propertyComparisons[operator](targetValues, actualValues)`). These
lines are unchanged at `origin/main` `b4bbe65d55`. The comparators are
`packages/core/src/surveys/property-matching.ts:29-46` at `480395c443`: `exact` / `regex` /
`icontains` use `values.some(... targets.some(...))`; `is_not` / `not_regex` / `not_icontains` use
`values.every(... targets.every(...))`; `icontains` and `not_icontains` lower-case both sides;
`gt` / `lt` apply `parseFloat` with an `!isNaN` guard on the property value. The matcher is called
from `recording-strategies.ts:498` (per-event filters) and `:678` (group-level filters); the
behavior is unchanged at `eb2f69258`. No posthog-js test on `origin/main` covers a negative
operator over a list, a `gt` or `lt` string-versus-number case, a non-numeric `gt` value, or a
filter `value` array that holds numbers or Booleans; source only. The matcher's own filter type
declares the array as `(string | number | boolean)[]` (`property-utils.ts:13`) and `:67` converts
each element with `.map(String)`; the config type at
`packages/browser-common/src/types/remote-config.ts:32` still declares `string[]` and is narrower
than what the matcher accepts. Person properties come from
`$stored_person_properties` (`recording-strategies.ts:493`, `:677`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:152-353`
(`describe('matchTriggerPropertyFilters')`: exact, person, icontains, gt, regex, AND of filters,
OR within a value array, missing property, `is_not` / `not_icontains` / `not_regex` on a missing or
null property, default operator, array properties).

#### Scenario: Filters are ANDed and read the right property source
- **GIVEN** a trigger group with filters on event property "amount" greater than 100 and person property "plan" equal to "vip"
- **AND** the current person has property "plan" set to "vip"
- **WHEN** the filters are evaluated against an event with property "amount" set to 200
- **THEN** the filters should match
- **WHEN** the filters are evaluated against an event with property "amount" set to 50
- **THEN** the filters should not match

#### Scenario: A missing property matches only a negative operator
- **GIVEN** a trigger group with a filter on event property "country" not equal to "EU"
- **AND** a second trigger group with a filter on event property "country" equal to "US"
- **WHEN** the filters are evaluated against an event with no "country" property
- **THEN** the first group's filter should match
- **AND** the second group's filter should not match

#### Scenario: Absence is checked before the filter value
- **GIVEN** a trigger group with a filter on event property "country" with operator `is_not` and no value
- **WHEN** the filter is evaluated against an event with no "country" property
- **THEN** the filter should match
- **WHEN** the filter is evaluated against an event with property "country" set to "US"
- **THEN** the filter should not match

#### Scenario: A positive operator matches any element of a list
- **GIVEN** a trigger group with a filter on event property "tags" equal to the list "beta", "vip"
- **WHEN** the filters are evaluated against an event with property "tags" set to the list "vip", "eu"
- **THEN** the filter should match

#### Scenario: A numeric filter list matches a scalar number
- **GIVEN** a trigger group with a filter on event property "amount" equal to the list of numbers 100, 200
- **WHEN** the filters are evaluated against an event with property "amount" set to the number 200
- **THEN** the filter should match
- **WHEN** the filters are evaluated against an event with property "amount" set to the number 300
- **THEN** the filter should not match

#### Scenario: A negative operator rejects when any value matches
- **GIVEN** a trigger group with a filter on event property "country" with operator `is_not` and the list "EU", "US"
- **WHEN** the filters are evaluated against an event with property "country" set to "EU"
- **THEN** the filter should not match
- **WHEN** the filters are evaluated against an event with property "country" set to "UK"
- **THEN** the filter should match

#### Scenario: not_icontains is case-insensitive over an array property
- **GIVEN** a trigger group with a filter on event property "tags" with operator `not_icontains` and value "beta"
- **WHEN** the filters are evaluated against an event with property "tags" set to the list "vip", "Beta-2"
- **THEN** the filter should not match
- **WHEN** the filters are evaluated against an event with property "tags" set to the list "vip", "eu"
- **THEN** the filter should match

#### Scenario: gt and lt compare numbers
- **GIVEN** a trigger group with a filter on event property "amount" greater than "100"
- **WHEN** the filters are evaluated against an event with property "amount" set to "9"
- **THEN** the filter should not match
- **WHEN** the filters are evaluated against an event with property "amount" set to 200
- **THEN** the filter should match
- **GIVEN** a trigger group with a filter on event property "amount" less than "100"
- **WHEN** the filters are evaluated against an event with property "amount" set to 9
- **THEN** the filter should match

#### Scenario: A property value that does not parse as a number never matches gt
- **GIVEN** a trigger group with a filter on event property "amount" greater than "100"
- **WHEN** the filters are evaluated against an event with property "amount" set to "abc"
- **THEN** the filter should not match

### Requirement: Regex patterns use the platform engine

The SDK SHALL compile every regex pattern of a trigger group — a `regex` or `not_regex` filter
value, and a `urls` pattern — with the regex engine of its platform. This capability does not
define a common regex dialect, so a pattern can compile on one platform and fail to compile on
another: for example, a leading inline flag such as `(?i)` does not compile in JavaScript and
compiles in the engines the iOS and Android SDKs use. Authors SHOULD keep to the syntax that is
common to the platforms they target. A pattern that fails to compile SHALL NOT raise an error into
the host application.

For a present property, a `regex` or `not_regex` filter value that fails to compile SHALL count as
a pattern that does not match: `regex` SHALL NOT match on that value, and `not_regex` SHALL match
on it. A missing or `null` property keeps the absence rule of "Property filter semantics", whatever
the pattern.

The SDK SHALL skip a `urls` pattern that fails to compile and SHALL keep the group, its other
patterns, and its other legs. The leg stays configured, so the skipped pattern never matches, and a
group whose only pattern fails to compile never satisfies its URL or screen leg. The SDK SHALL keep
evaluating the other patterns of the group and the other groups, and SHOULD log the skipped
pattern. The server validates a `urls` pattern with Python `re.compile`, which accepts patterns
such as `(?i)checkout` that JavaScript rejects, so a config that the server accepted can carry a
pattern that fails to compile on the client. posthog-js currently throws from its URL check for
such a pattern (`triggerMatching.ts:115`): the error leaves the recorder's first emitted event, so
the recorder does not start and no group records, also a group with no conditions. This is a
defect, not a platform difference, and SDKs SHALL NOT copy it.

This requirement applies to all replay-capable SDKs.

Reference (filters): posthog-js `origin/main` `f05a993f9d`
(`packages/core/src/surveys/property-matching.ts:5-12`: `isValidRegex` catches the `new RegExp`
error; `:14-24`: `isMatchingRegex` returns false for a pattern that is not valid; `:31`: `regex` is
`values.some(... targets.some(isMatchingRegex))`; `:32`: `not_regex` is
`values.every(... targets.every(!isMatchingRegex))`).

Reference (`urls`): decision-based. posthog-js `origin/main` `f05a993f9d` skips the pattern only
when it reads the config: `packages/browser/src/extensions/replay/external/triggerMatching.ts:262-270`
(`_compileRegexCache`) logs "Invalid URL trigger regex pattern" and does not cache it. The defect:
`sessionRecordingUrlTriggerMatches` (`:107`) compiles a pattern that is not in the cache again
at `:115` (`compiledRegexCache?.get(trigger.url) ?? new RegExp(trigger.url)`), which throws;
`checkUrlTriggerConditions` sets the last checked URL at `:380` and calls it at `:395` with no
catch; `recording-strategies.ts:428-458` (`checkUrlTriggers`, per-group loop at `:441-457`) has no
catch; `lazy-loaded-session-recorder.ts:2004-2009` calls it from `onRRwebEmit` with no catch. In
`packages/rrweb/rrweb/src/record/index.ts`, `wrappedEmit` calls `emit` with no catch
(`:499-501`), `takeFullSnapshot` emits the Meta event inside a try with only a finally (`:714-725`,
`:853-855`), `init` runs `takeFullSnapshot` (`:1192-1197`), and when the document is already
interactive `record` calls `init` at `:1218-1219` inside the try whose catch at `:1277-1282` sets
`stopped` and only warns. Server: PostHog/posthog `origin/master` `8cc1cfd0ae`
`posthog/api/team/session_recording_settings.py:206-211` validates each `urls` pattern with
`re.compile`.

Covering test: posthog-js `packages/core/src/surveys/property-matching.spec.ts:84-87` ("treats
invalid regexes as non-matches before applying negative quantifiers") and `:27-30` ("returns false
for invalid regular expressions") cover the filter result.
`packages/browser/src/__tests__/extensions/replay/checkUrlTriggerConditions.test.ts:408-419`
("omits invalid trigger regex from the configuration cache") covers only the cache omission. No
posthog-js test on `origin/main` covers a URL check against a pattern that fails to compile, or the
`(?i)` case; source only. The `urls` rule is decision-based: no posthog-js test covers a pattern
that fails to compile at match time.

#### Scenario: A filter pattern that fails to compile does not match
- **GIVEN** a trigger group with a filter on event property "path" with operator `regex` and value "["
- **AND** a second trigger group with a filter on event property "path" with operator `not_regex` and value "["
- **WHEN** the filters are evaluated against an event with property "path" set to "/checkout"
- **THEN** the first group's filter should not match
- **AND** the second group's filter should match
- **AND** no error should reach the host application

#### Scenario: An inline-flag filter pattern follows the platform engine
- **GIVEN** a trigger group with a filter on event property "path" with operator `regex` and value "(?i)checkout"
- **AND** a second trigger group with a filter on event property "path" with operator `not_regex` and value "(?i)checkout"
- **WHEN** the filters are evaluated against an event with property "path" set to "/Checkout"
- **THEN** on an SDK whose regex engine compiles "(?i)checkout", the first group's filter should match and the second group's filter should not match
- **AND** on an SDK whose regex engine does not compile "(?i)checkout", the first group's filter should not match and the second group's filter should match

#### Scenario: A URL or screen pattern that fails to compile is skipped and the group is kept
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL conditions matching "[" and "Checkout" and a sample rate of 1.0
- **WHEN** the current URL or screen name changes to one matching "Checkout"
- **THEN** session recording should be active
- **AND** no error should reach the host application

#### Scenario: A group whose only URL or screen pattern fails to compile stays pending
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "[" and a sample rate of 1.0
- **WHEN** the current URL or screen name changes to "["
- **THEN** session recording should not be active
- **AND** the SDK should stay in the trigger group model
- **AND** no error should reach the host application

#### Scenario: An inline-flag URL or screen pattern follows the platform engine
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "(?i)checkout" and a sample rate of 1.0
- **WHEN** the current URL or screen name changes to one containing "Checkout"
- **THEN** on an SDK whose regex engine compiles "(?i)checkout", session recording should be active
- **AND** on an SDK whose regex engine does not compile "(?i)checkout", session recording should not be active
- **AND** no error should reach the host application

#### Scenario: A pattern that fails to compile does not stop another group from recording
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group named "Checkout" with URL condition matching "(?i)checkout" and a sample rate of 1.0
- **AND** a trigger group named "Always" with no conditions and a sample rate of 1.0
- **WHEN** the recorder starts and the current URL or screen name changes to one containing "Checkout"
- **THEN** session recording should be active
- **AND** no error should reach the host application

### Requirement: Group activation lasts for the session

The SDK SHALL store each group's event, URL, and screen leg matches per group and per session id,
so a leg that matched once stays satisfied for the rest of that session without a second matching
event, URL, or screen, and so one group's activation never counts for another group. The SDK SHALL
NOT store a flag leg match: the flag leg SHALL be evaluated from the current flag value, so a group
whose activation depends on the flag returns to pending when the flag stops matching, and a flag
that matches again re-satisfies it. A group's activation is the combination, per its match type, of
its stored legs and the current flag leg. When the session id changes, the SDK
SHALL re-arm every group: the new session needs its own matching event, URL, screen, or flag. On
mobile, the screen of the new session can be the remembered one (see "Remembered screen
(mobile)"). Where
the SDK persists state across page loads or process restarts, the persisted activation SHALL be
keyed on the session id so it is honored only for the session it belongs to.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/triggerMatching.ts:667-676`: `activateTrigger`
persists the session id under a per-group URL or event key, "prevents cross-group contamination
and survives page reloads"; `recording-strategies.ts:600-612`: the per-group keys are cleared with
the conditional-recording persistence). The flag leg is not stored:
`triggerMatching.ts:466-467` sets `this.linkedFlagSeen = linkedFlagMatches` on every flag
response, `:427-428` reads it for the status, and `activateTrigger` at `:664-676` persists only the
URL and event keys.

Covering test: No posthog-js test on `origin/main` covers this; decision-based (the V1 rotation
tests do not cover groups; the per-group persistence key is source only). No posthog-js test on
`origin/main` covers a flag leg that stops matching; source only.

#### Scenario: Activation is re-armed on a new session
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "checkout_started" and a sample rate of 1.0
- **AND** an event named "checkout_started" has activated the group for the current session
- **WHEN** the session id rotates to a new session
- **THEN** session recording should not be active until the client captures "checkout_started" again

#### Scenario: A flag leg follows the current flag value
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group whose only condition is boolean flag "replay-flag", with a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled for the user
- **AND** session recording is active
- **WHEN** feature flags reload and "replay-flag" is no longer enabled
- **THEN** the group should not be activated

#### Scenario: One group's activation does not activate another
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "A" with event condition "checkout_started" and a trigger group "B" with event condition "$exception", both with a sample rate of 1.0
- **WHEN** the client captures an event named "checkout_started"
- **THEN** group "A" should be activated
- **AND** group "B" should not be activated

### Requirement: Per-group sampling

The SDK SHALL make one sampling decision per group per session, deterministic in the session id and
the group id: the group samples the session in when
`simpleHash(sessionId + groupId) % 100 < clamp(sampleRate * 100, 0, 100)`, where `simpleHash` is
the 32-bit string hash `hash = (hash << 5) - hash + charCode; hash |= 0` over each UTF-16 code unit
of the concatenated string, returned through `Math.abs`, and `clamp` bounds the percentage to
0–100. SDKs on other platforms SHALL reproduce this arithmetic so a session falls in the same bucket
for a given group on every platform. The decision SHALL be stored for the session and re-made when
the session id changes or the group's `sampleRate` changes; a stored decision without a session id
or rate, or with a different session id or rate, SHALL NOT be reused. A rate of 0 never samples in;
a rate of 1 always samples in.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:519-588`:
`makeSamplingDecisions`; `:564`: `sampleOnProperty(sessionId + groupId, sampleRate)`; `:539-563`:
re-decide on session change, rate change, or a legacy stored value; `:576-583`: the stored
`{ sessionId, sampleRate, sampled }`. `packages/browser/src/extensions/sampling.ts:12-19`:
`simpleHash` with `Math.abs`; `:24-26`: `simpleHash(prop) % 100 < clampToRange(percent * 100, 0,
100)`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9137`
("respects sampleRate < 1.0 and samples out when triggered" — rate 0 samples out), `:9017` ("does
not reuse a sampled-in trigger group decision when sampleRate is lowered to 0"), `:9066` ("does
not reuse a trigger group decision with $name" — missing and non-numeric stored rates), `:9106`
("does not reuse a legacy sampled-out trigger group decision when sampleRate is raised to 1"). The
hash input and `Math.abs`: No posthog-js test on `origin/main` covers this; decision-based
(contract C5 pins the web arithmetic for every SDK).

#### Scenario: A sampled-out group does not record
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "test_event" and a sample rate of 0.0
- **WHEN** the client captures an event named "test_event"
- **THEN** session recording should not be active

#### Scenario: The sampling decision is stable within a session and re-made on rotation
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with a sample rate of 0.5 and no conditions
- **AND** the SDK has made the group's sampling decision for the current session id
- **WHEN** the SDK re-resolves whether to record the same session id
- **THEN** the group's sampling decision should be unchanged
- **WHEN** the session id rotates and the SDK resolves recording for the new session id
- **THEN** a fresh sampling decision should be made for the group

#### Scenario: A changed rate re-decides sampling
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with a sample rate of 1.0 and no conditions
- **AND** the group has sampled the current session in
- **WHEN** the remote config changes the group's sample rate to 0.0 and the SDK re-resolves the same session
- **THEN** the group should sample the session out

#### Scenario: The sampling bucket is the web hash of session id and group id
- **GIVEN** a session id and a group id
- **WHEN** the SDK computes the group's sampling bucket
- **THEN** the bucket should equal `simpleHash(sessionId + groupId) % 100` as posthog-js computes it, where `simpleHash` already returns `Math.abs` of the 32-bit hash
- **AND** the session should be sampled in if and only if the bucket is below `sampleRate * 100` clamped to 0–100

### Requirement: Coerce a group sample rate

A group's `sampleRate` SHALL be read as a number between 0 and 1. When the wire value is a string,
the SDK SHALL ignore surrounding whitespace and parse it as a decimal; a blank string SHALL be read
as 0. A value that is not a number after parsing (an unparseable string, `NaN`) SHALL sample the
session in, as if the rate were 1. A JSON `null` SHALL be read as 0 and sample out. A number
outside 0–1 SHALL be clamped into that range. These coercions follow the arithmetic the web SDK
applies when it multiplies the raw value by 100 and clamps the result.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/sampling.ts:25`: `clampToRange(percent * 100, 0, 100)` — a
numeric string is coerced by `* 100` with padding ignored, `'' * 100` and `null * 100` are `0`,
and an unparseable string yields `NaN`; `packages/core/src/utils/number-utils.ts:12-31`:
`clampToRange` returns `max` for a non-number and clamps the rest;
`packages/core/src/utils/type-utils.ts:64-67`: `isNumber` rejects `NaN`). posthog-ios
`feat/replay-v2-trigger-groups` `23ffc5a905` `PostHog/Replay/PostHogTriggerGroups.swift:99-106`
coerces strings this way; it reads `null` as no rate (samples in) today and changes to 0.

Covering test: posthog-js `packages/core/src/utils/number-utils.spec.ts:8-29` ("returns max when
value is not a number" for `null` and `'not-a-number'`). String and `null` rates inside a group:
No posthog-js test on `origin/main` covers this; decision-based (contract C4 pins the web
coercion for every SDK).

#### Scenario: A blank-string group rate samples out and an unparseable one samples in
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with no conditions and the sample rate `<rate>`
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should be `<state>`

  | rate              | state      |
  | `""`              | not active |
  | `" 1.0 "`         | active     |
  | `"not-a-number"`  | active     |
  | `null`            | not active |

### Requirement: Union across groups

The SDK SHALL record the session when at least one activated group has sampled it in, regardless of
any other group's state. While no activated group has sampled it in and at least one group is still
pending (configured legs not yet satisfied), the SDK SHALL NOT emit replay: posthog-js buffers and
mobile SDKs stay stopped, as the V1 event trigger allows. When every group is either not
activated with nothing pending, or activated but sampled out, the SDK SHALL NOT record. A group that
is sampled out never blocks another group that is sampled in.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/triggerMatching.ts:799-861`:
`triggerGroupsMatchSessionRecordingStatus` — `anyGroupSampled` → `sampled`, else `anyGroupPending`
→ `buffering`, else `disabled`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/triggerGroups.test.ts:463-538`
(`describe('triggerGroupsMatchSessionRecordingStatus - Union Behavior')`, "should return
$expectedStatus when $name"), `:540-567` (`describe('... - Edge Cases')`);
`packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:8915` ("tracks
multiple trigger groups with union behavior").

#### Scenario: One activated group sampled in records
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "A" with event condition "$exception" and a sample rate of 0.0, and a trigger group "B" with event condition "$pageview" and a sample rate of 1.0
- **WHEN** the client captures an event named "$exception"
- **THEN** session recording should not be active
- **WHEN** the client captures an event named "$pageview"
- **THEN** session recording should be active

#### Scenario: Every activated group sampled out does not record
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures two trigger groups with no conditions, each with a sample rate of 0.0
- **WHEN** the SDK resolves whether to record the current session
- **THEN** session recording should not be active

#### Scenario: A pending group withholds replay
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "$exception" and a sample rate of 1.0
- **WHEN** the SDK resolves whether to record the current session before "$exception" is captured
- **THEN** no replay data should be emitted
- **AND** the SDK may buffer captured activity until the group activates

### Requirement: Effective minimum duration

The SDK SHALL compute the effective minimum duration as the lowest `minDurationMs` among the groups
that are activated for the current session, whether or not those groups sampled the session in.
Pending groups and groups without a `minDurationMs` SHALL NOT contribute. When no activated group
has a `minDurationMs`, no minimum applies. The minimum is a release gate on buffered or held replay
data, exactly as the V1 "Minimum-duration buffering gate" is: it never decides whether the session
records.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:404-422`:
`getMinimumDuration` — "Only consider activated groups", lowest numeric `minDurationMs`, `null`
when none; `lazy-loaded-session-recorder.ts:631-633`: `_minimumDuration` reads it from the
strategy).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9237`
("respects minDurationMs and delays full recording until duration passes" — one group). The
lowest of several groups, and a sampled-out activated group counting: No posthog-js test on
`origin/main` covers this; decision-based (source only, `recording-strategies.ts:404-422` reads
the activation status, not the sampling result).

#### Scenario: The lowest minimum among activated groups applies
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "A" with no conditions, a sample rate of 1.0, and a minimum duration of 5000 milliseconds, and a trigger group "B" with no conditions, a sample rate of 0.0, and a minimum duration of 2000 milliseconds
- **WHEN** the session's captured activity reaches 2000 milliseconds
- **THEN** the buffered replay data should be emitted

#### Scenario: A pending group's minimum does not apply
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "A" with no conditions, a sample rate of 1.0, and no minimum duration, and a trigger group "B" with event condition "$exception" and a minimum duration of 5000 milliseconds
- **WHEN** the SDK would emit replay data before "$exception" is captured
- **THEN** the replay data should be emitted without waiting for 5000 milliseconds

### Requirement: Re-check the minimum on every flush

Each time the SDK would emit replay data, it SHALL re-read the effective minimum duration (see
"Effective minimum duration") rather than reuse a value fixed when the session started. When the
effective minimum drops — because a group with a lower `minDurationMs` activates, or a config
reload lowers or removes the minimum — and the session's captured activity already meets the new
minimum, the SDK SHALL release the held data on that flush. When the effective minimum is reached by
elapsed activity, the SDK SHALL release the held data as the V1 gate does.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:631-633`:
`_minimumDuration` is a getter over the strategy; `:2405`: `_flushBuffer` evaluates
`_isBelowMinimumDuration()` on every flush; `:2499-2530`: the check reads the current minimum and
the session or buffer duration each time).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9237`
("respects minDurationMs and delays full recording until duration passes" — held below, released
once reached). Release after a later group lowers the minimum: No posthog-js test on
`origin/main` covers this; decision-based (contract C7).

#### Scenario: Held data ships when a second group lowers the minimum
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "A" with no conditions, a sample rate of 1.0, and a minimum duration of 10000 milliseconds, and a trigger group "B" with event condition "$exception", a sample rate of 1.0, and a minimum duration of 1000 milliseconds
- **AND** the session has captured 3000 milliseconds of activity and its replay data is held below the minimum
- **WHEN** the client captures an event named "$exception"
- **THEN** the held replay data should be emitted on the next flush

#### Scenario: Held data ships once the minimum is reached
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with no conditions, a sample rate of 1.0, and a minimum duration of 5000 milliseconds
- **WHEN** the session has captured less than 5000 milliseconds of activity
- **THEN** the session's replay data should not be emitted
- **WHEN** the session's captured activity reaches or exceeds 5000 milliseconds
- **THEN** the buffered replay data should be emitted

### Requirement: URL blocklist stays global (URL-capable SDKs)

While trigger groups are selected, the SDK SHALL keep applying the remote `urlBlocklist` from
`session-replay-ingestion-controls`: recording pauses while the current URL matches any blocklist
pattern and resumes when it no longer matches, regardless of which group activated the session.
The blocklist is not part of any group and is the only V1 URL field the SDK reads under trigger
groups.

This requirement applies only to SDKs with a URL / navigation concept. SDKs without URLs are exempt.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:384-385`: "V2 needs URL
blocklist (but not URL triggers)"; `:433-434`: "Check URL blocklist (global, not per-group)";
`triggerMatching.ts:815-817`: `urlBlocked` → `paused` before any group is evaluated).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:8875`
("respects URL blocklist even when trigger group matches").

#### Scenario: The URL blocklist pauses recording under trigger groups
- **GIVEN** a URL-capable SDK with session replay enabled
- **AND** the remote config sets `version` to 2, configures a trigger group with event condition "$pageview" and a sample rate of 1.0, and a URL blocklist matching "/account"
- **AND** the client has captured an event named "$pageview" and session recording is active
- **WHEN** the current URL changes to one matching "/account"
- **THEN** session recording should be paused
- **WHEN** the current URL changes to one that does not match "/account"
- **THEN** session recording should resume

### Requirement: Event-leg activation releases the interaction hold

A matching event leg SHALL count as the "event trigger" that releases the hold and ships the held
data, on SDKs that implement the "Interaction hold for unconfirmed-activity recording epochs" of
`session-replay-ingestion-controls`. An event matches the leg when its name equals one of the
group's event conditions and its group-level and per-event property filters pass. That match SHALL
release the hold even when the group stays pending on another leg, for example an `all` group still
waiting on its URL or flag leg. A URL-leg or flag-leg match SHALL NOT release the hold, because
neither proves a human is present. Releasing the hold does not by itself make the group eligible:
group eligibility, sampling, the effective minimum duration, and the URL blocklist remain separate
emission gates. The release SHALL happen even when the matching event arrives after the SDK stopped
evaluating event legs for performance (see "Stop group evaluation after the first flush").

This requirement applies to SDKs that implement the interaction hold (currently posthog-js).
Other SDKs are exempt.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:1044-1050`:
`_onTriggerActivated` — "V2 event-trigger matches release the interaction hold here ... URL and
linked-flag activations never release"; `if (triggerType === 'event') { this._releaseHoldAndFlush() }`).
The event path reaches it from `recording-strategies.ts:504-506`
(`matcher.activateTrigger(triggerType, sessionId)`, `this.updateActiveTriggers(sessionId)`,
`this._onTriggerActivated(triggerType)`) with no combined-status check, so an event that matches
the leg releases the hold whether or not the group's combined status is activated (`:508-510` at
`eb2f69258`). No posthog-js test on `origin/main` covers a matching event leg on a group that stays
pending on another leg; source only.

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:2262`
("an event trigger match releases the hold and ships under the rotated session id"), `:2292` ("an
event trigger whose property filters do not match retains the hold"), `:2312` ("a URL trigger
activation does not release the hold"), `:2329` ("releases a hold that begins after the
initial-flush unhook optimization").

#### Scenario: An event-leg activation releases the hold
- **GIVEN** posthog-js with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "$exception" and a sample rate of 1.0
- **AND** the session id rotated because of an inactivity timeout and the rotated epoch's replay data is held with no confirmed user interaction
- **WHEN** the client captures an event named "$exception"
- **THEN** the held replay data should be released under the rotated session id
- **AND** session recording should be active

#### Scenario: A URL-leg activation does not release the hold
- **GIVEN** posthog-js with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with URL condition matching "/checkout" and a sample rate of 1.0
- **AND** the session id rotated because of an inactivity timeout and the rotated epoch's replay data is held with no confirmed user interaction
- **WHEN** the current URL changes to one matching "/checkout"
- **THEN** the held replay data should remain withheld

#### Scenario: A matching event leg releases the hold while the group stays pending
- **GIVEN** posthog-js with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with match type "all", event condition "$pageview", URL condition matching "/checkout", and a sample rate of 1.0
- **AND** the session id rotated because of an inactivity timeout and the rotated epoch's replay data is held with no confirmed user interaction
- **AND** the current URL does not match "/checkout"
- **WHEN** the client captures an event named "$pageview"
- **THEN** the hold should be released
- **AND** the group should remain pending
- **AND** no replay data should be emitted
- **WHEN** the current URL changes to one matching "/checkout"
- **THEN** session recording should be active

### Requirement: Trigger-group debug properties

An SDK that implements trigger groups SHALL attach the trigger-group keys defined in
`session-replay-debug-properties` while trigger groups are selected:
`$sdk_debug_replay_remote_trigger_matching_config` with the value `v2_trigger_groups`,
`$sdk_debug_replay_trigger_groups_count` with the number of configured groups, and
`$sdk_debug_replay_matched_recording_trigger_groups` with one `{ id, name, matched: true,
sampled }` entry per activated group, where `sampled` is that group's sampling decision; groups
that are not activated SHALL NOT appear. The SDK SHALL refresh the matched-groups value when a
group activates and when sampling decisions are made. While no group records and some group is
pending, `$sdk_debug_replay_pending_trigger_conditions` SHALL carry, for each pending group, one
entry per unsatisfied leg in the
form `trigger group "<name>": <condition>`, where `<condition>` is the leg's own description, as
posthog-js writes it; a bare `trigger_groups` value does not satisfy this requirement. A group
records when it is activated and sampled in. Once any group records, the property SHALL carry no
trigger-group entries, also for a group that is still pending: a browser SDK MAY write an empty
list, and a mobile SDK SHALL omit the key. The
attach, tiering, and throttling rules for these keys stay in `session-replay-debug-properties`.

This requirement applies to all SDKs that implement trigger groups.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:379-382`: registers
`v2_trigger_groups` and the group count for the session; `:614-637`: `updateActiveTriggers`
builds `{ id, name, matched: true, sampled }` for activated groups; `:649-658`:
`getPendingTriggerConditions` maps each pending condition to `trigger group "${name}":
${condition}`). posthog-ios `feat/replay-v2-trigger-groups` `23ffc5a905`
`PostHog/Replay/PostHogReplayIntegration.swift:2120-2122` appends a single `trigger_groups`
value today and changes to the posthog-js form. Pending entries only while no group records:
posthog-js `origin/main` `f05a993f9d` writes the list only while the status is buffering: `packages/browser/src/extensions/replay/external/triggerMatching.ts:850-851` returns sampled as soon as one activated group is sampled in, before `:855-856` returns buffering for a pending group; `lazy-loaded-session-recorder.ts:2295-2320` (`_maybeLogBufferingReason`, called on every flush at `:2423`) registers the pending list at `:2318` and registers `[]` at `:2298` when the status leaves buffering after it reported a reason; `session-recording.ts:554-569` (`sdkDebugProperties`) reads the persisted value back. Covering test for the cleared value: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:5685` ("reports the same condition again after leaving buffering", V1 URL trigger, asserts `[]` at `:5720`). No posthog-js test covers a pending group next to a group that records; source only.

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:8829`
("registers session properties when trigger group matches and is sampled"), `:9137` ("respects
sampleRate < 1.0 and samples out when triggered" — `sampled: false`), `:9183` ("matchType all
requires ALL conditions to match before triggering"), `:8763` ("describes pending conditions
within trigger groups" — the pending text).

#### Scenario: A matched and sampled group is reported
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with id "g1", name "Errors", event condition "$exception", and a sample rate of 1.0
- **WHEN** the client captures an event named "$exception"
- **AND** the wall clock advances by at least 30 seconds after the SDK accepts it, so the debug throttle window of `session-replay-debug-properties` has passed
- **AND** the client captures another eligible SDK event
- **THEN** the later event's properties include `$sdk_debug_replay_remote_trigger_matching_config` set to "v2_trigger_groups"
- **AND** `$sdk_debug_replay_trigger_groups_count` set to 1
- **AND** `$sdk_debug_replay_matched_recording_trigger_groups` containing one entry with id "g1", name "Errors", matched true, and sampled true

#### Scenario: A pending group is described in the posthog-js form
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group named "Errors" with event condition "$exception" and a sample rate of 1.0
- **WHEN** the client captures an eligible SDK event before "$exception" is captured
- **THEN** the event's `$sdk_debug_replay_pending_trigger_conditions` includes an entry that starts with `trigger group "Errors": `
- **AND** it does not include a bare `trigger_groups` entry

#### Scenario: A pending group is not listed once another group records
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group named "Always" with no conditions and a sample rate of 1.0
- **AND** a trigger group named "Checkout" with event condition "checkout_started" and a sample rate of 1.0
- **WHEN** the client captures an eligible SDK event before "checkout_started" is captured
- **THEN** session recording should be active
- **AND** the event's `$sdk_debug_replay_pending_trigger_conditions`, if present, includes no entry that starts with `trigger group "Checkout": `

### Requirement: Stop group evaluation after the first flush (MAY)

An SDK that stops evaluating event legs after a session's replay data has been emitted for the first time SHALL still honor the interaction hold release
(see "Event-leg activation releases the interaction hold") for a hold that begins after it stopped
evaluating, and SHALL resume evaluation for a new session. Such an SDK MAY stop evaluating them for the rest of that session, and accepts
that a pending group's event leg cannot activate the session later in that session (for example
after a reload lowers an active group's rate to 0, or an active group's flag stops matching) until
the session id rotates.

This requirement applies to all replay-capable SDKs as an allowed optimization.

Reference: posthog-js `origin/main` `480395c443`
(`packages/browser/src/extensions/replay/external/recording-strategies.ts:464-471`: "Stop
checking triggers after initial buffer flush"; `:596-598`: `onFlushComplete` sets
`_hasCompletedInitialFlush`). At `480395c443` `:465-470` removes
`_removeEventTriggerCaptureHook` once `_hasCompletedInitialFlush` is set (`:469-474` at
`eb2f69258`); nothing resets the flag, and the strategy is rebuilt only in `start()`
(`lazy-loaded-session-recorder.ts:1251`; `:1253` at `eb2f69258`).

Covering test: posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:9532`
("stops checking triggers after initial buffer flush (performance optimization)"), `:2329`
("releases a hold that begins after the initial-flush unhook optimization").

#### Scenario: Event legs may stop being evaluated after the first emission
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "A" with event condition "trigger_event" and a trigger group "B" with event condition "another_event", both with a sample rate of 1.0
- **AND** the client has captured "trigger_event" and the session's replay data has been emitted
- **WHEN** the client captures an event named "another_event"
- **THEN** session recording should remain active
- **AND** the SDK may leave group "B" unevaluated for the rest of the session

#### Scenario: A stopped evaluation does not activate a pending group later
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group "A" with boolean flag condition "replay-flag" and a trigger group "B" with event condition "error", both with a sample rate of 1.0
- **AND** feature flag "replay-flag" is enabled and the session's replay data has been emitted
- **WHEN** feature flags reload and "replay-flag" is no longer enabled
- **AND** the client captures an event named "error"
- **THEN** session recording may remain inactive

### Requirement: `$snapshot` is not a trigger

A mobile SDK SHALL NOT let a `$snapshot` event satisfy any group's event leg or screen leg, even
when a group lists `$snapshot` by name. `$snapshot` events are the replay payload itself; letting
them activate a group would make recording self-sustaining. posthog-js does not skip `$snapshot`
— its event hook fires for every capture and matches by name only — but the PostHog UI cannot
select `$snapshot` as a trigger event, so the divergence has no observable effect on a configured
project.

This requirement applies to mobile SDKs (`posthog-ios`, `posthog-android`) and hybrid SDKs over
them. posthog-js is exempt.

Reference: posthog-js `origin/main` `480395c443` has no skip:
`packages/browser/src/posthog-core.ts:2106` emits `eventCaptured` for every captured event and
`packages/browser/src/extensions/replay/external/triggerMatching.ts:550` matches by name alone.
posthog-ios `feat/replay-v2-trigger-groups` `23ffc5a905`
`PostHog/Replay/PostHogTriggerGroupsEvaluator.swift:68` returns before evaluation when the event
is `$snapshot`.

Covering test: No posthog-js test on `origin/main` covers this; decision-based (contract C8;
mobile-only, benign divergence from posthog-js).

#### Scenario: A `$snapshot` event does not activate a group on mobile
- **GIVEN** a mobile SDK with session replay enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "$snapshot" and a sample rate of 1.0
- **WHEN** the SDK emits a "$snapshot" event
- **THEN** session recording should not be active

### Requirement: Explicit stop and start

After the application calls `stopSessionRecording()`, the SDK SHALL NOT restart recording
automatically — not on a remote-config reload, not when a group's event, URL, screen, or flag leg
matches, and not when the session id rotates — until the application calls
`startSessionRecording()`. `startSessionRecording()` SHALL clear the explicit stop even when a gate
(enablement, a group that is still pending, a sampled-out session) then refuses to record; the next
time the gates allow recording, it starts without another explicit call. The explicit stop is an
application-level override above every control in this capability and in
`session-replay-ingestion-controls`; it is not V2-specific, and SDKs SHALL apply it the same way
under the V1 fields. On a mobile client SDK, a `stopSessionRecording()` or
`startSessionRecording()` call made while the SDK is opted out SHALL NOT set or clear the explicit
stop: it follows `opt-in` ("Opt-in restarts the session replay the app wanted at opt-out"). The
browser SDK is unchanged, because `opt-in` already keeps a browser stop in effect through opt-out
and opt-in, also when the application calls it while opted out.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `480395c443` (`packages/browser/src/posthog-core.ts:4526-4528`:
`stopSessionRecording` sets `disable_session_recording: true`; `:4509`: `startSessionRecording`
sets it back to `false` after applying any overrides;
`packages/browser/src/extensions/replay/session-recording.ts:139-142`: `_isRecordingEnabled` reads
`disable_session_recording` on every evaluation, so a reload, a trigger, or a rotation cannot
restart a stopped recorder). Opt-out exception: `openspec/specs/opt-in/spec.md` ("Opt-in restarts
the session replay the app wanted at opt-out", scenario "Stopping a recording while opted out does
not block the restart").

Covering test: posthog-js `packages/browser/src/__tests__/posthog-core.set_config.test.ts:433-439`
("should update disable_session_recording config") asserts only the flag. Surviving a reload, a
trigger match, and a rotation: No posthog-js test on `origin/main` covers this; decision-based
(contract C6; the posthog-js test asserts only the config flag).

#### Scenario: A trigger match does not restart a stopped recording
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "$exception" and a sample rate of 1.0
- **AND** the application has called `stopSessionRecording()`
- **WHEN** the client captures an event named "$exception"
- **THEN** session recording should not be active
- **WHEN** the remote config is reloaded and the session id rotates
- **THEN** session recording should still not be active

#### Scenario: An explicit start clears the stop even when a gate refuses
- **GIVEN** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "$exception" and a sample rate of 1.0
- **AND** the application has called `stopSessionRecording()`
- **WHEN** the application calls `startSessionRecording()` before "$exception" is captured
- **THEN** session recording should not be active because the group is pending
- **WHEN** the client captures an event named "$exception"
- **THEN** session recording should be active

### Requirement: No group evaluation before replay is enabled or started

The SDK SHALL NOT evaluate trigger groups while session replay is disabled in the local
configuration (the browser `disable_session_recording`, the mobile `sessionReplay = false`) and the
application has not called `startSessionRecording()`: a captured event SHALL NOT match an event leg, and no remembered-screen check SHALL run (see "Remembered screen (mobile)"). A
group that such an event would have matched stays pending. After `startSessionRecording()`, the SDK
SHALL evaluate trigger groups as in the rest of this capability; the explicit start runs the
remembered-screen check. The flag-called report of a flag leg is not group evaluation:
posthog-ios and posthog-android SHALL still report each flag that a group's flag leg names, under
"Flag leg", while session replay is disabled in the local configuration. That report does not
match the leg, activate the group, or start recording. With session replay enabled in the local
configuration, this requirement does not apply.

This requirement applies to all replay-capable SDKs.

Reference: posthog-js `origin/main` `6cd9664513`
(`packages/browser/src/extensions/replay/session-recording.ts:155-160`: `_isRecordingEnabled` is
false while `disable_session_recording` is set; `:172-205`: `startIfEnabledOrStop` then stops
without loading the recorder; `external/lazy-loaded-session-recorder.ts:1357-1361`: the
`eventCaptured` trigger listener exists only in the loaded recorder).

Covering test: no posthog-js test on `origin/main` covers an event captured before the start;
the behavior follows from the code path above.

#### Scenario: An event before the explicit start does not activate a group
- **GIVEN** session replay is disabled in the local configuration
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "checkout_started" and a sample rate of 1.0
- **WHEN** the client captures an event named "checkout_started"
- **AND** the application calls `startSessionRecording()`
- **THEN** session recording should not be active because the group is pending
- **WHEN** the client captures an event named "checkout_started"
- **THEN** session recording should be active

### Requirement: Hybrid SDKs

The layer that owns the analytics capture pipeline SHALL evaluate trigger groups in a hybrid SDK
composed of a managed layer (JavaScript, Dart) over an embedded native replay SDK, because it is
the layer that observes the captured events and their properties. The embedded native SDK SHALL apply
none of the V1 gating fields for that host (see "Ignore the V1 gating fields under trigger
groups"), SHALL keep the replay enablement gate and the URL blocklist, SHALL apply the minimum
duration and the local sample rate the managed layer hands it, and SHALL NOT evaluate the groups a
second time. The managed layer SHALL hand the effective minimum duration (see "Effective
minimum duration") to the native layer, which applies it as its minimum-duration release gate, so
the one logical decision of the hybrid requirement in `session-replay-ingestion-controls` covers
the group union and the effective minimum. While trigger groups are selected, the managed layer SHALL hand the native layer only the app's local sample rate, never the remote V1 `sampleRate`,
and the native layer SHALL apply that local rate as the cap of "Local sample rate under trigger
groups", after the group decision. With no local rate, the native layer SHALL apply no sample rate.
Where the managed layer already routes capture through
the native SDK's own pipeline (for example `posthog-flutter`), the native SDK owns the capture
pipeline and evaluates the groups itself, and no hand-off is needed.

This requirement applies only to hybrid SDKs that span a managed layer and an embedded native
replay SDK. Single-layer SDKs are unaffected.

Reference: no merged reference on posthog-js `origin/main`; this requirement comes from the
cross-SDK contract decisions C2 (under React Native, native applies none of the V1 gating fields) and C3 (the
managed layer hands the effective group minimum to native, which already holds and releases). The
web arithmetic the managed layer reproduces is `recording-strategies.ts:404-422` and
`lazy-loaded-session-recorder.ts:2499-2530` at `480395c443`. The sample-rate hand-off records
cross-SDK decision 4 of 2026-11-14 (React Native under V2 sends only the local rate to native) and decision D1 (the local rate
caps the group decision). The unmerged React Native branch `feat/rn-replay-v2-trigger-groups`
`058369cbb` agrees: `packages/react-native/src/posthog-rn.ts:3327-3333` drops the remote
`sampleRate` when trigger groups are cached ("Under v2, per-group sampling replaces the remote
rate; forwarding it would gate recording twice"), and `:3347` and `:3393` pass
`localSampleRateValid ?? remoteSampleRateValid` to native as `sdkReplayConfig.sampleRate`.

Covering test: No posthog-js test on `origin/main` covers this; decision-based (contract C2 and
C3, cross-SDK decision 4, decision D1; no merged reference implementation).

#### Scenario: The managed layer owns trigger groups in a hybrid SDK
- **GIVEN** a hybrid SDK whose managed layer captures analytics and whose native layer owns replay
- **AND** session replay is enabled
- **AND** the remote config sets `version` to 2 and configures a trigger group with event condition "$exception", a sample rate of 1.0, and a minimum duration of 2000 milliseconds
- **AND** session recording is not active because no group has activated
- **WHEN** the client captures an event named "$exception" on the managed layer
- **THEN** the managed layer should evaluate the group and start native recording
- **AND** the native layer should apply a minimum duration of 2000 milliseconds
- **AND** the native layer should not evaluate the trigger groups itself

#### Scenario: The managed layer hands native only the local sample rate
- **GIVEN** a hybrid SDK whose managed layer captures analytics and whose native layer owns replay
- **AND** session replay is enabled with a local replay sample rate of 0.0
- **AND** the remote config sets `version` to 2, a V1 `sampleRate` of 1.0, and one trigger group with a sample rate of 1.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session
- **THEN** the managed layer should hand the native layer a sample rate of 0.0
- **AND** session recording should not be active

#### Scenario: The managed layer never hands native the remote V1 sample rate
- **GIVEN** a hybrid SDK whose managed layer captures analytics and whose native layer owns replay
- **AND** session replay is enabled with no local replay sample rate
- **AND** the remote config sets `version` to 2, a V1 `sampleRate` of 0.0, and one trigger group with a sample rate of 1.0 and no conditions
- **WHEN** the SDK resolves whether to record the current session
- **THEN** the managed layer should hand the native layer no sample rate
- **AND** session recording should be active
