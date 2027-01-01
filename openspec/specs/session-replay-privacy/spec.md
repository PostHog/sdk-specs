# Session Replay Privacy Specification

## Purpose

`session-replay-privacy` is the client-side subsystem that prevents sensitive UI and supplemental replay data from being captured in session replay payloads.

It exists so session replay can record enough screen, DOM, network, console, and interaction context to debug user sessions while defaulting to conservative redaction for text, inputs, images, explicitly marked views, and sensitive network data.

## Applicability

`client` — this behavior applies to browser and UI/mobile SDKs that own session replay capture. Server SDKs do not observe an ambient UI tree or record replay payloads.

## Public signature(s)

No single canonical public API. Typical surfaces include replay configuration, CSS/classes, native view tags/modifiers, and wrapper components:

```ts
// browser-style replay redaction options
session_recording: {
  maskAllInputs?: boolean
  maskTextSelector?: string
  blockSelector?: string
  maskInputOptions?: { password?: boolean, [inputType: string]: boolean }
  recordHeaders?: boolean | { request: boolean, response: boolean }
  recordBody?: boolean | string[] | { request: boolean | string[], response: boolean | string[] }
  maskCapturedNetworkRequestFn?: (request) => request | undefined
}

// browser-style markup controls
class="ph-no-capture" // block/redact element subtree
class="ph-mask"       // mask text content
class="ph-ignore-input" // mask input value, ignore input changes

// native/mobile-style replay redaction options
sessionReplayConfig: {
  maskAllTextInputs?: boolean
  maskAllTexts?: boolean
  maskAllImages?: boolean
  captureNetworkHeaders?: boolean
  captureNetworkBodies?: boolean
  maskCapturedNetworkRequest?: (request) => request | null | undefined
}

// framework-native explicit masking controls
<PostHogMaskView>{children}</PostHogMaskView>
PostHogMaskWidget(child: ...)
view.postHogMask()
view.postHogNoMask()
Modifier.postHogMask()
Modifier.postHogUnmask()
```

## Behavior

1. **Default to masking sensitive UI.** Replay capture masks text input values by default. Native/mobile implementations also default to masking textual content and images, or at least password/sensitive inputs, unless the local replay configuration disables those categories. For all-text and all-images masking, the local value is combined with the remote `masking.mobile` flags (Behavior item 5).
2. **Honor explicit mask markers.** Elements/views tagged with PostHog masking markers such as `ph-no-capture`, `postHogMask(...)`, `Modifier.postHogMask(...)`, or wrapper components are treated as masked even when broad category masking is disabled.
3. **Honor explicit unmask markers where supported.** Platform-specific unmask controls such as iOS `postHogNoMask()` and Android `Modifier.postHogUnmask(...)` take precedence over automatic category masking and prevent that subtree/node from being redacted.
4. **Apply masks before serialization/upload.** Browser replay passes masking/blocking options into the rrweb recorder before DOM/input events are serialized. Native screenshot replay computes mask rectangles from the current view/render tree and paints opaque masks over screenshots before image encoding. Mask rectangle/element discovery MUST traverse the full matched subtree and include every element that matches a masking rule — not only the first match encountered, and not skipping nodes because a traversal shortcut (e.g. only descending into children that themselves have multiple children) happened to bypass them; a masked wrapper's own rect must be included alongside its matching descendants' rects.
5. **Support remote and local masking configuration.** Browser replay merges client `session_recording` masking settings with remote replay masking config, with client-provided values taking precedence. Native/mobile SDKs expose local replay config for text/image masking and combine the all-text and all-images flags with the remote `sessionRecording.masking.mobile` flags, so the stricter side wins per flag and the server never unmasks. Every other mobile masking category stays local. See "Mobile SDKs read dedicated mobile masking keys" and the requirements after it.
6. **Preserve privacy in screenshots.** Native mobile replay always records screenshots; posthog-ios 4.0 and posthog-android 4.0 removed wireframe recording and its `screenshotMode` / `screenshot` options. Screenshot-based recorders must discover sensitive rectangles synchronously with capture where possible and draw masks into the screenshot bitmap/canvas before converting it to base64/PNG/WebP. If a concurrent screen change makes mask rectangles unreliable, implementations should discard that snapshot rather than upload a potentially stale/unmasked image.
7. **Treat password and sensitive controls specially.** Password/secure text fields remain masked even when broad text masking is disabled. Native implementations inspect secure text traits/input types or obscured text widgets in addition to global masking settings.
8. **Treat images conservatively when configured.** Mobile screenshot implementations mask image views or render-image objects when image masking is enabled, while allowing platform-specific heuristics for safe bundled assets or symbols.
9. **Apply mandatory replay network protections.** Browser and mobile network replay capture are opt-in for headers and bodies (on mobile, both the local option and the remote `sessionRecording.networkPayloadCapture` boolean must be `true`, network timing capture must be active, and session replay must stay continuously active from request start until the record is placed in a replay batch, excluding background capture pauses and automatic session rotation, with full-record drop on any replay stop even if replay restarts; wrapper SDKs mirror replay-active state, `optedOut`, `explicitlyStopped`, and monotonic `replayActivationGeneration`/`stopGeneration`/`lifecycleGeneration` tokens pushed from native, treat `unknown` and `known-inactive` as off for payloads, drop `unknown` requests locally when `maskCapturedNetworkRequest` is supplied, update the mirror immediately on managed `stopSessionRecording()` while holding against stale pre-stop pushes, sync it before managed `startSessionRecording()` resolves, and re-check synchronously on native before queueing; see "Mobile replay header and body capture is opt-in"). Sensitive-header redaction (including authorization, cookies, API keys, CSRF tokens, and on mobile `location`, `appcheck`, and `jwt`), payload-size limits, host body exclusions, protobuf/ConnectRPC/gRPC and best-effort non-whitespace ASCII control-character body exclusions on mobile, URL credential and `#fragment` removal on mobile (`session-replay-network-timing`, "Recorded URL"), and PostHog ingestion-path filtering (on mobile, `session-replay-network-timing`, "Own ingestion requests") apply regardless of custom masking and run before a custom callback, without delaying the app's HTTP request, response delivery, `read()`, or `close()`. A request dropped by mandatory filtering does not reach the callback. These content cleaners protect callback inputs and are not reapplied to callback outputs (callbacks are responsible for sensitive data they add or restore); runtime capture and lifecycle gates are checked both before invoking the callback and after it returns before queueing or emitting. For mobile rules, see "Mobile replay redacts sensitive headers", "Mobile replay records only bodies it can read without affecting the app", "Mobile replay bounds the size of a recorded body", "React Native captures network headers and bodies in JavaScript", and "Mobile replay network records use the browser field names".
10. **Allow custom body scrubbing to replace default body scrubbing.** Without a custom callback, eligible request and response bodies pass through the default body-content scrubber (payment-card numbers, US SSNs, and case-insensitive secret keywords). When a network capture masking callback (for example, `maskCapturedNetworkRequestFn` in posthog-js or `maskCapturedNetworkRequest` on mobile; see "Browser replay network body scrubber replacement" and "Mobile replay network masking callback") is supplied, it replaces that scrubber: default keyword and other body-content heuristics run neither before nor after the callback. The callback is responsible for sanitizing retained bodies and can modify or drop the request; its inputs have already undergone mandatory cleaning and can contain absent bodies, host-deny markers, or size-limit replacement markers. The deprecated posthog-js `maskNetworkRequestFn` is a browser-only URL compatibility shim that also disables default body scrubbing when no modern callback is supplied; use the modern hook to sanitize bodies or disable body capture. The modern callback takes precedence when both hooks are supplied.
11. **Fail closed for uncertain snapshots.** Mask tree discovery/parsing failures, missing contexts, invalid images, timeout/cancellation, or screen changes should skip the affected replay snapshot or emit no maskable payload rather than crash the app or send known-sensitive unredacted data.

## State & lifecycle

### State read

- replay masking config from local SDK config and from remote replay config: the web `masking` keys in the browser, and the cached and live `masking.mobile` flags on mobile
- browser DOM classes/selectors and rrweb masking options
- native view hierarchy, accessibility labels/tags/content descriptions, SwiftUI/Compose semantics, Flutter render tree, and current screenshot/root context
- secure/password input metadata and text/image widget types
- optional replay network-capture settings and masking callbacks

### State written

- recorder masking/blocking options supplied to the replay engine
- mask rectangles collected for screenshot capture
- redacted network request/response headers and bodies
- framework-specific marker state on views/layers/semantics nodes

### Lifecycle behavior

- **Setup:** replay privacy configuration is installed when session replay starts or the replay recorder is initialized.
- **Capture:** every DOM event, screenshot, or replay network event is filtered/redacted before serialization.
- **Remote-config update:** browser replay can update masking and network-capture options from remote config while preserving local overrides. Mobile replay applies the cached `masking.mobile` and `networkPayloadCapture` flags at install and re-resolves them on each remote config endpoint update, including mid-session (dropping frames not yet handed to the upload queue when a resolved UI masking flag gets stricter, and omitting headers or bodies from in-flight network records if the matching `networkPayloadCapture` flag turns off before `maskCapturedNetworkRequest` or after it returns before queueing or emission).
- **View updates:** explicit mask/unmask modifiers update marker state as UI nodes mount, change, or unmount.
- **Teardown:** stopping replay stops further capture (and on mobile discards any in-flight partial body copy and drops any in-flight or pending unbatched network record even if replay restarts — per `session-replay-network-timing`, "Capture gates", for explicit `stopSessionRecording()`, and per "Mobile replay header and body capture is opt-in" for active-to-inactive replay stops — while requests started while inactive with no explicit stop in effect omit headers and bodies); marker state on app views remains framework-owned unless removed by the modifier/component lifecycle.

## Error handling

- Invalid or unavailable view/screenshot/render-tree state causes that snapshot or mask pass to be skipped and logged where the SDK has a logger.
- Browser missing rrweb record support logs an error and avoids starting capture.
- The network capture masking callback drops an ordinary replay network record and its derived server timings by returning `null` or `undefined`. Initial entries instead retain only pre-callback required timing metadata with an empty URL and no network content or customer-controlled server timings. Mandatory cleaning runs first; default body scrubbing is not a fallback for a drop decision.
- Exceptions from the network capture masking callback are caught per record: drop the affected record and its derived server timings, including initial entries, without retaining unmasked input or any fallback record. Continue processing unrelated records and subsequent batches without letting the exception escape the recorder.
- Native/mobile implementations should avoid throwing into application UI code from mask discovery or screenshot masking paths.

## Concurrency & ordering guarantees

- Masks must be computed against the same UI state that is serialized or screenshotted. If the UI changes during capture and the implementation can detect that race, it should discard the snapshot.
- Explicit unmask markers take precedence over explicit mask markers and global category masks where a platform exposes both concepts.
- Mandatory replay-network header redaction, payload-size limiting, and ingestion-path filtering happen before custom user masking callbacks. Default body-content scrubbing and custom callbacks are alternative strategies, not sequential stages. On mobile, post-copy redaction, strict text decoding and control-character checking, scrubbing, `maskCapturedNetworkRequest`, and record serialization run off the app's HTTP request/response path (a serial SDK background queue/executor on multi-threaded native SDKs, or a later event-loop macrotask on single-threaded JS/Dart runtimes, backed by an in-memory-only bounded pending queue of at most 32 records and 16,000,000 copied body bytes, including any record currently executing post-copy steps or `maskCapturedNetworkRequest`), and runtime capture and lifecycle gates are re-checked both before and after `maskCapturedNetworkRequest`.
- Password/secure input masking takes precedence over disabled broad text masking.

## Interactions

- **session replay recorder** — consumes masking options, mask rectangles, and redacted network events before replay payload upload.
- **remote config** — may provide replay masking/network-capture settings and replay enablement.
- **public replay controls** — `startSessionRecording`, `stopSessionRecording`, and replay sampling determine whether privacy filtering is active because no replay data is captured while replay is stopped.
- **autocapture/click capture** — browser `ph-no-capture` is also used by autocapture filtering, so a single class can suppress both replay capture and event-property collection in browser contexts.
- **framework UI layers** — React Native, SwiftUI, Jetpack Compose, and Flutter wrappers translate declarative mask controls into native markers that lower-level replay recorders can detect.
- **session-replay-network-timing** — owns mobile replay network request timing, recorded URLs (including user-credential and `#fragment` removal), own-ingestion request filtering, and session, `reset()`, `optOut()` and `close()` lifecycle rules that mobile header and body capture builds on.
## Requirements
### Requirement: Canonical session-replay-privacy behavior

The SDK SHALL implement the canonical `session-replay-privacy` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Replay privacy masks text in masked elements
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and session recording is active
- **WHEN** a replay snapshot is captured for an element marked as masked containing text "secret"
- **THEN** the replay snapshot should not contain text "secret"
- **AND** the replay snapshot should contain masked text only

#### Scenario: Replay privacy masks every matching element in a subtree, not only the first match
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and session recording is active
- **WHEN** a replay snapshot is captured for an explicitly masked subtree containing multiple children, including at least one child that does not itself match any masking rule
- **THEN** the replay snapshot should not reveal any content from that subtree
- **AND** every matching descendant within the subtree should be masked, not only the first one discovered during tree traversal

#### Scenario: Replay privacy excludes no-capture elements
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and session recording is active
- **WHEN** a replay snapshot is captured for an element marked no-capture
- **THEN** the replay snapshot should not include that element or its descendants

#### Scenario: Replay privacy redacts sensitive inputs by default
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and session recording is active
- **WHEN** a replay snapshot is captured for a password input containing "secret-password"
- **THEN** the replay snapshot should not contain text "secret-password"

#### Scenario: Privacy rules apply before replay data is queued
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and session recording is active
- **WHEN** a replay snapshot containing masked text is processed
- **THEN** queued replay data should already be redacted

### Requirement: Browser replay network body scrubber replacement

A **network capture masking callback** is an SDK-provided hook that allows applications to sanitize or drop captured replay network records (for example, `session_recording.maskCapturedNetworkRequestFn` in posthog-js). API names vary by SDK; the SDK MUST follow the behavior below regardless of the hook's API name. It refers to a hook receiving the captured record, not a deprecated URL-only hook.

For browser replay network capture, the SDK MUST apply mandatory sensitive-header redaction, payload-size limits, and PostHog ingestion-path filtering regardless of whether a custom network capture masking callback is supplied. These protections MUST run before invoking a custom callback; requests dropped by mandatory filtering MUST NOT reach that callback. Existing capture opt-ins and host exclusions remain in force. Mandatory cleaning protects the callback input, not arbitrary callback output: the SDK does not reapply these cleaners after the callback. The callback is responsible for sensitive data it adds or restores, including header values.

When no custom callback is supplied, the SDK MUST apply its default body-content scrubber to eligible request and response bodies after mandatory cleaning. When a custom callback is supplied, it MUST replace the default body-content scrubber: the SDK MUST NOT run default keyword or other body-content heuristics either before or after that callback. The callback is responsible for sanitizing the request and response bodies it retains and MAY modify or drop a request. Callback inputs can still contain absent bodies or size-limit replacement markers produced by mandatory cleaning; replacing default scrubbing does not bypass those protections.

For posthog-js compatibility, the deprecated `maskNetworkRequestFn` is adapted into `maskCapturedNetworkRequestFn` when no modern callback is supplied. This adapter also replaces default body-content scrubbing, even though the deprecated hook receives only the URL and cannot sanitize bodies. Applications using this hook with body capture enabled MUST NOT rely on default body scrubbing; they SHOULD migrate to `maskCapturedNetworkRequestFn` to sanitize bodies or disable body capture. When both hooks are supplied, the modern callback takes precedence. Retaining default body scrubbing for the URL-only hook would be a separate SDK behavior change.

For the network capture masking callback, returning `null` or `undefined` MUST drop an ordinary non-initial replay network record and its derived server timings. For an initial performance entry, a nullish return MUST instead retain only required timing metadata, entry type, and the initial-entry flag with an empty URL; headers, bodies, and customer-controlled server timing data MUST NOT be retained. This fallback MUST use metadata preserved before invoking the callback, not callback-mutated values.

If the network capture masking callback throws, the SDK MUST catch the exception per record and drop that record and its derived server timings, including for initial entries. It MUST NOT record the unmasked input, use the default scrubber as a fallback, or retain a timing-only fallback for a thrown callback. Unrelated records in the same batch and subsequent batches MUST continue to be processed, and the exception MUST NOT escape the recorder. These rules affect replay records, not the application's HTTP requests.

#### Scenario: Default body scrubbing runs without a custom callback
- **GIVEN** browser replay body capture is enabled without either a modern or deprecated network masking callback
- **AND** an eligible request and response each have a body below the payload-size limit containing `{"password":"secret"}`
- **WHEN** the request is processed for replay capture
- **THEN** default body-content scrubbing redacts both bodies before they are attached to replay
- **AND** neither recorded body contains `secret`

#### Scenario: Custom body scrubbing replaces default heuristics rather than composing with them
- **GIVEN** browser replay body capture is enabled with a custom network masking callback
- **AND** an eligible request and response each have a body below the payload-size limit containing `{"author":"Ada","password":"secret"}`
- **AND** the callback parses each body as JSON, removes `password`, serializes the remaining object, and returns the request
- **WHEN** the request is processed for replay capture
- **THEN** the callback receives both original JSON bodies without default body-content redaction
- **AND** the recorded request and response bodies each contain `{"author":"Ada"}` and no `password` property
- **AND** the default `auth` substring heuristic does not redact `author` before or after the callback

#### Scenario: Deprecated URL-only masking also replaces default body scrubbing
- **GIVEN** browser replay body capture is enabled with only a deprecated `maskNetworkRequestFn` that returns its input URL unchanged
- **AND** an eligible non-initial request has a body below the payload-size limit containing `{"password":"secret"}`
- **WHEN** the request is processed for replay capture
- **THEN** the deprecated hook receives only the URL
- **AND** the recorded body remains `{"password":"secret"}` because the compatibility adapter bypasses default body-content scrubbing

#### Scenario: Mandatory header redaction runs before a custom callback
- **GIVEN** browser replay header capture is enabled with a custom network masking callback that returns its input
- **AND** an eligible request has an `Authorization` header and its response has a `Set-Cookie` header
- **WHEN** the request is processed for replay capture
- **THEN** neither original sensitive header value is present in the callback input; header names MAY remain with redacted values
- **AND** neither original sensitive header value is recorded in replay

#### Scenario: Mandatory payload-size limits run before a custom callback
- **GIVEN** browser replay body capture is enabled with a custom network masking callback that returns its input
- **AND** an eligible request and response each have a body exceeding the SDK payload-size limit
- **WHEN** the request is processed for replay capture
- **THEN** the callback receives size-limited replacements rather than either oversized body
- **AND** neither oversized body is recorded in replay

#### Scenario: Mandatory ingestion-path filtering cannot be bypassed by a custom callback
- **GIVEN** browser replay network capture is enabled with a custom network masking callback that returns its input
- **WHEN** a request to a PostHog ingestion path covered by mandatory filtering is processed for replay capture
- **THEN** the callback is not invoked for that request
- **AND** that request is not attached to replay

#### Scenario: A custom callback can drop an ordinary network request
- **GIVEN** browser replay network capture is enabled with a network capture masking callback that returns `null` or `undefined`
- **WHEN** an otherwise eligible non-initial fetch request is processed for replay capture
- **THEN** that request is not attached to replay
- **AND** its derived server timings are not attached to replay
- **AND** the default body scrubber is not used as a fallback for the callback's drop decision

#### Scenario: A nullish result for an initial entry retains only timing metadata
- **GIVEN** an initial performance entry contains a URL and customer-controlled server timings
- **AND** the network capture masking callback mutates its input and returns `null` or `undefined`
- **WHEN** the entry is processed for replay capture
- **THEN** only required timing metadata preserved before the callback, entry type, and the initial-entry flag are retained with an empty URL
- **AND** no headers, bodies, or customer-controlled server timing data are recorded

#### Scenario: A throwing callback drops only the affected record
- **GIVEN** a replay network batch contains unrelated records before and after a record with derived server timings
- **AND** the network capture masking callback throws for that record, whether it is initial or non-initial
- **WHEN** the batch is processed for replay capture
- **THEN** the affected record and its derived server timings are not recorded
- **AND** no unmasked input, default-scrubbed record, or timing-only fallback is recorded for the failure
- **AND** unrelated records before and after it and records in subsequent batches are processed normally
- **AND** the exception does not escape the recorder or interfere with the application's HTTP requests

### Requirement: Browser replay keeps ignored and credential input values out of snapshots

Browser replay SHALL keep the value of an ignored input and of a credential input out of every
recorded payload — the full snapshot, serialized added nodes, and attribute mutations — not only out
of input events. Marking a field is otherwise ineffective: a page snapshot carries the field's
current value, so a value that only the input observer skips is still recorded.

**Ignored inputs.** An `<input>` or `<textarea>` that matches `ignoreClass` (`ph-ignore-input` in
posthog-js, matched against the element's own class list, as a class name or, when a regular
expression is supplied, as a pattern) or matches `ignoreSelector` SHALL be recorded with its value
replaced by exactly eight asterisks (`********`), whatever the value's length, and with an empty
value when the field holds no value. `maskInputFn` SHALL NOT be consulted for an ignored input,
because a custom function may return the value unchanged and because a length-preserving mask would
leak the value's length. The replacement SHALL also cover the label of an ignored
`<input type="submit">` or `<input type="button">`, which is carried in the same `value` attribute.

The ignore controls mask a typed value, not a choice: they SHALL NOT apply to `<select>`, and the
selected option, the checked state of a radio button, and the checked state of a checkbox SHALL
still be recorded for an ignored element. A site that must keep a choice out of the recording uses
the block controls (`ph-no-capture` / `blockSelector`) instead. Only the `value` attribute is
masked; a copy of the value in another attribute (for example `aria-valuenow`) SHALL still be
recorded unless the block controls or `maskAttributeFn` remove it.

**Credential inputs.** The `maskInputOptions.password` option — which posthog-js turns on by
default, including when the caller supplies a partial `maskInputOptions` — SHALL additionally cover
any `<input>` or `<textarea>` whose `autocomplete` attribute contains the token `current-password`,
`new-password`, or `one-time-code`. Tokens are compared case-insensitively against the attribute's
whitespace-separated tokens, so other tokens alongside them (such as `section-login` or `webauthn`)
SHALL NOT prevent the match. The rule reads the attribute's current value and applies wherever
`maskInputOptions` applies: snapshots, mutations, and input events. A caller that sets
`password: false` turns the rule off; the field's own `type` or tag name can still mask it through
its own `maskInputOptions` entry. The rule SHALL NOT apply to `<select>`, because a snapshot marks
the chosen option and masking only the value would not hide the choice. A credential input masked
by this rule is masked like any other covered input: `maskInputFn` decides the recorded text when
one is supplied, and otherwise the value becomes one asterisk per character.

**Cleared masked fields.** When a masked field — ignored, covered by `maskInputOptions`, or covered
by `maskAllInputs` — holds no value at serialization time but carries a `value` attribute or child
text, the snapshot SHALL record an empty value rather than falling back to that default, so clearing
a prefilled masked field does not publish the default in plain text. `maskInputFn` SHALL NOT be
called when there is no text to mask.

**Invalid privacy selectors.** When `ignoreSelector`, `blockSelector`, or `maskTextSelector` is not
a valid selector in the current browser, the recorder SHALL log an error and SHALL NOT start
recording, rather than record a page whose privacy controls silently match nothing. A browser
rejects a whole selector list when any part of it is invalid or unsupported, so a single
unsupported part would otherwise unmask every element the list names.

Reference: posthog-js `origin/main` `959f536`, `packages/rrweb/rrweb-snapshot/src/utils.ts:915-975`
(credential autocomplete and the ignored-input replacement),
`packages/rrweb/rrweb-snapshot/src/snapshot.ts:396-406` (the ignore check) and `:1114-1140`
(snapshot value selection, including the cleared-field case),
`packages/rrweb/rrweb/src/record/index.ts:421-440` (invalid selector check),
`packages/rrweb/rrweb/src/record/mutation.ts:809` and `:904-906` (attribute mutations),
`packages/rrweb/rrweb/src/record/observer.ts:552-572` (input events),
`packages/browser-next/src/products/session-recording/recorder.ts:468-474` (`ph-ignore-input` and
the forced `password: true`). Tests:
`packages/rrweb/rrweb/test/record/ignored-input-masking.test.ts` and
`packages/browser/playwright/mocked/session-recording/session-recording-masking.spec.ts`
("never emits the value of ignored or credential inputs when inputs are unmasked"). Shipped in
PostHog/posthog-js#6358, #6368 and #6369.

#### Scenario: An ignored input's value stays out of the snapshot when inputs are unmasked
- **GIVEN** browser replay runs with `maskAllInputs` `false`
- **AND** an `<input class="ph-ignore-input">` holds the value "SECRET_VALUE"
- **WHEN** a full snapshot, an added-node mutation, or an attribute mutation records that input
- **THEN** the recorded `value` is `********`
- **AND** no recorded payload contains "SECRET_VALUE"

#### Scenario: An ignored input's mask hides the value's length
- **GIVEN** browser replay runs with a `maskInputFn` that returns its input unchanged
- **AND** an `<input class="ph-ignore-input">` holds a 30-character value
- **WHEN** a full snapshot records that input
- **THEN** the recorded `value` is `********`
- **AND** `maskInputFn` is not called for that input

#### Scenario: An ignored element's choice is still recorded
- **GIVEN** browser replay runs with `maskAllInputs` `false`
- **AND** a `<select class="ph-ignore-input">` has an option with value "chosen-option" selected
- **WHEN** a full snapshot records that element
- **THEN** the recorded `value` is "chosen-option"

#### Scenario: The password option masks a one-time code field
- **GIVEN** browser replay runs with `maskAllInputs` `false` and no `maskInputOptions` override
- **AND** an `<input autocomplete="section-login One-Time-Code" type="text">` holds the value "123456"
- **WHEN** a full snapshot, a mutation, or an input event records that input
- **THEN** no recorded payload contains "123456"

#### Scenario: Turning the password option off records a one-time code field
- **GIVEN** browser replay runs with `maskAllInputs` `false` and `maskInputOptions` `{ password: false }`
- **AND** an `<input autocomplete="one-time-code">` holds the value "123456"
- **WHEN** a full snapshot records that input
- **THEN** the recorded `value` is "123456"

#### Scenario: A cleared masked field records as empty
- **GIVEN** browser replay runs with `maskAllInputs` `true`
- **AND** an `<input value="prefilled@example.com">` whose value the person has cleared
- **WHEN** a full snapshot records that input
- **THEN** the recorded `value` is empty
- **AND** no recorded payload contains "prefilled@example.com"

#### Scenario: An invalid privacy selector stops recording
- **GIVEN** `ignoreSelector`, `blockSelector`, or `maskTextSelector` is not a valid selector in the current browser
- **WHEN** the recorder starts
- **THEN** the recorder logs an error naming the option and the selector
- **AND** no replay payload is recorded

### Requirement: Android secure windows are recorded fully masked

On Android, while a window captured by session replay is a **secure window** — its `WindowManager.LayoutParams` flags include `FLAG_SECURE` — the SDK SHALL record that window fully masked rather than skip it.

This applies to every SDK whose Android session replay captures that window, including wrapper SDKs that render replay frames themselves (posthog-flutter) or delegate capture to posthog-android (posthog-react-native, posthog-kmp). posthog-kmp conforms once its pinned posthog-android version includes this behavior. posthog-unity captures its own Android frames and does not implement this requirement yet; its conformance is a named follow-up. It is not applicable on iOS, which has no window-level secure flag and masks sensitive inputs per field under the existing rules.

Recording a secure window fully masked means the SDK SHALL record an opaque, solid black frame with the window's dimensions and MUST NOT record or upload any of the window's pixels. posthog-android before 4.0 also had a wireframe mode, where it recorded one masked node covering the window instead; 4.0 removed wireframe recording.

The SDK SHALL check the window's secure state when capture starts and again before the captured frame is recorded, and SHALL record the frame fully masked if the window was secure at either check.

The SDK MUST NOT record touch interactions that occur on a secure window. The touch MUST still be delivered to the application.

The SDK SHALL evaluate each window by its own flags. A window without `FLAG_SECURE`, such as a dialog shown over a secure activity, is captured under the normal masking rules.

#### Scenario: A secure window is recorded as a masked frame
- **GIVEN** Android session replay is recording
- **AND** the captured window has `FLAG_SECURE`
- **WHEN** a replay frame is captured
- **THEN** the recorded frame is fully masked with the window's dimensions
- **AND** the frame is solid black
- **AND** no pixels from the window are recorded or uploaded

#### Scenario: A window that becomes secure during capture is masked
- **GIVEN** Android session replay is recording
- **AND** the captured window does not have `FLAG_SECURE` when capture starts
- **WHEN** the window gains `FLAG_SECURE` before the captured frame is recorded
- **THEN** the recorded frame is fully masked

#### Scenario: A frame captured on a secure window stays masked after the flag clears
- **GIVEN** Android session replay is recording
- **AND** the captured window has `FLAG_SECURE` when capture starts
- **WHEN** the window loses `FLAG_SECURE` before the captured frame is recorded
- **THEN** the recorded frame is fully masked

#### Scenario: Touches on a secure window are not recorded
- **GIVEN** Android session replay is recording
- **AND** the window has `FLAG_SECURE`
- **WHEN** the user taps the window
- **THEN** no touch interaction is recorded for that tap
- **AND** the application still receives the tap

#### Scenario: A window without the flag follows the normal masking rules
- **GIVEN** Android session replay is recording
- **AND** a dialog window without `FLAG_SECURE` is shown over an activity window that has `FLAG_SECURE`
- **WHEN** a replay frame of the dialog window is captured
- **THEN** the dialog window is captured under the normal masking rules

### Requirement: Mobile SDKs read dedicated mobile masking keys

A mobile SDK that owns session replay capture SHALL read two optional remote masking flags from the
remote config `sessionRecording.masking.mobile` object: `maskAllText` and `maskAllImages`. Only the
boolean `true` has an effect. The SDK MUST NOT read any other key of `sessionRecording.masking`. The
web keys `maskAllInputs`, `maskTextSelector` and `blockSelector` MUST be
ignored on mobile, even when they are present.

`maskAllText` maps to the local all-text flag: `maskAllTextInputs` in posthog-ios, posthog-android,
posthog-react-native and posthog-kmp, and `maskAllTexts` in posthog-flutter. `maskAllImages` maps to
the local `maskAllImages` flag. Every other mobile masking setting, such as `maskAllSandboxedViews`,
`maskCustomPaint` and the posthog-flutter `textMaskPolicy`, stays local.

In posthog-flutter, a server `maskAllText: true` only turns the local `maskAllTexts` flag on. It MUST
NOT change `textMaskPolicy` or its precedence. When a `textMaskPolicy` is set, the policy decides how
text in the Flutter widget tree is masked, and `maskAllTexts` does not apply to those text nodes
(`posthog_flutter/lib/src/posthog_config.dart:813-817`, posthog-flutter `e2b720c012`).

This is new mobile behavior with no reference implementation yet. It diverges from the browser in key
names by decision: the browser reads the web keys (`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:682-713`, posthog-js `origin/main` `f05a993f9`).

#### Scenario: A mobile SDK reads the mobile keys
- **GIVEN** the cached remote config has `sessionRecording.masking.mobile` with `maskAllText: true`
- **AND** the local all-text flag is `false`
- **WHEN** the SDK installs session replay
- **THEN** the resolved all-text flag is `true`

#### Scenario: Web keys are ignored on mobile
- **GIVEN** the remote config has `sessionRecording.masking` with `maskAllInputs: true`, `maskTextSelector: "*"` and `blockSelector: "img"`
- **AND** it has no `mobile` object
- **AND** the local all-text and all-images flags are `false`
- **WHEN** a replay frame is captured
- **THEN** the resolved all-text flag is `false`
- **AND** the resolved all-images flag is `false`

#### Scenario: A Flutter text mask policy keeps its precedence over a server flag
- **GIVEN** a Flutter app sets `maskAllTexts: false` and a `textMaskPolicy` that masks digits only
- **AND** the remote config has `masking.mobile.maskAllText: true`
- **WHEN** Dart captures a frame of Flutter content with the text "Balance 2450"
- **THEN** the digits are masked
- **AND** the word "Balance" is not masked

### Requirement: The stricter side wins, per flag

A mobile SDK SHALL resolve each remote-controlled masking flag as `resolved = local OR (server == true)`. The resolved all-text flag combines the local all-text flag with `masking.mobile.maskAllText`.
The resolved all-images flag combines the local `maskAllImages` flag with `masking.mobile.maskAllImages`.

The server value counts only when it is the boolean `true`. A missing key, `false`, `null`, a value
of any other type, a missing `masking` object, a missing `mobile` object, `masking: null`, and a
`sessionRecording` value that is not an object (for example `false`) each leave the local
value unchanged. The server MUST NOT turn a local `true` into `false`. Changing the local flag in
code does not change the public API or its default.

This is new mobile behavior with no reference implementation yet. It diverges from the browser
by decision. The browser takes the client value first and falls back to the server value, so a local
`false` beats a server `true` (`lazy-loaded-session-recorder.ts:696-698`, test
`packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:1030-1041`).
Mobile follows the existing mobile rule that the more restrictive side wins for boolean switches:
posthog-android Logcat capture needs both local and remote on (`posthog-android/src/main/java/com/posthog/android/replay/internal/PostHogLogCatIntegration.kt:31-32`) and exception autocapture needs both (`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:830`), posthog-android `origin/main` `1577cfa5`.

#### Scenario: Server true turns on a mask the local value had off
- **GIVEN** the local all-text flag is `false`
- **AND** the remote config has `masking.mobile.maskAllText: true`
- **WHEN** a replay frame is captured
- **THEN** all text in the frame is masked

#### Scenario: Server false does not turn off a local mask
- **GIVEN** the local all-images flag is `true`
- **AND** the remote config has `masking.mobile.maskAllImages: false`
- **WHEN** a replay frame is captured
- **THEN** images in the frame are masked

#### Scenario: A missing key keeps the local value
- **GIVEN** the remote config has `masking.mobile` with only `maskAllImages: true`
- **AND** the local all-text flag is `true`
- **WHEN** a replay frame is captured
- **THEN** all text in the frame is masked
- **AND** images in the frame are masked

#### Scenario: A missing key does not mask when the local value is off
- **GIVEN** the remote config has `masking.mobile` with only `maskAllImages: true`
- **AND** the local all-text flag is `false`
- **WHEN** a replay frame is captured
- **THEN** all text in the frame is not masked by the category rule

#### Scenario: A value of the wrong type keeps the local value
- **GIVEN** the remote config has `masking.mobile.maskAllText` set to the string `"true"`, and `maskAllImages` set to `null`
- **AND** both local flags are `false`
- **WHEN** a replay frame is captured
- **THEN** both resolved flags are `false`
- **AND** the SDK does not throw

#### Scenario: Each flag resolves on its own
- **GIVEN** the local all-text flag is `true` and the local all-images flag is `false`
- **AND** the remote config has `masking.mobile.maskAllText: false` and `maskAllImages: true`
- **WHEN** a replay frame is captured
- **THEN** the resolved all-text flag is `true`
- **AND** the resolved all-images flag is `true`

### Requirement: Resolved masking follows the cached and live remote config

A mobile SDK SHALL apply the cached remote config's `masking.mobile` flags when session replay is installed, before any frame is captured under the cached config. It SHALL re-resolve the flags on every later remote config update, including one received mid-session, and apply the new values to the next captured frame without restarting replay. Capture reads the resolved value per frame. A cached layer, view hierarchy or mask rectangle computed under an older resolved value MUST NOT be reused.

When a remote config update makes a resolved flag go from `false` to `true`, including the first
live response of the process, the SDK MUST drop each frame not yet handed to the upload queue and
MUST NOT upload it. Those frames are:

- frames buffered before the first live remote config response, which were resolved against the
  cached config only
- frames held for the minimum recording duration
- a frame whose masks were computed under the previous resolved flags and which was not yet handed to
  the upload queue when the update arrived

A frame already handed to the upload queue is kept and uploaded. When no flag gets stricter, every
held frame is kept. An update that makes a resolved flag go from `true` to `false`
applies only to frames captured after it, and MUST NOT retroactively change frames already captured.

The drop MUST complete before the first frame captured with the stricter flags is buffered or
queued. An SDK MUST NOT mask new frames at once and drop the held looser frames later, such as after
a `/flags` response returns.

`masking: null` is the same as a missing `masking` object. A resolution from it follows the
`true` to `false` rule above: it applies only to frames captured after it and never changes frames
already captured.

A `sessionRecording` value that is not an object (for example `false`) also counts as missing
masking. Frames already captured MUST keep their masking. An SDK MAY keep the stricter resolved
flags until replay stops. Once replay stops, the next resolution treats the server values as
missing. A failed or absent first fetch keeps the cached flags and the held frames.

Dropped frames can hold the recording's only meta event and full snapshot. After a drop, the first
frame the SDK keeps MUST carry a fresh meta event and a full snapshot, as at the start of a
recording, so the recording still plays back. The SDK MUST reset any state that marks the meta event
or full snapshot as already sent, and any duplicate-frame detection, so an unchanged screen still
produces that full snapshot. A wrapper that captures frames itself, such as posthog-flutter for
Flutter content, MUST do the same for its own capture when a resolved flag changes or the native SDK
drops its buffer:

- reset its own state that marks the meta event as already sent, and its duplicate-frame detection
- drop each of its own frames that it captured under the looser flags and did not yet hand to the
  native SDK
- capture a fresh frame of an unchanged screen after a flag goes from `false` to `true`

`masking.mobile` is project-scoped config, not user-scoped state. `reset()` MUST NOT clear the
cached `masking.mobile` flags or the resolved masking flags. A session that starts after `reset()`
keeps the server masking until a later remote config update changes it.

This is new mobile behavior with no reference implementation yet. It diverges from the browser by
decision: the browser reads the masking config once, when the recorder starts
(`lazy-loaded-session-recorder.ts:2980-2985`), and does not re-resolve it mid-session.

In-progress implementations, not merged and not the reference: posthog-android
[PostHog/posthog-android#1008](https://github.com/PostHog/posthog-android/pull/1008) stamps each frame with a masking generation and
drops a stale frame in `PostHogReplayQueue` (`isMaskingStale`). posthog-ios
[PostHog/posthog-ios#1124](https://github.com/PostHog/posthog-ios/pull/1124) stamps `RRScreenshotFrame.maskingGeneration` and
drops a stale frame in `PostHogReplayQueue`.

#### Scenario: The cached config applies at start
- **GIVEN** the cached remote config has `masking.mobile.maskAllText: true`
- **AND** the local all-text flag is `false`
- **AND** no live remote config response has arrived yet
- **WHEN** the SDK starts replay and captures a frame
- **THEN** all text in the frame is masked

#### Scenario: A live update mid-session applies to the next frame
- **GIVEN** replay is recording with both resolved flags `false`
- **WHEN** a remote config update arrives with `masking.mobile.maskAllImages: true`
- **THEN** the next captured frame masks images
- **AND** replay is not restarted

#### Scenario: A server mask turned off applies to later frames only
- **GIVEN** replay is recording with the local all-text flag `false` and `masking.mobile.maskAllText: true` in the applied config
- **WHEN** a remote config update arrives with `masking.mobile.maskAllText: false`
- **THEN** the next captured frame does not mask text by the category rule
- **AND** frames captured earlier are not changed

#### Scenario: Frames buffered before the first live config are dropped when a flag gets stricter
- **GIVEN** no cached remote config has `masking.mobile`, and both resolved flags are `false`
- **AND** the SDK has buffered replay frames captured before the first live remote config response
- **WHEN** the first live response arrives with `masking.mobile.maskAllText: true`
- **THEN** the buffered frames are dropped and not uploaded
- **AND** frames captured after the response are masked

#### Scenario: Frames held for the minimum duration are dropped when a later update gets stricter
- **GIVEN** replay is recording with both resolved flags `false`
- **AND** the SDK holds unsent frames while the session is shorter than the minimum recording duration
- **WHEN** a remote config update arrives with `masking.mobile.maskAllText: true`
- **THEN** the held frames are dropped and not uploaded
- **AND** frames captured after the update are masked

#### Scenario: A frame collected before a flag gets stricter is dropped
- **GIVEN** replay is recording with both resolved flags `false`
- **AND** a frame is being collected under those flags
- **WHEN** a remote config update arrives with `masking.mobile.maskAllImages: true` before that frame is handed to the upload queue
- **THEN** that frame is not uploaded
- **AND** the next frame masks images

#### Scenario: Held frames are dropped before the first stricter frame is buffered
- **GIVEN** replay is recording with both resolved flags `false`
- **AND** the SDK holds an unsent frame captured under those flags
- **WHEN** a remote config update arrives with `masking.mobile.maskAllText: true`
- **AND** the SDK captures the next frame
- **THEN** the held frame is dropped before the next frame is buffered or queued
- **AND** the held frame is never uploaded
- **AND** the next frame is masked

#### Scenario: A null masking value counts as missing masking
- **GIVEN** replay is recording with the resolved all-text flag `true` only because `masking.mobile.maskAllText` is `true`
- **AND** the local all-text flag is `false`
- **WHEN** a remote config update arrives with `masking: null`
- **THEN** frames already captured are not changed
- **AND** frames captured after it use the local all-text flag

#### Scenario: A non-object sessionRecording value counts as missing masking
- **GIVEN** replay is recording with the resolved all-text flag `true` only because `masking.mobile.maskAllText` is `true`
- **AND** the local all-text flag is `false`
- **WHEN** a remote config update arrives with `sessionRecording: false`
- **THEN** frames already captured are not changed
- **AND** after replay stops the next resolution uses the local flags

#### Scenario: A failed first fetch keeps the cached flags and held frames
- **GIVEN** the cached remote config has `masking.mobile.maskAllText: true`
- **AND** the SDK holds unsent frames captured under the cached resolved flags
- **WHEN** the first remote config fetch fails or returns no config
- **THEN** the resolved all-text flag stays `true`
- **AND** the held frames are kept and uploaded

#### Scenario: A frame already in the upload queue is kept when a flag gets stricter
- **GIVEN** replay is recording with both resolved flags `false`
- **AND** a frame captured under those flags was already handed to the upload queue
- **WHEN** a remote config update arrives with `masking.mobile.maskAllText: true`
- **THEN** that frame is still uploaded
- **AND** frames captured after the update are masked

#### Scenario: The recording still plays back after a drop
- **GIVEN** no cached remote config has `masking.mobile`, and both resolved flags are `false`
- **AND** the SDK has buffered the recording's meta event and first full snapshot before the first live remote config response
- **AND** the screen does not change after that
- **WHEN** the first live response arrives with `masking.mobile.maskAllText: true`
- **THEN** the buffered frames are dropped and not uploaded
- **AND** the next frame the SDK keeps includes a meta event and a full snapshot with text masked
- **AND** the recording plays back from that frame

#### Scenario: A Flutter wrapper recovers after a flag gets stricter
- **GIVEN** a Flutter app is recording Flutter content with both resolved flags `false`
- **AND** Dart holds a frame captured under those flags that it did not yet hand to the native SDK
- **AND** the screen does not change after that
- **WHEN** a remote config update arrives with `masking.mobile.maskAllText: true`
- **THEN** that frame is not uploaded
- **AND** Dart captures a fresh frame of the unchanged screen with text masked
- **AND** that frame carries a meta event and a full snapshot

#### Scenario: Frames buffered before the first live config are kept when nothing gets stricter
- **GIVEN** the SDK has buffered replay frames captured before the first live remote config response
- **AND** the cached resolved flags are `true` and `false`
- **WHEN** the first live response resolves to the same two values
- **THEN** the buffered frames are kept and uploaded

#### Scenario: Server masking survives reset
- **GIVEN** the applied remote config has `masking.mobile.maskAllText: true`
- **AND** the local all-text flag is `false`
- **WHEN** the app calls `reset()`
- **AND** replay captures a frame in the next session
- **THEN** all text in the frame is masked

### Requirement: Log once when the server turns on a mask the local value had off

A debug log entry for a mask that the server turned on SHALL name the flag. A mobile SDK SHOULD
write one debug-level log entry when a resolved flag is `true` only because the server value is
`true` and the local value is `false`. It is written once per flag per SDK instance and MUST NOT be written when the local value is already `true`.
It MUST NOT be a warning or an error and MUST NOT change capture.

This is new mobile behavior with no reference implementation yet. The browser warns once when a client value shadows a different project value (`lazy-loaded-session-recorder.ts:721-764`, tests `lazy-sessionrecording.test.ts:6729-6799`). That warning is for the opposite case, because there the client value wins. Mobile logs when the server adds a mask, because the app's local value no longer decides.

#### Scenario: The server turns on a mask the local value had off
- **GIVEN** the local all-text flag is `false`
- **AND** debug logging is on
- **WHEN** a remote config with `masking.mobile.maskAllText: true` is applied twice
- **THEN** one debug log entry names the all-text flag
- **AND** no second entry is written for that flag

#### Scenario: No log when the local value was already on
- **GIVEN** the local all-text flag is `true`
- **WHEN** a remote config with `masking.mobile.maskAllText: true` is applied
- **THEN** no entry is written for the all-text flag

### Requirement: Wrapper SDKs get the resolved flags from native

A wrapper SDK SHALL take the resolved masking flags from the native SDK that owns capture. It MUST NOT
re-implement the remote resolution on top of different inputs.

- posthog-react-native and posthog-kmp keep passing their local flags to the native SDK. The native
  SDK combines them with the remote value, so the wrapper needs no resolution logic.
- A wrapper that renders replay frames itself, such as posthog-flutter for Flutter content, SHALL
  read the resolved flags from the native SDK on each capture and mask with them. The native SDK
  exposes them through the replay state it already returns to the wrapper. Under Flutter, the Dart
  flag `maskAllTexts` combines with `maskAllText` the same way.
- posthog-ios and posthog-android expose the resolved values to wrappers. The local masking
  flags keep their names, types and defaults.

A wrapper SDK MUST NOT read the local flag alone for content it renders after the native SDK has
resolved a stricter value.

This is new mobile behavior with no reference implementation yet.

#### Scenario: React Native and KMP rely on native resolution
- **GIVEN** a React Native app passes `maskAllTextInputs: false` to the native SDK
- **AND** the remote config has `masking.mobile.maskAllText: true`
- **WHEN** a replay frame is captured
- **THEN** all text in the frame is masked

#### Scenario: Flutter content follows the resolved flags
- **GIVEN** a Flutter app sets `maskAllTexts: false`
- **AND** the remote config has `masking.mobile.maskAllText: true`
- **WHEN** Dart captures a frame of Flutter content
- **THEN** the replay state it reads from native reports the resolved all-text flag as `true`
- **AND** the Flutter text in the frame is masked

#### Scenario: A wrapper sees a live update
- **GIVEN** a Flutter app is recording with the resolved all-images flag `false`
- **WHEN** a remote config update arrives with `masking.mobile.maskAllImages: true`
- **THEN** the next capture reads `true` from native
- **AND** images in that frame are masked

### Requirement: Always-mask rules are unchanged by remote masking

Remote `masking.mobile` flags MUST NOT change the rules in Behavior items 2, 3 and 7. Password and
secure fields, `ph-no-capture` or its platform equivalent, and explicit mask markers stay masked
whatever the resolved flags say. A resolved flag of `false` MUST NOT unmask them. Explicit unmask markers keep
their precedence over category masking, so a view marked unmasked stays unmasked when a server flag is `true`, as it does for a local flag.

This is new mobile behavior with no reference implementation yet. It adds no new masking categories.

#### Scenario: A server flag of false does not unmask a password field
- **GIVEN** the remote config has `masking.mobile.maskAllText: false`
- **AND** the local all-text flag is `false`
- **WHEN** a replay frame is captured with a password field containing "secret-password"
- **THEN** the frame does not contain "secret-password"

#### Scenario: A marked view stays masked
- **GIVEN** the remote config has `masking.mobile` with both flags `false`
- **AND** a view carries an explicit mask marker
- **WHEN** a replay frame is captured
- **THEN** the view is masked

#### Scenario: An unmask marker keeps its precedence
- **GIVEN** the remote config has `masking.mobile.maskAllText: true`
- **AND** a view carries an explicit unmask marker on a platform that supports one
- **WHEN** a replay frame is captured
- **THEN** that view is not masked by the category rule

### Requirement: Browser masking precedence is unchanged

Browser replay SHALL keep merging client `session_recording` masking options with the project's
remote `masking` object per field as `client ?? server`, applying the result when the recorder
starts, with `maskAllInputs` defaulting to `true`. Browser replay MUST NOT read `masking.mobile`.
This requirement records the baseline the mobile requirements diverge from and changes no browser
behavior.

Reference: posthog-js `origin/main` `f05a993f9`, `packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:682-713` (merge), `:721-764` (warning when a client value shadows a different project value), `:2980-2985` (applied at recorder start). Tests: `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:1030-1041` (client value overrides server value, in full and per field), `:6580` (remote masking options reach rrweb) and `:6729-6799` (shadow warning).

#### Scenario: The client value wins in the browser
- **GIVEN** `session_recording.maskAllInputs` is `false` in the client config
- **AND** the remote `masking` has `maskAllInputs: true` and `maskTextSelector: "*"`
- **WHEN** the recorder starts
- **THEN** rrweb receives `maskAllInputs` `false`
- **AND** rrweb receives `maskTextSelector` `"*"`

#### Scenario: The server value fills an unset client value in the browser
- **GIVEN** `session_recording.maskAllInputs` is unset in the client config
- **AND** the remote `masking` has `maskAllInputs: true` and `maskTextSelector: "*"`
- **WHEN** the recorder starts
- **THEN** rrweb receives `maskAllInputs` `true` and `maskTextSelector` `"*"`

#### Scenario: The browser ignores the mobile keys
- **GIVEN** the remote `masking` has `mobile: { maskAllText: true, maskAllImages: true }` and no web keys
- **AND** the client `session_recording` masking options are unset
- **WHEN** the recorder starts
- **THEN** rrweb receives the recorder's default masking options

### Requirement: Mobile replay header and body capture is opt-in

Where a mobile SDK records network requests into session replay, it SHALL record request and
response headers, and request and response bodies, only when the matching setting resolves to
enabled (see `session-replay-network-timing`). Headers and bodies are two independent settings.

None of the mobile SDKs in scope (`posthog-ios` at `e9a0df47cb`, `posthog-android` at `0175fcc83`,
`posthog-flutter` at `43b46e88`, `posthog-react-native` in `posthog-js` at `716704661`, and
`posthog-kmp` at `1099925`) exposes these options or reads
`sessionRecording.networkPayloadCapture` yet. `posthog-unity` has only a manual
`RecordNetworkRequest` helper and no remote config loader, so it is out of scope here for the same
reason as in `session-replay-network-timing`.

Each setting has a local boolean option and a remote value, and is enabled only when both are
`true`:

| Setting | Local option | Local default | Remote value |
|---|---|---|---|
| Headers | `captureNetworkHeaders` | `false` | `sessionRecording.networkPayloadCapture.recordHeaders` |
| Bodies | `captureNetworkBodies` | `false` | `sessionRecording.networkPayloadCapture.recordBody` |

The option names are the same on every mobile SDK that implements this capability. Where the options
live in the configuration follows each platform.

Only the boolean `true` counts as a remote opt-in. A missing key, `false`, `null`, a number (such as
`1` or `0`), a string (such as `"true"`), an object, an array, a missing or null
`networkPayloadCapture` object, and a `sessionRecording` value that is not an object (such as
`false` or `true`) each count as off. The SDK reads the remote values from the cached remote config
when replay starts and from every later remote config endpoint update. A feature flags response MUST
NOT change the remote values, even when it carries `sessionRecording.networkPayloadCapture`. Until a
remote config is available, cached or fetched, both settings are off.

The SDK SHALL check the resolved header and body settings when a request starts (so it does not read
or copy a body while body capture is off) and SHALL re-check them before invoking
`maskCapturedNetworkRequest` and again after it returns before queueing or emitting the record. If a
remote config update turns header capture or body capture off while a request or response-body read
is in flight (or while `maskCapturedNetworkRequest` is queued or running), the SDK MUST omit the
affected headers or bodies before `maskCapturedNetworkRequest` runs (when already off at that point)
and from the emitted record.

Headers and bodies SHALL be recorded only when session replay was active at request start and stayed
continuously active (excluding background capture pauses per `session-replay-network-timing`,
"Capture gates") until the record is placed in a replay batch. Automatic session rotation while
session replay remains continuously enabled (per `session-replay-network-timing`, "Delivery and
session") is not replay becoming inactive. A **replay stop** is either an explicit
`stopSessionRecording()` call (or its platform alias, setting an explicit stop when not opted out
per `stop-session-recording`, whether or not replay was active when called) or an active session
recording transitioning to disabled or stopped (excluding background capture pauses and automatic
session rotation while replay remains enabled).

- If an explicit stop was in effect at request start (via `stopSessionRecording()` or its platform
  alias, not yet cleared by `startSessionRecording()`, when not opted out per
  `stop-session-recording`) or any replay stop occurred at or after request start before the record
  is placed in a replay batch — whether in flight, in the pending post-copy queue, while
  `maskCapturedNetworkRequest` is queued or running, or across a wrapper bridge, and even if replay
  restarts before response completion, callback return, or queueing — the SDK MUST NOT read or copy
  body bytes while inactive or after replay stops, MUST discard any partial body copy, and MUST
  drop the entire network record before `maskCapturedNetworkRequest` runs or before placing the
  record in a replay batch (matching `session-replay-network-timing`, "Capture gates", for explicit
  `stopSessionRecording()`, and extending full-record drop to any active-to-inactive replay stop
  at or after request start whenever an SDK implements mobile replay header or body capture and
  either payload setting resolved to enabled at request start or `maskCapturedNetworkRequest` is
  supplied; pure timing-only SDKs follow `session-replay-network-timing`, "Capture gates", and
  already-batched records keep `stop-session-recording`'s pending-data finalization).
- Otherwise, if session replay was inactive at request start with no explicit stop in effect (such
  as awaiting a linked flag or event trigger, starting while remotely disabled before replay enables,
  or a wrapper SDK's managed-layer mirror being `unknown` before initial native sync) and replay is
  active before the record is placed in a replay batch with no replay stop at or after request start
  (and, for an `unknown` wrapper mirror, `stopGeneration == 0` and `lifecycleGeneration == 0`), the
  SDK MUST NOT read or copy body bytes for that request (neither before nor after replay activates)
  and MUST omit `requestHeaders`, `responseHeaders`, `requestBody` and `responseBody` before
  `maskCapturedNetworkRequest` runs and from any timing-only record emitted under
  `session-replay-network-timing`.

In wrapper or hybrid SDKs that capture headers or bodies in a managed runtime (`posthog-react-native`,
`posthog-flutter`), `isSessionReplayActive()` (and any native-owned remote gates) crosses an
asynchronous bridge or method channel (`posthog-react-native`
`packages/react-native/src/posthog-rn.ts:3973-3990` at `posthog-js` `716704661`; `posthog-flutter`
`posthog_flutter/lib/src/posthog_flutter_io.dart:1372-1384` at `43b46e88`). The managed layer MUST
NOT delay outgoing requests or responses waiting on an asynchronous bridge or channel call. Instead,
the native SDK pushes its gate state to a local synchronous in-memory mirror in the managed layer:

- `replayActive` (`boolean`),
- `optedOut` (`boolean`),
- `explicitlyStopped` (`boolean`, set by `stopSessionRecording()` or its platform alias when not
  opted out per `stop-session-recording`, even when replay has not yet activated, and cleared by
  `startSessionRecording()` when not opted out),
- a monotonic `replayActivationGeneration` integer (`0` before the first activation, then
  incremented to `1, 2, ...` on each activation and never reset when replay stops),
- a monotonic `stopGeneration` integer (`0` initially, then incremented to `1, 2, ...` on every
  replay stop — whether an active-to-inactive disable or a `stopSessionRecording()` call when not
  opted out per `stop-session-recording`, even while replay is not yet active; background capture
  pauses and automatic session rotation while replay remains enabled do not increment
  `stopGeneration` or change `replayActivationGeneration`),
- a process-monotonic `lifecycleGeneration` integer (`0` on the first `setup()`, incremented on
  every `reset()`, `optOut()`, `optIn()`, `close()`, and subsequent `setup()`, and never reset to
  `0`), and
- native-owned remote gate values (`capturePerformance`, `networkPayloadCapture`).

When the app calls `stopSessionRecording()` (or its platform alias) through the managed wrapper API
while `optedOut` is `false` (or while `optedOut` is unknown and the wrapper is not known opted out),
the managed layer MUST synchronously transition its local mirror (including out of `unknown`) into
`known-inactive` with `replayActive = false` and `explicitlyStopped = true`, and hold that local
stop against stale pre-stop native pushes (ignoring native pushes carrying pre-stop state — such as
`replayActive: true` with `stopGeneration` not greater than the value observed before the local stop,
or any push arriving while the mirror was `unknown` before the stop — until native confirms the stop
or the bridge call finishes). If the native `stopSessionRecording()` call completes as a no-op or
fails (for example, because the user was opted out or the wrapper did not own the native instance),
the managed layer MUST reconcile its mirror with current native state rather than leaving it
permanently stuck stopped. When the app calls `reset()`, `optOut()`, or `close()` through the
managed wrapper API, the managed layer MUST synchronously mark a local lifecycle invalidation that
drops any in-flight or pending managed-layer records started before that call and holds against stale
pre-lifecycle native pushes until the bridge call resolves and syncs the updated native mirror.
Managed `startSessionRecording()` (when not a no-op) MUST sync the updated native mirror state
before its returned Promise or Future resolves so requests started immediately afterward are not
dropped by push lag.

At request start, the managed layer reads one consistent snapshot of its local mirror, which is in
one of three mutually exclusive states: `unknown` (before the first native push and before any
managed `stopSessionRecording()` while not known opted out), `known-inactive` (either a native push
reported `replayActive == false` or a managed `stopSessionRecording()` transitioned the mirror into
`known-inactive` with `explicitlyStopped = true`), or `active` (a native push reported
`replayActive == true` with no pending local stop or lifecycle invalidation active). When the start
mirror is `unknown` or `known-inactive`, the managed layer MUST treat header and body capture as
`false` (no body read or copy, headers and bodies omitted); when `known-inactive` with
`explicitlyStopped` equal to `true`, the managed layer MUST drop the request without invoking
`maskCapturedNetworkRequest` or forwarding to native. Before and after `maskCapturedNetworkRequest`,
the managed layer re-checks its mirror: whenever the mirror is populated (no longer `unknown`), it
MUST drop the record if `optedOut` is `true`, if `explicitlyStopped` is `true`, if `replayActive`
is `false`, if `capturePerformance` is `false`, if `lifecycleGeneration` increased since request
start (or `lifecycleGeneration > 0` when the start mirror was `unknown`), if `stopGeneration`
increased since request start (or `stopGeneration > 0` when the start mirror was `unknown`), or
(when the start mirror was `active`) if `replayActivationGeneration` changed (within the stop-drop
scope defined above for non-explicit active-to-inactive stops). If the mirror is still `unknown` at
completion: when `maskCapturedNetworkRequest` is supplied, the managed layer MUST drop the record
locally (without invoking `maskCapturedNetworkRequest` or forwarding unmasked URLs to native); when
`maskCapturedNetworkRequest` is not supplied, timing-only forwarding proceeds to native's
synchronous gate check. If continuous replay, timing, and lifecycle gates stayed valid and only
`recordHeaders` or `recordBody` turned `false`, the managed layer strips the affected headers or
bodies.

When passing a finished record to the native SDK, the managed layer includes the start mirror state
(`unknown`, `known-inactive`, or `active`), the captured `replayActivationGeneration`,
`stopGeneration`, and `lifecycleGeneration` (all three absent/`null` when the start mirror was
`unknown`). On receipt, before queueing `$snapshot`, the native SDK MUST synchronously re-check its
gates across all three start-mirror cases:

- Always drop the entire record when `isSessionReplayActive()`, active session, opt-out, or remote
  `capturePerformance` fails, or when `reset()`, `optOut()`, or `close()` occurred after the request
  started (even if `optIn()`, a new session, or a new `setup()` made `isSessionReplayActive()` true
  again before native processed the bridge message).
- When the start mirror was `active`: drop the entire record if `lifecycleGeneration`,
  `replayActivationGeneration`, or `stopGeneration` changed since request start (catching any
  lifecycle change, stop, or stop-and-restart across the bridge, within the stop-drop scope defined
  above for non-explicit active-to-inactive stops); otherwise strip
  `requestHeaders`/`responseHeaders` and/or `requestBody`/`responseBody` when the matching
  native-owned `networkPayloadCapture` toggle is off.
- When the start mirror was `known-inactive` (a non-explicitly-stopped inactive start forwarded as
  timing-only): drop the entire record if `explicitlyStopped` is `true`, or if `lifecycleGeneration`
  or `stopGeneration` changed since request start; otherwise strip any headers and bodies as
  defense-in-depth while allowing timing-only recording.
- When the start mirror was `unknown` (before initial native sync, with no
  `maskCapturedNetworkRequest` configured): drop the entire record fail-closed whenever
  `explicitlyStopped` is `true`, `stopGeneration > 0`, or `lifecycleGeneration > 0` (clock-free: any
  stop or lifecycle change occurred at or before native receipt); otherwise strip any headers and
  bodies as defense-in-depth while allowing timing-only recording.

`sessionRecording.networkPayloadCapture` is project-scoped config, not user-scoped state. `reset()`
MUST NOT clear the cached or active `networkPayloadCapture` values; sessions after `reset()` keep
the last loaded remote values until a newer remote config response replaces them.

Headers and bodies attach only to network requests that the SDK already records under
`session-replay-network-timing` ("Capture gates", "Recorded URL", "Own ingestion requests" and
"Delivery and session"). When network request recording is off — because the local network timing
option is off, the remote `capturePerformance` network timing value is off, or session replay is not
active — the SDK MUST NOT record headers or bodies and MUST NOT read or copy a body. The
`posthog-ios` manual async wrappers (`postHogData`, `postHogUpload`, `postHogDownload`) MUST check
all three network timing gates (local `captureNetworkTelemetry`, remote `capturePerformance`, and
active session replay, including continuous active replay until the record is placed in a replay batch) in addition to the
header or body opt-in before recording headers or bodies or reading/copying a body (the timing-gate
exception in `session-replay-network-timing`, "Capture gates", applies to timing-only fields only),
while `maskCapturedNetworkRequest` (when supplied) still runs on any timing-only record those manual
wrappers emit.

Reference: the two settings and their remote keys come from `posthog-js` `origin/main` `716704661`
(`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:767-790`,
`packages/browser-common/src/replay/network-config.ts:46-47,300-305`,
`packages/types/src/posthog-config.ts:868,875`; tests
`packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:891-935` and
`packages/browser/src/__tests__/extensions/replay/config.test.ts:8-30`). The remote key is served to
every SDK (`posthog/models/remote_config.py:161` and
`rust/feature-flags/src/handler/session_recording.rs:86-89`, `PostHog/posthog` `origin/master`
`91bf421c399`). Mobile differs from the browser on purpose in six ways:

- Both sides must be `true`. In the browser a remote `true` is enough unless the local option is
  `false`. Mobile network timing already requires both local and remote to be on (`posthog-ios`
  `PostHog/Replay/Plugins/Network/PostHogSessionReplayNetworkPlugin.swift:76-94,182-185` at
  `e9a0df47cb`, `posthog-android`
  `posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:124-130` at `0175fcc83`, React
  Native `packages/react-native/src/posthog-rn.ts:4888` at `posthog-js` `716704661`).
- Only the boolean `true` counts. The browser also accepts per-direction objects and content-type
  lists (`packages/browser-common/src/types/network-recording.ts:6-7`, test
  `packages/browser/src/__tests__/extensions/replay/external/network-plugin.test.ts:254-281`).
- Network timing capture must be on. The browser installs network capture for headers or bodies
  alone (`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:787`).
- The options are named `captureNetworkHeaders` and `captureNetworkBodies`, next to
  `captureNetworkTelemetry`. The browser names are `recordHeaders` and `recordBody`.
- Session replay must stay continuously active from request start until the record is placed in a replay batch (excluding
  background capture pauses); `posthog-android` at `0175fcc83`
  (`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:46-52,145-163`) currently checks
  `isSessionReplayActive()` only at completion.
- Wrapper SDKs mirror replay-active state (and native-owned remote gates) locally and treat unknown
  state as off, then re-check synchronously on native before queueing `$snapshot`.

#### Scenario: Nothing is recorded by default
- **GIVEN** a mobile SDK that records network requests into session replay, with `captureNetworkHeaders` and `captureNetworkBodies` not set
- **AND** the remote config has `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": true }`
- **WHEN** the app makes a request with headers and a JSON body, and receives a JSON response
- **THEN** the recorded request has no `requestHeaders`, `responseHeaders`, `requestBody` or `responseBody`
- **AND** the SDK does not read or copy either body

#### Scenario: A local opt-in alone is not enough
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`
- **AND** the remote config has no `networkPayloadCapture` object
- **WHEN** the app makes a request with headers and a JSON body, and receives a JSON response
- **THEN** the recorded request has no `requestHeaders`, `responseHeaders`, `requestBody` or `responseBody`
- **AND** the SDK does not read or copy either body

#### Scenario: Each setting is enabled on its own
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`
- **AND** the remote config has `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": false }`
- **WHEN** the app makes a request with headers and a JSON body, and receives a JSON response
- **THEN** the recorded request has `requestHeaders` and `responseHeaders`
- **AND** it has no `requestBody` or `responseBody`

#### Scenario: A remote value that is not the boolean true is ignored
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`
- **AND** the remote config has `sessionRecording.networkPayloadCapture: { "recordHeaders": 1, "recordBody": { "request": true, "response": true } }`
- **WHEN** the app makes a request with headers and a JSON body, and receives a JSON response
- **THEN** the recorded request has no `requestHeaders`, `responseHeaders`, `requestBody` or `responseBody`

#### Scenario: Nothing is recorded before a remote config is available
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`
- **AND** no remote config is cached and none has been fetched yet
- **WHEN** the app makes a request
- **THEN** no network request, headers or bodies are recorded into replay for it

#### Scenario: Headers and bodies need network request recording
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`
- **AND** the remote config has `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": true }`
- **AND** the remote config has `capturePerformance: { "network_timing": false }`
- **WHEN** the app makes a request
- **THEN** no network request is recorded into replay
- **AND** the SDK does not read or copy either body

#### Scenario: A remote config update disabling body capture drops an in-flight response body
- **GIVEN** `captureNetworkBodies` is `true`, network timing capture is on, and the loaded remote config has `sessionRecording.networkPayloadCapture: { "recordBody": true }`
- **AND** a `200` JSON response arrives in two chunks and the app reads the first chunk
- **WHEN** a remote config update arrives with `sessionRecording.networkPayloadCapture: { "recordBody": false }` before the app reads the second chunk and reaches EOF
- **THEN** one replay network record is emitted with the request's timing fields and no `responseBody`

#### Scenario: A feature flags response does not change remote payload capture settings
- **GIVEN** `captureNetworkHeaders` is `true`, network timing capture is on, and the loaded remote config has `sessionRecording.networkPayloadCapture: { "recordHeaders": true }`
- **WHEN** a `/flags` response arrives carrying `sessionRecording: { "networkPayloadCapture": { "recordHeaders": false } }`
- **AND** the app makes a request with `Content-Type: application/json`
- **THEN** the recorded request still includes `requestHeaders` with `content-type: application/json`

#### Scenario: Remote payload capture settings survive reset
- **GIVEN** `captureNetworkHeaders` is `true`, network timing capture is on, and the loaded remote config has `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": false }`
- **WHEN** the app calls `reset()`
- **AND** a request with `Content-Type: application/json` starts and completes while session replay is active in the new session, before a newer remote config arrives
- **THEN** the recorded request in the new session includes `requestHeaders` with `content-type: application/json`

#### Scenario: A request sent while replay is explicitly stopped is dropped even if replay restarts
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`, network timing capture is on, and remote `recordHeaders` and `recordBody` are `true`
- **AND** session replay is explicitly stopped via `stopSessionRecording()`
- **WHEN** the app sends a `POST` request with `Content-Type: application/json` and a JSON body
- **AND** `startSessionRecording()` restarts session replay before the `200` JSON response finishes
- **THEN** the SDK does not read or copy either body
- **AND** no replay network record is emitted for that request

#### Scenario: A request sent before initial replay activation omits headers and bodies if replay activates before completion
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`, network timing capture is on, and remote `recordHeaders` and `recordBody` are `true`
- **AND** session replay has not yet activated because it is awaiting a linked flag or event trigger, with no explicit stop in effect
- **WHEN** the app sends a `POST` request with `Content-Type: application/json` and a JSON body
- **AND** the linked flag or event trigger activates session replay before the `200` JSON response finishes
- **THEN** the SDK does not read or copy either body for that request
- **AND** any emitted record has no `requestHeaders`, `responseHeaders`, `requestBody` or `responseBody`

#### Scenario: Stopping replay mid-stream discards a partial body copy and drops the record even if replay restarts
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`, network timing capture is on, remote `recordHeaders` and `recordBody` are `true`, and session replay is active
- **AND** a `200` JSON response arrives in two chunks and the app reads the first chunk
- **WHEN** `stopSessionRecording()` stops session replay after the first chunk and `startSessionRecording()` restarts it before the app reads the second chunk and reaches EOF
- **THEN** the SDK discards the partial copy and stops copying while replay is inactive and after it stops
- **AND** no replay network record is emitted for that request

#### Scenario: Disabling active replay via remote config mid-stream drops the record even if re-enabled before completion
- **GIVEN** `captureNetworkHeaders` and `captureNetworkBodies` are `true`, network timing capture is on, remote `recordHeaders` and `recordBody` are `true`, and session replay is active
- **AND** request A (`https://api.example.com/remote-stop`) receives a `200` JSON response in two chunks and the app reads the first chunk
- **WHEN** a remote config update disables session replay (`sessionRecording: false`) after the first chunk and a later remote config update re-enables session replay (`sessionRecording: { "networkPayloadCapture": { "recordHeaders": true, "recordBody": true } }`) before the app reads the second chunk and reaches EOF (without calling `stopSessionRecording()`)
- **AND** request B (`https://api.example.com/after-remote-enable`) then starts and completes with a `200` JSON response while session replay remains active
- **THEN** the SDK discards the partial copy for request A and emits no replay network record for `https://api.example.com/remote-stop`
- **AND** one replay network record is emitted for `https://api.example.com/after-remote-enable` with its `requestHeaders` and `responseBody`

#### Scenario: A wrapper SDK treats unknown mirrored replay state as off and re-checks natively before queueing
- **GIVEN** a wrapper SDK (`posthog-react-native` or `posthog-flutter`) initialized with `captureNetworkHeaders` and `captureNetworkBodies` set to `true`, local network timing on, remote `capturePerformance: true`, and remote `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": true }`
- **AND** its managed-layer local mirror of replay-active state is initially unknown (before the first native state push arrives)
- **WHEN** the app sends a `POST` request to `https://api.example.com/startup` with `Content-Type: application/json` and a JSON body while the mirror is unknown (while native replay is already active with no stop before request start or before its record is queued)
- **THEN** any emitted `rrweb/network@1` item for `https://api.example.com/startup` omits `requestHeaders`, `responseHeaders`, `requestBody` and `responseBody`
- **WHEN** the initial native state push sets the mirror to active and a second `POST` request to `https://api.example.com/active` completes while native replay stays active
- **THEN** one `rrweb/network@1` item is emitted for `https://api.example.com/active` with `requestHeaders` and `requestBody`/`responseBody`
- **WHEN** a third `POST` request to `https://api.example.com/payload-off` completes with `Content-Type: application/json` and a JSON body while the mirror still reports `recordHeaders: true` and `recordBody: true`, and native receives a remote config update setting `sessionRecording.networkPayloadCapture` to `{ "recordHeaders": false, "recordBody": false }` before receiving that record across the bridge
- **THEN** one `rrweb/network@1` item is emitted for `https://api.example.com/payload-off` with its timing fields and omits `requestHeaders`, `responseHeaders`, `requestBody` and `responseBody`
- **WHEN** after native processes `https://api.example.com/payload-off`, remote `sessionRecording.networkPayloadCapture` is restored to `{ "recordHeaders": true, "recordBody": true }`, a fourth `POST` request to `https://api.example.com/restarted` completes while the mirror still reports the prior active generation, and native stops and restarts session replay before receiving that record across the bridge
- **THEN** the native SDK drops the record for `https://api.example.com/restarted` and no `rrweb/network@1` item is emitted for it
- **WHEN** a fifth `POST` request to `https://api.example.com/dropped` completes while the mirror still reports active, and native session replay stops before the native SDK receives the record across the bridge
- **THEN** the native SDK synchronously re-checks `isSessionReplayActive()` and drops the record instead of queueing `$snapshot`

#### Scenario: A wrapper SDK drops pre-sync requests when replay stopped before native receipt
- **GIVEN** a wrapper SDK (`posthog-react-native` or `posthog-flutter`) initialized with `captureNetworkHeaders` and `captureNetworkBodies` set to `true`, local network timing on, remote `capturePerformance: true`, and remote `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": true }`
- **AND** `stopSessionRecording()` was called on native before the initial native state push arrived, so `explicitlyStopped` is in effect (`stopGeneration > 0`) while the managed-layer local mirror is still `unknown`
- **WHEN** the app sends a `POST` request to `https://api.example.com/stopped-startup` with `Content-Type: application/json` and a JSON body while the mirror is still `unknown`
- **AND** `startSessionRecording()` runs on native before the native SDK receives the record for `https://api.example.com/stopped-startup` across the bridge
- **AND** after native pushes `active` (with `stopGeneration: 1`) to the managed mirror, the app sends a `POST` request to `https://api.example.com/post-sync-active` with `Content-Type: application/json` and a JSON body that completes while replay stays active
- **THEN** the native SDK drops the record for `https://api.example.com/stopped-startup` (because `stopGeneration > 0`) and no `rrweb/network@1` item is emitted for it
- **AND** one `rrweb/network@1` item is emitted for `https://api.example.com/post-sync-active` with `requestHeaders` and `requestBody`/`responseBody`

#### Scenario: A wrapper SDK holds a managed stop against stale pre-stop native pushes and syncs on start
- **GIVEN** a wrapper SDK (`posthog-react-native` or `posthog-flutter`) initialized with `captureNetworkHeaders` and `captureNetworkBodies` set to `true`, local network timing on, remote `capturePerformance: true`, remote `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": true }`, a `maskCapturedNetworkRequest` callback that records every call, and an active mirrored replay state (`optedOut` is `false`)
- **WHEN** the app calls `stopSessionRecording()` through the managed API while the native stop bridge call is delayed
- **AND** a stale pre-stop native push reporting `active` arrives before the native stop completes
- **AND** the app sends a `POST` request to `https://api.example.com/stale-push-after-stop` with `Content-Type: application/json` and a JSON body that completes with a `200` JSON response while the native stop is still in flight
- **THEN** the SDK does not read or copy either body for `https://api.example.com/stale-push-after-stop`, does not invoke `maskCapturedNetworkRequest`, and emits no `rrweb/network@1` item for it
- **WHEN** the native stop completes, the app awaits `startSessionRecording()` through the managed API, and sends a `POST` request to `https://api.example.com/after-awaited-start` with `Content-Type: application/json` and a JSON body that completes with a `200` JSON response immediately after `startSessionRecording()` resolves
- **THEN** one `rrweb/network@1` item is emitted for `https://api.example.com/after-awaited-start` with `requestHeaders` and `requestBody`/`responseBody`

#### Scenario: A wrapper SDK drops pre-sync requests locally when a masking callback is configured
- **GIVEN** a wrapper SDK (`posthog-react-native` or `posthog-flutter`) initialized with `captureNetworkHeaders` and `captureNetworkBodies` set to `true`, local network timing on, remote `capturePerformance: true`, remote `sessionRecording.networkPayloadCapture: { "recordHeaders": true, "recordBody": true }`, and a `maskCapturedNetworkRequest` callback that records every call and returns `null` for URLs containing `/login`
- **AND** its managed-layer local mirror of replay-active state is initially `unknown` (while native replay is already active)
- **WHEN** the app sends a `GET` request to `https://api.example.com/login` that completes with status `200` while the mirror is still `unknown`
- **THEN** the managed layer drops the request locally without invoking `maskCapturedNetworkRequest` or forwarding it to native, and no `rrweb/network@1` item is emitted for `https://api.example.com/login`
- **WHEN** the initial native state push sets the mirror to `active` and the app sends a `GET` request to `https://api.example.com/allowed` that completes with status `200` and a JSON body while replay stays active
- **THEN** `maskCapturedNetworkRequest` is invoked for `https://api.example.com/allowed` and one `rrweb/network@1` item is emitted for it

### Requirement: Mobile replay redacts sensitive headers

Where a mobile SDK records network headers into session replay, it SHALL replace the value of every
sensitive request and response header with the exact string `redacted` before the headers are passed
to `maskCapturedNetworkRequest`, added to the replay (`$snapshot`) queue, written to disk or passed
across an SDK boundary. The header name stays (normalized to lower
case per "Mobile replay network records use the browser field names"). This applies whether or not a
callback is supplied, regardless of the header value (including an empty string, whitespace, or
multiple values for that header name, which collapse to a single `redacted` value).

A header is sensitive when its name, compared without regard to case, is one of `authorization`,
`x-forwarded-for`, `cookie`, `set-cookie`, `x-api-key`, `x-real-ip`, `remote-addr`, `forwarded`,
`proxy-authorization`, `x-csrf-token`, `x-csrftoken`, `x-xsrf-token`, `location`, or contains one of
`auth`, `token`, `secret`, `session`, `api-key`, `apikey`, `api_key`, `credential`, `password`,
`passwd`, `cookie`, `csrf`, `xsrf`, `appcheck`, `jwt`.

The 13 exact names and 15 substrings keep `Content-Location` and `X-*-Location` headers (such as
`X-User-Location` or `X-Geo-Location`, unless the header name also matches a sensitive substring
such as `X-Session-Location`) unredacted while redacting unfollowed `3xx` `Location`
redirect targets (which can carry OAuth codes or fragments such as `#access_token=...`),
`X-Firebase-AppCheck` tokens, and `X-JWT*` headers. Redacting exact `location` also redacts
`201 Created` `Location` headers (tracked as a trade-off in
`openspec/changes/archive/2026-12-22-add-mobile-replay-network-headers-bodies/design.md`).

The SDK records the headers it can read from the request and response objects of its capture hook.
Headers that the platform network stack adds after that hook are not recorded. When the HTTP client
follows redirects (see `session-replay-network-timing`, "Recorded URL"), `requestHeaders` come from
the app's request and `responseHeaders` come from the final response, not from intermediate `3xx`
responses. Non-200 HTTP responses (such as `401` or `500`) have their headers recorded and redacted
under the same rules. When a request fails before any response arrives (see
`session-replay-network-timing`, "Requests without a response"), `responseHeaders` is omitted.

Reference: `packages/browser-common/src/replay/network-config.ts:88-157`, tests
`packages/browser/src/__tests__/extensions/replay/config.test.ts:90-116,372-388,406-433,511-527`,
`posthog-js` `origin/main` `716704661` (which currently lists 12 unique exact names — `authorization`
appears twice at lines 89 and 91 — and 13 substrings). Adding exact `location` and substrings
`appcheck` and `jwt` is new mobile behavior, tracked as a follow-up for `posthog-js`.

#### Scenario: A known sensitive header is redacted in both directions
- **GIVEN** header capture is enabled with no callback
- **AND** a request has `Authorization: Bearer 123` and `Content-Type: application/json`
- **AND** its response has `Set-Cookie: session=secret`
- **WHEN** the request is recorded into replay
- **THEN** the recorded request header `authorization` has the value `redacted`
- **AND** the recorded response header `set-cookie` has the value `redacted`
- **AND** the recorded request header `content-type` has the value `application/json`

#### Scenario: A custom credential-shaped header is redacted without regard to case
- **GIVEN** header capture is enabled
- **AND** a request has `X-Gist-Encoded-User-Token: abc` and `AuThOrIzAtIoN:   `
- **AND** its response has `X-Session-Id: xyz`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `x-gist-encoded-user-token`, `authorization` and `x-session-id` values are all `redacted`

#### Scenario: The callback never sees a sensitive header value
- **GIVEN** header capture is enabled with a callback that returns its input
- **AND** a request has `Authorization: Bearer 123`
- **WHEN** the request is recorded into replay
- **THEN** the callback input has `redacted` as the `authorization` value
- **AND** `Bearer 123` is not recorded

#### Scenario: Headers on an error status response are recorded and redacted
- **GIVEN** header capture is enabled
- **AND** a request receives a `401` response with `WWW-Authenticate: Bearer realm="api"` and `X-Request-Id: req-42`
- **WHEN** the request is recorded into replay
- **THEN** the recorded response header `www-authenticate` has the value `redacted`
- **AND** the recorded response header `x-request-id` has the value `req-42`

#### Scenario: Followed redirects record headers from the final response
- **GIVEN** header capture is enabled
- **AND** `https://api.example.com/old` answers with a `302` redirect carrying `X-Hop: first` to `https://api.example.com/new`, which answers with `200` and `X-Hop: final`
- **WHEN** the app requests `https://api.example.com/old` and the HTTP client follows the redirect
- **THEN** one request is recorded with `responseHeaders` containing `x-hop: final`

#### Scenario: Mobile-specific sensitive headers are redacted without over-redacting location variants
- **GIVEN** header capture is enabled with no callback
- **AND** a request has `X-Firebase-AppCheck: appcheck-tok`, `X-JWT: jwt-val`, `X-JWT-Assertion: assertion-val`, `X-User-Location: home` and `Content-Type: application/json`
- **AND** its unfollowed `302` response has `Location: myapp://callback?code=abc#access_token=xyz`, `Content-Location: /v1/item` and `X-Geo-Location: EU`
- **WHEN** the request is recorded into replay
- **THEN** the recorded request headers `x-firebase-appcheck`, `x-jwt` and `x-jwt-assertion` and the recorded response header `location` all have the value `redacted`
- **AND** `x-user-location` is `home`, `content-type` is `application/json`, `content-location` is `/v1/item` and `x-geo-location` is `EU`

### Requirement: Mobile replay records only bodies it can read without affecting the app

Where a mobile SDK records network bodies into session replay, it SHALL record a body only when it
can copy and decode it as text without consuming, changing, blocking or failing the request or
response the app uses. Eligible bodies on non-200 HTTP responses (such as `400` or `500` JSON error
bodies) and on the final response of a followed redirect SHALL be evaluated under the same rules.

For each request body and each response body, the SDK SHALL apply the following checks in order:

1. **Absent, bodyless or excluded (omit key without copying or buffering body bytes):** The SDK MUST
   omit the body key, MUST NOT copy or buffer body bytes, and MUST NOT add a body-capture wrapper
   when:
   - no body is present (such as a `GET` or `HEAD` request with no payload, a response to a `HEAD`
     request, a `1xx`, `204` or `304` response, a request or response declaring `Content-Length: 0`,
     or a request that failed before any response arrived);
   - the `Content-Type` header value contains `image/`, `video/`, `audio/`, `font/`,
     `application/octet-stream`, `application/pdf`, `application/zip`, `application/wasm`,
     `application/proto`, `+proto`, `application/x-protobuf`, `application/protobuf`,
     `application/x-google-protobuf`, `application/vnd.google.protobuf` or `application/grpc`,
     compared without regard to case (including when parameters such as `; charset=utf-8` or
     suffixes such as `application/connect+proto`, `application/grpc+proto` and
     `application/grpc-web` follow);
   - for a request, the body is a one-shot or streamed source that reading would consume;
   - for a response, the `Content-Type` header value contains `text/event-stream`, compared without
     regard to case;
   - the message carries a `Content-Encoding` header value other than `identity` (such as `gzip`,
     `deflate`, `br` or `zstd`, compared without regard to case) that the HTTP client did not
     transparently decompress before the capture hook observes the bytes.
2. **Host deny list (`<hostname> is in deny list` without copying or buffering body bytes):**
   Otherwise, when the request URL's lower-case host name ends with one of `.lr-ingest.io`,
   `.ingest.sentry.io`, `.clarity.ms`, `google-analytics.com`, `analytics.google.com`,
   `nr-data.net`, `datadoghq.com`, `datadoghq.eu`, `ddog-gov.com`, `segment.io`, `rudderstack.com`,
   `amplitude.com`, `mixpanel.com`, `hotjar.com`, `hotjar.io` or `fullstory.com`, the SDK MUST NOT
   copy or buffer body bytes, MUST NOT add a body-capture wrapper, and SHALL record
   `<hostname> is in deny list` (using the lower-case host name).
3. **Declared size over the limit (size marker without copying or buffering body bytes):**
   Otherwise, when a valid positive `Content-Length` is greater than `1,000,000`, the SDK MUST NOT
   copy or buffer body bytes, MUST NOT add a body-capture wrapper, and SHALL record
   `[SessionReplay] Body too large to record (> 1000000 bytes)` (see "Mobile replay bounds the size
   of a recorded body"). A declared `Content-Length` at or below `1,000,000` (including a compressed
   wire `Content-Length` on a transparently decompressed message) still enters step 4's bounded
   decompressed copy.
4. **Bounded copy and text decoding:** Otherwise, the SDK copies at most `1,000,000` raw bytes (see
   "Mobile replay bounds the size of a recorded body"). If `0` bytes were copied when the body
   finishes, the body key is omitted. Otherwise, if the total passed `1,000,000` bytes, the size
   marker is recorded; else the SDK decodes the copied bytes strictly using the text charset
   declared in `Content-Type` when supported by the platform (defaulting to UTF-8). If the bytes are
   not valid text in that encoding (for example, raw protobuf bytes, binary payloads without a
   `Content-Type`, or binary file parts in `multipart/form-data`), or if the decoded string contains
   any ASCII control character other than `\t` (`U+0009`), `\n` (`U+000A`) and `\r` (`U+000D`) —
   specifically `U+0000`–`U+0008`, `U+000B`–`U+000C`, `U+000E`–`U+001F` or `U+007F` — the SDK MUST
   omit the body key and MUST NOT emit lossy `U+FFFD` replacement characters, Latin-1 mojibake or
   base64.

A response reaching step 4 (including one with a missing, negative such as `-1`, or non-numeric
`Content-Length`) is copied passively. The SDK MUST NOT read a response body ahead of the app or
wait on the network for it: when the platform delivers a response body incrementally as a stream,
the SDK copies bytes only as the app reads them and follows these emission rules:

- **Hold until completion:** When copying an eligible response stream in step 4, the SDK holds
  record emission until the response body finishes (reaches end-of-stream, the HTTP client's
  completion signal, or delivers all bytes of a valid declared `Content-Length` when
  `Content-Length` measures the uncompressed bytes visible at the capture hook — never a compressed
  wire `Content-Length` preserved on a transparently decompressed stream), is closed or cancelled by
  the app, or fails with a read error, and uses that completion, close/cancel or failure timestamp
  as the request end for `duration` (see `session-replay-network-timing`, "Request start and
  duration").
- **Bodyless or body-skipped responses:** Responses handled by steps 1, 2 or 3 do not copy or buffer
  body bytes and do not add a body-capture wrapper, emitting per the normal timing rules of
  `session-replay-network-timing`. An existing zero-copy timing wrapper used under
  `session-replay-network-timing` (such as `posthog-android`'s `PostHogNetworkTimingResponseBody`,
  `posthog/src/main/java/com/posthog/internal/PostHogNetworkTimingResponseBody.kt`, wired at
  `posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:70-89,311-327` at `0175fcc83`,
  whose `hasBodyToRead` does not inspect `Content-Type`) is permitted on non-bodyless responses,
  including `text/event-stream`; `session-replay-privacy` only forbids copying or buffering body bytes
  and adding a body-capture wrapper on `text/event-stream` (omitting `responseBody`), leaving
  zero-copy timing wrappers to `session-replay-network-timing`. Truly bodyless responses (`HEAD`,
  `1xx`, `204`, `304`, `Content-Length: 0`) MUST NOT be wrapped even for timing. A step 2 (denied
  host) or step 3 (declared `Content-Length > 1,000,000`) response wrapped only for timing keeps its
  placeholder marker when the response finishes, closes early or fails mid-body, because the marker
  comes from the URL host or headers without copying partial body bytes. When a step 1, 2 or 3
  response is wrapped in a zero-copy timing wrapper under `session-replay-network-timing` and closes
  early or fails mid-body before completion, `transferSize` is omitted per
  `session-replay-network-timing` ("Transfer size"), while step 2 and step 3 responses keep their
  placeholder `responseBody` marker.
- **Early close, cancel or read error:** If the app closes or cancels a step 4 response before the
  response body finishes, or a read error cuts off the response body, the SDK discards the partial
  copy and omits both `transferSize` (per `session-replay-network-timing`, "Transfer size") and
  `responseBody` from the emitted record.
- **Unread response stream:** If the app never reads or closes an eligible response stream that the
  SDK wrapped in step 4, no record is emitted for that request.

An error introduced by replay capture (while inspecting, copying or decoding a body) MUST NOT reach
the app, MUST NOT fail or delay the request past the copy itself, MUST omit only that failed body
while recording the rest of the request as usual, and MUST NOT stop later requests from being
recorded. Conversely, an original transport or response-stream read error from the underlying HTTP
call MUST NOT be swallowed: the wrapper MUST discard any partial body copy, finalize the replay item
without `responseBody` (per `session-replay-network-timing`), and forward the original error to the
app unchanged.

Reference: binary content types and evaluation order
`packages/browser-common/src/replay/network-plugin.ts:200-209,253,991-1025`, test
`packages/browser/src/__tests__/extensions/replay/external/network-plugin.test.ts:282-329`. Host
deny list `packages/browser-common/src/replay/network-config.ts:60-84`,
`packages/browser-common/src/replay/denylist.ts:17-32`, and
`packages/browser-common/src/replay/network-plugin.ts:305-312,599-602,789-792,806-811`, tests
`packages/browser/src/__tests__/extensions/replay/external/denylist.test.ts:5-26` and
`packages/browser/src/__tests__/extensions/replay/config.test.ts:301-349`. Stream request bodies are
not read at `packages/browser-common/src/replay/network-plugin.ts:988-1001`. The host request still
runs when recording throws at
`packages/browser-common/src/replay/network-plugin.ts:957-970,1002-1004`, tests
`packages/browser/src/__tests__/extensions/replay/external/network-plugin.test.ts:1129-1280`. All
`posthog-js` `origin/main` `716704661`. Omitting absent bodies before checking the host deny list
matches `posthog-js`'s `XMLHttpRequest` path
(`packages/browser-common/src/replay/network-plugin.ts:305-312`; `fetch` at `:789-792,991-1001`
writes the deny marker even when no request body was sent). Strict text decoding (omitting undecoded
`Content-Encoding` and invalid UTF-8 bytes rather than lossy `TextDecoder` replacement at
`packages/browser-common/src/replay/network-plugin.ts:757`), excluding protobuf, ConnectRPC and gRPC
content types (`application/proto`, `+proto`, `application/x-protobuf`, `application/protobuf`,
`application/x-google-protobuf`, `application/vnd.google.protobuf` and `application/grpc`),
rejecting decoded strings containing ASCII control characters other than `\t`, `\n` and `\r`
(`U+0000`–`U+0008`, `U+000B`–`U+000C`, `U+000E`–`U+001F` and `U+007F`) as a best-effort heuristic
for unlabelled binary payloads (see
`openspec/changes/archive/2026-12-22-add-mobile-replay-network-headers-bodies/design.md` for the
single-field/fields-4–15 protobuf edge case), the `text/event-stream` rule, copying only as the app
reads, and the stream emission rules above are new mobile behavior: the browser refuses chunked
responses
(`packages/browser-common/src/replay/network-plugin.ts:576-605`) and stops a cloned body read after
500 ms (`packages/browser-common/src/replay/network-plugin.ts:612`).

#### Scenario: A binary body is not recorded
- **GIVEN** body capture is enabled
- **AND** a response has `Content-Type: IMAGE/PNG`
- **WHEN** the request completes
- **THEN** the recorded request has no `responseBody`
- **AND** the SDK does not copy the response body, and records the request's URL, method, status and timing

#### Scenario: Binary exclusion takes precedence over the host deny list
- **GIVEN** body capture is enabled
- **AND** a `GET` request to `https://www.google-analytics.com/g/collect` receives a `200` response with `Content-Type: image/gif`
- **WHEN** the request completes
- **THEN** one replay network record is emitted with neither `requestBody` nor `responseBody`

#### Scenario: The host deny list takes precedence over the body size limit
- **GIVEN** body capture is enabled
- **AND** the app posts a JSON body with `Content-Length: 5000000` to `https://API.SEGMENT.IO/v1/batch` and receives a `200` JSON response
- **WHEN** the request completes
- **THEN** the SDK does not copy the request or response body
- **AND** `requestBody` and `responseBody` are both `api.segment.io is in deny list`

#### Scenario: A streamed upload is not read
- **GIVEN** body capture is enabled
- **AND** the app sends a request whose body is a one-shot stream
- **WHEN** the request completes
- **THEN** the recorded request has no `requestBody`
- **AND** the server receives the complete request body

#### Scenario: A server-sent-events response is not read
- **GIVEN** body capture is enabled
- **AND** a response has `Content-Type: text/event-stream; charset=utf-8`
- **WHEN** the response headers arrive and events stream to the app
- **THEN** the SDK does not copy the response stream, and the recorded request has no `responseBody`
- **AND** the app receives each event without added delay

#### Scenario: An undecoded compressed or non-UTF-8 body is omitted
- **GIVEN** body capture is enabled
- **AND** the app sends a `POST` request with `Content-Type: application/json`, `Content-Encoding: gzip` and raw gzipped bytes that the capture hook observes still compressed, and receives a `200` response with invalid UTF-8 binary bytes and no `Content-Type`
- **WHEN** the request completes
- **THEN** one replay network record is emitted with neither `requestBody` nor `responseBody`

#### Scenario: Protobuf, gRPC and control-character bodies are omitted
- **GIVEN** body capture is enabled with no callback
- **WHEN** the app sends requests and receives `200` responses with non-empty, valid-UTF-8, control-char-free body `"hello-proto"` for `Content-Type: application/x-protobuf`, `application/protobuf`, `application/x-google-protobuf`, `application/vnd.google.protobuf`, `application/grpc+proto`, `application/grpc-web` and `application/grpc`, and the 45-byte single-field token body `"\n+dGhpc2lzYXJlZnJlc2h0b2tlbnZhbHVlZm9yYWRh-_Q"` for `application/proto` and `application/connect+proto`
- **AND** the app sends a `POST` request with no `Content-Type` whose body is a valid-UTF-8 two-field protobuf login message (`0x0a 0x0f "ada@example.com" 0x12 0x15 "hunter2-correct-horse"`)
- **AND** the app receives a `200` `application/json` response containing RFC 8259-valid pretty-printed JSON `"{\r\n\t\"note\": \"café\"\n}"`
- **THEN** none of the protobuf, ConnectRPC or gRPC body strings appears in any emitted record, and those bodies are omitted without copying or buffering body bytes
- **AND** the two-field protobuf login body with no `Content-Type` is omitted because it contains control characters in `U+000E`–`U+001F`
- **AND** the JSON response containing literal `\r`, `\n`, `\t` and non-ASCII UTF-8 is recorded

#### Scenario: A response with no declared length is held until the body finishes
- **GIVEN** body capture is enabled with a callback that returns its input
- **AND** a request starting at `T` receives a `200` JSON response with no `Content-Length` in two chunks (`{"ok":` at `T + 100` ms and `true}` with end-of-stream at `T + 350` ms)
- **WHEN** the app reads the first chunk at `T + 100` ms
- **THEN** the app receives `{"ok":` before the second chunk arrives
- **AND** no replay network record has been emitted yet
- **WHEN** the app reads the second chunk and reaches end-of-stream at `T + 350` ms
- **THEN** one replay network record is emitted with `responseBody` equal to `{"ok":true}` and `duration: 350`

#### Scenario: A response the app closes early emits without a response body
- **GIVEN** body capture is enabled
- **AND** a `200` JSON response declares `Content-Length: 100` and arrives in two chunks
- **WHEN** the app reads only the first chunk (`10` bytes) and closes or cancels the response stream before EOF
- **THEN** one replay network record is emitted with the request's URL, method, status and timing
- **AND** it has no `transferSize` and no `responseBody`

#### Scenario: An unread response stream emits no record
- **GIVEN** body capture is enabled on a hook that copies response bytes as the app reads the stream
- **WHEN** request A to `https://api.example.com/unread` receives a `200` JSON response with `Content-Length: 128` whose stream the app neither reads nor closes
- **AND** request B to `https://api.example.com/read` receives a `200` JSON response that the app reads to EOF
- **THEN** a replay network record is emitted for `https://api.example.com/read`
- **AND** no replay network record is emitted for `https://api.example.com/unread`

#### Scenario: A bodyless or zero-length status response emits without wrapping the stream
- **GIVEN** body capture is enabled
- **WHEN** request A receives status `204` with no body and request B receives status `200` with `Content-Length: 0`, and the app does not read request B's stream
- **THEN** replay network records are emitted for both request A and request B, each with no `responseBody`

#### Scenario: A transparently decompressed response waits for end-of-stream rather than compressed Content-Length
- **GIVEN** body capture is enabled with no callback
- **AND** a transparently decompressed `200` JSON response declares compressed `Content-Length: 67` and delivers two decompressed chunks (`{"items":["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"],` of 86 bytes first, followed by `"password":"secret"}` and end-of-stream)
- **WHEN** the app reads the first chunk
- **THEN** no replay network record has been emitted yet
- **WHEN** the app reads the second chunk and reaches end-of-stream
- **THEN** one replay network record is emitted with `responseBody` equal to `[SessionRecording] Response body redacted as might contain: password`

#### Scenario: A failed body copy does not affect the app
- **GIVEN** body capture is enabled
- **AND** copying the response body of request A throws inside the SDK
- **WHEN** the app reads request A's response to EOF and then completes request B with a JSON response
- **THEN** the app receives request A's complete response with no error from the SDK
- **AND** one replay network record is emitted for request A with its URL, method, status and timing and no `responseBody`
- **AND** request B is recorded with its `responseBody`

#### Scenario: An underlying response-stream error reaches the app unchanged and omits partial body
- **GIVEN** body capture is enabled
- **AND** a `200` JSON response delivers a first chunk `{"partial":` and then the connection drops with a stream read error
- **WHEN** the app reads from the response stream
- **THEN** the app receives the original stream read error unchanged
- **AND** one replay network record is emitted with `responseStatus: 200`, no `transferSize` and no `responseBody`

### Requirement: Mobile replay bounds the size of a recorded body

Where a mobile SDK records network bodies into session replay, it SHALL record an eligible,
non-denied request or response body (reaching steps 3–4 of "Mobile replay records only bodies it can
read without affecting the app") only when its raw byte length is at most `1,000,000` bytes. An
eligible, non-denied body over `1,000,000` bytes SHALL be replaced by the exact string
`[SessionReplay] Body too large to record (> 1000000 bytes)`. The SDK MUST NOT record a truncated
body.

The SDK MUST NOT buffer more than `1,000,000` bytes of a single body in memory for capture. For an
eligible, non-denied body, when a valid positive `Content-Length` is greater than `1,000,000`, the
SDK MUST skip copying that body and record the marker (emitting without adding a body-capture
wrapper, per "Mobile replay records only bodies it can read without affecting the app"). A
`Content-Length` of `0` is empty and omitted in step 1 without copying. A missing, negative (such as
`-1`) or non-numeric `Content-Length` is not over the limit: the SDK copies bytes up to `1,000,000`
bytes and stops copying (discarding its capture buffer) as soon as the running total passes
`1,000,000` bytes. The app still receives the complete body. If a response whose copy passed
`1,000,000` bytes then finishes at EOF, `responseBody` is the marker; if it instead closes early or
fails with a read error before EOF, `transferSize` and `responseBody` are omitted per "Mobile
replay records only bodies it can read without affecting the app".

This limit runs before `maskCapturedNetworkRequest` and applies whether or not a callback is
supplied.

Reference: the limit `packages/browser-common/src/replay/network-config.ts:13-19,186-240`, tests
`packages/browser/src/__tests__/extensions/replay/config.test.ts:225-299`. The bounded streaming
read, `Content-Length` pre-check and marker
`packages/browser-common/src/replay/network-plugin.ts:620-652,687-778`, tests
`packages/browser/src/__tests__/extensions/replay/external/network-plugin.test.ts:1282-1429,1431-1480`.
All `posthog-js` `origin/main` `716704661`. The browser reads incrementally only when
`session_recording.streamNetworkBody` is on; always bounding memory during capture is required on
mobile so an SDK never buffers an oversized payload just to discard it.

#### Scenario: A body at the limit is recorded
- **GIVEN** body capture is enabled with a callback that returns its input
- **AND** a UTF-8 JSON response body is `1,000,000` bytes
- **WHEN** the app reads the response to EOF
- **THEN** the recorded `responseBody` is the complete `1,000,000`-byte body

#### Scenario: A body over the limit is replaced, not truncated
- **GIVEN** body capture is enabled
- **AND** a UTF-8 JSON response body is `1,000,001` bytes with no declared `Content-Length`
- **WHEN** the app reads the response to EOF
- **THEN** the recorded `responseBody` is `[SessionReplay] Body too large to record (> 1000000 bytes)`
- **AND** the SDK stopped copying once the running total passed `1,000,000` bytes
- **AND** the app receives all `1,000,001` bytes

#### Scenario: A declared length over the limit skips the copy
- **GIVEN** body capture is enabled
- **AND** an eligible response declares `Content-Length: 5000000`
- **WHEN** the request completes
- **THEN** the SDK does not copy the response body
- **AND** the recorded `responseBody` is `[SessionReplay] Body too large to record (> 1000000 bytes)`

#### Scenario: The callback receives the marker
- **GIVEN** body capture is enabled with a callback that returns its input
- **AND** an eligible request body is `1,000,001` bytes
- **WHEN** the request is recorded into replay
- **THEN** the callback input has `[SessionReplay] Body too large to record (> 1000000 bytes)` as `requestBody`

### Requirement: Mobile replay network masking callback

Where a mobile SDK implements mobile replay header or body capture, it SHALL offer a network capture
masking callback, following the contract in "Browser replay network body scrubber replacement"; a
mobile SDK that records network timing only MAY offer it (see `session-replay-network-timing`,
"Recorded URL"). The callback option is named `maskCapturedNetworkRequest` on every mobile SDK that
offers it; its parameter and return types and its place in the configuration follow each platform.
The callback receives one captured network request record (with its URL, method, status when
present, timing fields, and any recorded headers and bodies) and returns the record to emit or a
null value (`null` / `nil` / `undefined` per platform) to drop it.

The SDK MUST run mandatory filtering and cleaning before invoking `maskCapturedNetworkRequest`:

1. Requests not recorded under `session-replay-network-timing` — including own-ingestion requests
   dropped under `session-replay-network-timing` ("Own ingestion requests") and non-`http(s)` or
   WebSocket requests excluded under `session-replay-network-timing` ("Recorded URL") — MUST NOT
   reach `maskCapturedNetworkRequest`.
2. User credentials (`user:password@` and `user@`) and the URL fragment (`#fragment`) MUST already
   be stripped from the request URL under `session-replay-network-timing` ("Recorded URL") before
   `maskCapturedNetworkRequest` sees the record.
3. The pre-emission re-check of resolved header and body settings and continuous active session
   replay MUST already have dropped any request where an explicit stop was in effect at request
   start or any replay stop occurred at or after request start before the callback runs (even if
   restarted before the callback runs), dropped on wrapper SDKs any request whose managed mirror is
   still `unknown` when `maskCapturedNetworkRequest` is supplied, and omitted any headers or bodies
   whose setting turned off or when session replay was inactive at request start with no explicit
   stop in effect under "Mobile replay header and body capture is opt-in", sensitive request and
   response headers MUST already be redacted under "Mobile replay redacts sensitive headers", body
   eligibility and host-deny rules MUST already be applied under "Mobile replay records only bodies
   it can read without affecting the app", and over-limit bodies MUST already be replaced with the
   size marker under "Mobile replay bounds the size of a recorded body".

The SDK MUST NOT reapply those content cleaners (URL credential and fragment stripping,
sensitive-header redaction, body eligibility, host deny, or size limit) after
`maskCapturedNetworkRequest`: the callback is responsible for any data it adds or restores.

By contrast, runtime capture and lifecycle gates — resolved header and body settings, continuous
active session replay, `isSessionReplayActive()`, opt-out, `reset()`, and `close()` — are not
content cleaners and MUST be checked both before invoking `maskCapturedNetworkRequest` and again
after it returns, before queueing or emitting `$snapshot`. If `recordHeaders` or `recordBody`
turned off while the callback was queued or running (with continuous session replay, timing gates,
and lifecycle still valid), the SDK MUST strip the affected `requestHeaders`/`responseHeaders`
and/or `requestBody`/`responseBody` from the returned record; if session replay is stopped or
stopped and restarted while the callback was queued or running (within the stop-drop scope defined
in "Mobile replay header and body capture is opt-in" for non-explicit active-to-inactive stops), or
network timing capture is off, or `optOut()`, `reset()`, or `close()` invalidated the request, the
SDK MUST drop the record.

When `maskCapturedNetworkRequest` is not supplied, the SDK MUST apply the default body-content
scrubber to each captured body string (skipping absent bodies, `<hostname> is in deny list` markers,
and `[SessionReplay] Body too large to record (> 1000000 bytes)` markers):

1. **Payment-card and US SSN check:** The SDK checks whether the body contains a payment-card number
   or a US social security number, and if either matches, replaces the whole body with
   `[SessionRecording] <Request|Response> body redacted`:
   - **Payment card:** For each match of
     `(^|[^0-9A-Za-z_])([0-9][0-9 -]*[0-9])(?=$|[^0-9A-Za-z_])` (where an inner space or hyphen may
     serve as the non-identifier boundary, matching `posthog-js` backtracking), strip spaces (` `)
     and hyphens (`-`) from the captured run (`group 2`) and test every 13-, 14-, 15-, 16-, and 19-digit
     contiguous substring. A substring matches when it passes the Luhn check and matches one of the
     card-network prefix patterns: Visa `4[0-9]{12}(?:[0-9]{3}){0,2}`, Mastercard
     `(?:5[1-5][0-9]{2}|222[1-9]|22[3-9][0-9]|2[3-6][0-9]{2}|27[01][0-9]|2720)[0-9]{12}`, Discover
     `6(?:011|5[0-9]{2})[0-9]{12}`, American Express `3[47][0-9]{13}`, Diners Club
     `3(?:0[0-5]|[68][0-9])[0-9]{11}`, or JCB `(?:2131|1800|35[0-9]{3})[0-9]{11}`.
   - **US SSN:** Match `(?!000|666)[0-9]{3}-?(?!00)[0-9]{2}-?(?!0000)[0-9]{4}` where neither the
     character immediately before nor the character immediately after is an ASCII digit (`[0-9]`),
     ignoring any match where both the character immediately before and the character immediately
     after are ASCII identifier characters (`[0-9A-Za-z_]`, which excludes UUID fragments).
2. **Keyword check:** Otherwise, if the body contains one of the 11 keywords `password`, `secret`,
   `passwd`, `api_key`, `apikey`, `auth`, `credentials`, `mysql_pwd`, `privatekey`, `private_key`,
   `token` in that list order, **compared without regard to case**, the SDK replaces the whole body
   with `[SessionRecording] <Request|Response> body redacted as might contain: <keyword>` (where
   `<keyword>` is the matched lower-case keyword from the list).

When `maskCapturedNetworkRequest` is supplied, it replaces the default body-content scrubber: the
SDK MUST NOT run the scrubber before or after the callback.

Returning a null value from `maskCapturedNetworkRequest` MUST drop the record. If
`maskCapturedNetworkRequest` throws or raises an error, the SDK MUST catch it per record, drop that
record, and MUST NOT record the unmasked input or fall back to the default scrubber. The error MUST
NOT escape to the app or affect its HTTP request, and subsequent requests MUST continue to be
processed normally. The SDK logs the callback failure at most once per recorder instance and MUST
NOT log the record or its contents.

`maskCapturedNetworkRequest` and every rule above MUST run before the record is added to the replay
(`$snapshot`) queue, written to disk or passed across an SDK boundary. In a wrapper or hybrid SDK
(`posthog-flutter`, `posthog-react-native`), they MUST run in the managed layer that captured the
request before the record crosses the native bridge.

After capturing request/response timestamps, the session attribution and lifecycle snapshot (per
`session-replay-network-timing`, "Delivery and session"), and bounded body bytes on the HTTP hook
(so automatic session rotation during a slow callback does not misattribute the request to a later
session), header redaction, strict text decoding and control-character checking, default body
scrubbing, `maskCapturedNetworkRequest`, and record serialization MUST NOT block or delay the app's
HTTP request, response delivery, `read()`, or `close()`:

- On multi-threaded native SDKs (`posthog-ios`, `posthog-android`), those post-copy steps MUST run
  asynchronously on a serial SDK background queue or single-thread executor (invoking
  `maskCapturedNetworkRequest` at most one record at a time per SDK instance, off the main and HTTP
  caller threads).
- On single-threaded JavaScript or Dart runtimes (`posthog-react-native`, `posthog-flutter`), those
  post-copy steps MUST be scheduled on a later event-loop task (a macrotask or `Timer.run`, never a
  microtask) after returning the response, `read()`, or `close()` result to the caller; once that
  later task runs, synchronous work inside `maskCapturedNetworkRequest` shares the single JS or Dart
  thread.

The SDK MUST bound the pending post-copy queue to at most `32` records and at most `16,000,000`
copied body bytes (or a tighter SDK-documented cap), including any record currently executing
post-copy steps or `maskCapturedNetworkRequest`. The pending post-copy queue is in memory only and
MUST NOT be persisted to disk. When enqueuing a newly completed request would exceed either bound,
the SDK MUST drop that newest pending network record (discarding its copied body bytes) without
blocking the app's HTTP thread or affecting already-queued records. (`posthog-android` at
`0175fcc83` currently builds the timing record synchronously inside `read()` and `close()` at
`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:78-79` and
`posthog/src/main/java/com/posthog/internal/PostHogNetworkTimingResponseBody.kt:49-63`.)

Reference: callback contract `packages/types/src/posthog-config.ts:955-963` and
`packages/browser-common/src/replay/network-config.ts:309-369`, tests
`packages/browser/src/__tests__/extensions/replay/config.test.ts:390-404,406-433,476-509,718-758`.
Case-insensitive default scrubber, payment-card and SSN detectors
`packages/browser-common/src/replay/network-config.ts:104-116,242-270`,
`packages/browser-common/src/utils/autocapture-utils.ts:842-880,1095-1155`, and
`packages/core/src/utils/sensitive-values.ts:5-7,29-46`, tests
`packages/browser/src/__tests__/extensions/replay/config.test.ts:435-474,529-583`. Throw handling
and log-once `packages/browser-common/src/replay/network-plugin.ts:1161-1175`, tests
`packages/browser/src/__tests__/extensions/replay/external/network-plugin.test.ts:772-868,1195-1237`.
All `posthog-js` `origin/main` `716704661`. Including Mastercard's `2221–2720` 2-series BIN range
(in addition to `5[1-5][0-9]{14}` in `packages/core/src/utils/sensitive-values.ts:5`) and 19-digit
Visa PANs (extending `4[0-9]{12}(?:[0-9]{3})?` and `maxCCLength = 16` in
`packages/core/src/utils/sensitive-values.ts:5,12` on `posthog-js` `origin/main` `f69c911a4`; both
extensions are tracked for alignment in `@posthog/core`), skipping host-deny and size-limit
placeholder markers in the scrubber
(rather than running `scrubPayloads` over placeholder strings as in
`packages/browser-common/src/replay/network-config.ts:369`, which would overwrite a denied subdomain
like `auth.segment.io is in deny list` with a keyword-redacted marker), and running all cleaning and
the callback before crossing a wrapper bridge are deliberate mobile rules. The browser's
initial-entry fallback and deprecated `maskNetworkRequestFn` shim have no mobile counterpart.

#### Scenario: The default scrubber runs without a callback
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `some body with password`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted as might contain: password`

#### Scenario: The default scrubber matches keywords without regard to case
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"accessToken":"abc"}` and its response body is `{"Password":"secret"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted as might contain: token`
- **AND** the recorded `responseBody` is `[SessionRecording] Response body redacted as might contain: password`

#### Scenario: The default scrubber redacts payment cards and SSNs
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"note":"card1 4242 4242 4242 4242 3rd floor"}` and its response body is `{"ssn":"123456789"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted`
- **AND** the recorded `responseBody` is `[SessionRecording] Response body redacted`

#### Scenario: The default scrubber redacts Mastercard 2-series numbers with and without spaces
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"pan":"2223003122003222"}` and its response body is `{"pan":"2223 0031 2200 3222"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted`
- **AND** the recorded `responseBody` is `[SessionRecording] Response body redacted`

#### Scenario: The default scrubber redacts 19-digit Visa numbers contiguous and grouped
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"pan":"4479667352342682672"}` and its response body is `{"pan":"4479 6673 5234 2682 672"}`
- **AND** a second request body is `{"pan":"4479-6673-5234-2682-672"}`
- **WHEN** both requests are recorded into replay
- **THEN** the first recorded `requestBody` is `[SessionRecording] Request body redacted`
- **AND** the first recorded `responseBody` is `[SessionRecording] Response body redacted`
- **AND** the second recorded `requestBody` is `[SessionRecording] Request body redacted`

#### Scenario: The default scrubber keeps a 19-digit Visa-prefixed number that fails Luhn
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"pan":"4479667352342682673"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `{"pan":"4479667352342682673"}`

#### Scenario: The default scrubber preserves host-deny and size-limit markers
- **GIVEN** body capture is enabled with no callback
- **AND** the app posts a JSON body to `https://auth.segment.io/v1/batch` and receives a response to another request on `https://api.example.com/large` declaring `Content-Length: 5000000`
- **WHEN** both requests are recorded into replay
- **THEN** the recorded `requestBody` for `https://auth.segment.io/v1/batch` is `auth.segment.io is in deny list`
- **AND** the recorded `responseBody` for `https://api.example.com/large` is `[SessionReplay] Body too large to record (> 1000000 bytes)`

#### Scenario: The default scrubber keeps timestamps and UUIDs
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"createdAt":1760000000008}` and its response body is `{"optionId":"a2086e30-2564-40d2-b260-074641cd3b89"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `{"createdAt":1760000000008}`
- **AND** the recorded `responseBody` is `{"optionId":"a2086e30-2564-40d2-b260-074641cd3b89"}`

#### Scenario: A callback replaces the default scrubber
- **GIVEN** body capture is enabled with a callback that parses each body as JSON, removes `password` and returns the record
- **AND** a request body is `{"author":"Ada","password":"secret"}`
- **WHEN** the request is recorded into replay
- **THEN** the callback receives `{"author":"Ada","password":"secret"}` without prior keyword redaction
- **AND** the recorded `requestBody` is `{"author":"Ada"}`
- **AND** the `auth` keyword heuristic does not redact `author` before or after the callback

#### Scenario: The callback receives the URL after credential and fragment removal
- **GIVEN** network capture is enabled with a callback that returns its input
- **WHEN** the app requests `https://ada:pw123@api.example.com/v1/items?page=2#frag-secret`
- **THEN** the callback input has the URL `https://api.example.com/v1/items?page=2`
- **AND** neither `pw123` nor `frag-secret` is present in the callback input or in the recorded item

#### Scenario: An own-ingestion request does not reach the callback
- **GIVEN** network, header and body capture are enabled on a hook that sees the SDK's own uploads, with a callback that returns its input
- **WHEN** the SDK uploads a batch or replay snapshot to its configured PostHog ingestion endpoint
- **THEN** no network request is recorded into replay for that upload
- **AND** the callback is not called for it

#### Scenario: A null result drops the record
- **GIVEN** network capture is enabled with a callback that returns null for URLs containing `/login` and returns other records unchanged
- **WHEN** the app requests `https://api.example.com/login` and then `https://api.example.com/items`
- **THEN** no network request is recorded into replay for `https://api.example.com/login`
- **AND** one network request is recorded into replay for `https://api.example.com/items`

#### Scenario: A throwing callback drops only that record
- **GIVEN** network capture is enabled with a callback that throws for `https://api.example.com/broken`
- **WHEN** the app requests `https://api.example.com/before`, `https://api.example.com/broken` and `https://api.example.com/after`
- **THEN** the first and third requests are recorded into replay
- **AND** nothing is recorded for the second
- **AND** all three requests complete for the app with no error from the SDK

#### Scenario: A wrapper SDK masks before the record leaves the capturing layer
- **GIVEN** a wrapper SDK captures a request in its managed runtime with a callback that removes `requestBody`
- **WHEN** the record is passed across the bridge to the native SDK to be queued
- **THEN** the payload passed across the bridge has no `requestBody`

#### Scenario: A slow masking callback on a multi-threaded native SDK does not delay the app response and re-checks gates on return
- **GIVEN** a multi-threaded native SDK with body capture enabled and a `maskCapturedNetworkRequest` callback that blocks on a per-request test gate
- **AND** request 1 (`https://api.example.com/slow-ok`) receives a `200` `1,000,000`-byte UTF-8 JSON response
- **WHEN** the app reads request 1 to EOF and closes the stream while gate 1 is held, then flushes before releasing gate 1
- **THEN** the app's `read()` and `close()` calls return without waiting for gate 1, and no item is delivered for `https://api.example.com/slow-ok` before gate 1 is released
- **WHEN** gate 1 is released and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for `https://api.example.com/slow-ok` with its `responseBody`
- **WHEN** request 2 (`https://api.example.com/slow-payload-off`) receives a `200` JSON response body (`{"secret":"drop-me"}`) read to EOF and enters the callback blocked on gate 2 while session replay stays continuously active, a remote config update arrives setting `sessionRecording.networkPayloadCapture.recordBody` to `false` while gate 2 is held, gate 2 is released, and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for `https://api.example.com/slow-payload-off` with its timing fields and no `responseBody`
- **WHEN** a remote config update re-enables `sessionRecording.networkPayloadCapture.recordBody` to `true`, request 3 (`https://api.example.com/slow-stopped`) enters the callback blocked on gate 3, `stopSessionRecording()` is called while gate 3 is held, gate 3 is released, and the SDK flushes
- **THEN** no `rrweb/network@1` item is delivered for `https://api.example.com/slow-stopped`
- **WHEN** `startSessionRecording()` restarts session replay, request 4 (`https://api.example.com/slow-restarted`) enters the callback blocked on gate 4, `stopSessionRecording()` and then `startSessionRecording()` are called while gate 4 is held, gate 4 is released, and the SDK flushes
- **THEN** no `rrweb/network@1` item is delivered for `https://api.example.com/slow-restarted`
- **WHEN** request 5 (`https://api.example.com/slow-after-restart`) receives a `200` JSON response body (`{"ok":true}`) read to EOF and enters the callback blocked on gate 5, gate 5 is released, and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for `https://api.example.com/slow-after-restart` with `responseBody` equal to `{"ok":true}`

#### Scenario: Pending post-copy queue drops record-count overflow requests without blocking the app
- **GIVEN** a multi-threaded native SDK with body capture enabled and a `maskCapturedNetworkRequest` callback blocked on a test gate
- **WHEN** the app completes `33` eligible requests with small JSON responses while request 1 is blocked inside `maskCapturedNetworkRequest`
- **THEN** all `33` app requests complete without waiting for the callback
- **WHEN** the test gate is released and the SDK flushes
- **THEN** at most `32` requests (request 1 plus up to `31` waiting) are delivered, and the overflow request(s) past the `32`-record cap are dropped

#### Scenario: Pending post-copy queue drops byte-cap overflow requests without blocking the app
- **GIVEN** a multi-threaded native SDK with body capture enabled and a `maskCapturedNetworkRequest` callback blocked on a test gate
- **WHEN** the app completes `17` eligible requests each with a `1,000,000`-byte UTF-8 JSON response while request 1 is blocked inside `maskCapturedNetworkRequest`
- **THEN** all `17` app requests complete without waiting for the callback
- **WHEN** the test gate is released and the SDK flushes
- **THEN** at most `16` requests (request 1 plus up to `15` waiting, totaling at most `16,000,000` copied body bytes) are delivered, and the overflow request(s) past the byte cap are dropped

#### Scenario: A single-threaded runtime defers masking to a later event-loop task after read and close return
- **GIVEN** a single-threaded JavaScript or Dart runtime with body capture enabled and a `maskCapturedNetworkRequest` callback that appends `"callback"` to an event log
- **WHEN** the app reads a `200` JSON response to EOF (appending `"read-eof"`), closes it (appending `"close"`), and logs `"await-resume"` on the microtask turn immediately following response delivery
- **THEN** `"read-eof"`, `"close"` and `"await-resume"` all appear in the event log before `"callback"`
- **WHEN** the deferred event-loop task completes and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for the request

### Requirement: React Native captures network headers and bodies in JavaScript

The React Native SDK SHALL capture request and response headers and bodies (and timing-only records
when JavaScript owns network capture) in the JavaScript runtime, and SHALL apply every redaction,
eligibility, size-limit, scrubbing and `maskCapturedNetworkRequest` rule there before passing a
record to the native SDK.

JavaScript ownership of network request capture is keyed statically on **local configuration** at
setup: whenever local `captureNetworkHeaders` is `true`, local `captureNetworkBodies` is `true`, or
`maskCapturedNetworkRequest` is supplied (see "Mobile replay header and body capture is opt-in" and
"Mobile replay network masking callback"), the JavaScript layer owns network request records and the
SDK MUST turn native network request recording off once at `setup()` on both iOS and Android, so
that each JavaScript request (including `fetch` implemented on top of `XMLHttpRequest`) is recorded
once without cross-bridge handoff races and `maskCapturedNetworkRequest` is never bypassed. While
JavaScript owns network capture, it follows the local replay-active mirror (`unknown = off`) and
native synchronous re-check rules in "Mobile replay header and body capture is opt-in" so outgoing
requests and responses never wait on an async bridge call. While remote `recordHeaders` or
`recordBody` is off (or not yet loaded), JavaScript emits timing-only records (subject to
`session-replay-network-timing`'s gates and `maskCapturedNetworkRequest` when supplied) and attaches
headers and/or bodies synchronously once the matching remote setting is `true`. When local
`captureNetworkHeaders` and `captureNetworkBodies` are both `false` (or unset) and
`maskCapturedNetworkRequest` is not supplied, native network request recording operates under
`session-replay-network-timing`. Requests that do not go through the JavaScript HTTP primitives,
such as native image loads and native modules, are not recorded while the JavaScript layer owns
network capture.

This is new mobile behavior with no reference implementation. `maskCapturedNetworkRequest` is a
JavaScript function that a native network thread cannot call synchronously, native `setup()` is
one-shot across an asynchronous React Native bridge, and on iOS React Native sends requests through
a delegate-based `URLSession` task with no completion handler
(`Libraries/Network/RCTHTTPRequestHandler.mm:97-103`, react-native 0.79.6), where native swizzling
does not see the response body.

#### Scenario: A request is recorded once with headers and bodies on
- **GIVEN** a React Native app initialized with local `captureNetworkHeaders: true` and `captureNetworkBodies: true`, and network timing, header capture and body capture all resolved to enabled
- **WHEN** the app sends one `fetch` request with a JSON body and receives a JSON response
- **THEN** one network request item is recorded into replay for it
- **AND** the item carries the redacted headers and bodies

#### Scenario: Local opt-in keeps capture in JavaScript across remote toggle changes without bridge races
- **GIVEN** a React Native app initialized with local `captureNetworkHeaders: true`, network timing capture resolved to enabled, and remote `recordHeaders` initially `false`
- **WHEN** the app sends a `fetch` request to `https://api.example.com/first` before a remote config update sets `recordHeaders: true`, and then sends a `fetch` request to `https://api.example.com/second` with `Content-Type: application/json`
- **THEN** native network recording was turned off at `setup()`, one timing-only item is recorded for `https://api.example.com/first` with no `requestHeaders`, and one item is recorded for `https://api.example.com/second` with `requestHeaders`

#### Scenario: A masking callback runs in JavaScript even when local header and body options are off
- **GIVEN** a React Native app initialized with `captureNetworkHeaders: false`, `captureNetworkBodies: false`, network timing capture resolved to enabled, and `maskCapturedNetworkRequest` returning null for URLs containing `/login` and returning other records unchanged
- **WHEN** the app sends `fetch` requests to `https://api.example.com/login` and `https://api.example.com/items`
- **THEN** no network request item is recorded for `https://api.example.com/login`
- **AND** one network request item is recorded for `https://api.example.com/items`, with no `requestHeaders`, `responseHeaders`, `requestBody` or `responseBody`

#### Scenario: Native recording continues when local options are off and no callback is set
- **GIVEN** a React Native app initialized with `captureNetworkHeaders` and `captureNetworkBodies` both `false` (or unset), no `maskCapturedNetworkRequest` callback, and network timing capture resolved to enabled
- **WHEN** the app sends a request that the native SDK records under `session-replay-network-timing`
- **THEN** one network request item is recorded into replay for it, with no `requestHeaders`, `responseHeaders`, `requestBody` or `responseBody`

### Requirement: Mobile replay network records use the browser field names

Where a mobile SDK records headers or bodies for a request, it SHALL add them to the request item of
the `rrweb/network@1` plugin event defined in `session-replay-network-timing` ("Network timing wire
format"), under the camelCase keys `requestHeaders`, `responseHeaders`, `requestBody` and
`responseBody`:

- `requestHeaders` and `responseHeaders` are JSON objects mapping lower-case string header names to
  string values. When a non-sensitive header has multiple values, its values SHALL be joined into
  one string with `, ` (a comma followed by a single space).
- `requestBody` and `responseBody` are decoded text strings (see step 4 of "Mobile replay records
  only bodies it can read without affecting the app").
- Any of the four keys whose part was not recorded (because its setting is off, no body was sent or
  received, or a rule omitted it) SHALL be omitted from the item, not sent as `null`.

Reference: `packages/browser-common/src/replay/network-plugin.ts:537-553,1225` and
`packages/types/src/session-recording.ts:95-109`, `posthog-js` `origin/main` `716704661`;
`packages/browser/src/__tests__/extensions/replay/external/fetch-wrapper-invariants.test.ts:375-413`
asserts `responseBody` on emitted entries, and
`packages/browser/src/__tests__/extensions/replay/config.test.ts:90-116,225-299` asserts
`requestHeaders`, `responseHeaders`, `requestBody` and `responseBody` across option cleaning.
Lower-case header names and the `, ` join match what the browser `Headers` iteration produces when
the reference copies headers
(`packages/browser-common/src/replay/network-plugin.ts:981-984,1009-1012`). The replay player reads
these four camelCase keys
(`frontend/src/scenes/session-recordings/apm/performance-event-utils.ts:122-130`) and keys JSON
syntax highlighting on a lower-case `content-type` header name
(`frontend/src/scenes/session-recordings/apm/playerInspector/ItemPerformanceEvent.tsx:408,417-419`),
`PostHog/posthog` `origin/master` `91bf421c399`.

#### Scenario: Headers and bodies are sent under the browser keys
- **GIVEN** header and body capture are enabled
- **AND** the app posts `{"a":1}` with `Content-Type: application/json` and receives status `200` with `{"ok":true}`
- **WHEN** the request is recorded into replay
- **THEN** the `rrweb/network@1` request item has `requestHeaders` containing `"content-type": "application/json"`
- **AND** it has `requestBody` equal to `{"a":1}` and `responseBody` equal to `{"ok":true}`
- **AND** it keeps the `name`, `method`, `responseStatus`, `timestamp`, `duration`, `initiatorType` and `entryType` fields from `session-replay-network-timing`

#### Scenario: Multi-value headers are joined with a comma and a space
- **GIVEN** header capture is enabled
- **AND** a response carries two `Vary` headers with values `Accept-Encoding` and `Origin`
- **WHEN** the request is recorded into replay
- **THEN** `responseHeaders` has `"vary": "Accept-Encoding, Origin"`

#### Scenario: Parts that were not recorded are left out
- **GIVEN** header capture is enabled and body capture is disabled
- **WHEN** a `POST` request with a JSON body and JSON response is recorded into replay
- **THEN** the request item has `requestHeaders` and `responseHeaders`
- **AND** it has neither a `requestBody` key nor a `responseBody` key
