# App Actions Specification

## Purpose

App actions are functions of a mobile app that the system or an agent runs, usually without opening
the app's UI. Siri, Shortcuts and Spotlight run them through iOS App Intents; Gemini and other agents
run them through Android App Functions. This capability records each run as one `$app_action_invoked`
event with the same names on every platform, so one insight can cover them all.

## Applicability

`client` — mobile SDKs on a platform that has app actions: iOS (and Apple's other platforms with App
Intents) and Android. Flutter and React Native add no wrapper of their own: their apps call the native
SDK's wrapper, which needs the native SDK set up before the system runs an action.

## Public signatures

The method takes its platform's term for an app action. Neither platform lets an SDK observe a run, so
the developer wraps each action.

- **iOS:** `captureAppIntent(_ intent, parameters: [String: Any]? = nil, _ body: () async throws -> Output) async rethrows -> Output`
- **Android (`androidx.appfunctions`):** `PostHogInterface.captureAppFunction(functionId: String, parameters: Map<String, Any>? = null, block: () -> T): T`
- **Android (platform `AppFunctionService`):** `PostHogInterface.captureAppFunction(request, callingPackage, callback, parameters = null)`, which returns a callback to report the outcome to

## Interactions

- **`capture`**: the event goes through the normal pipeline, including enrichment, opt-out and the before-send hook.
- **`flush`**: called after each event, because the system can suspend or kill the process once the action returns.
- **`setup`**: an action can run in a process that never shows UI, such as an app extension or a background start. The SDK has to be set up in that process.

## Requirements
### Requirement: One event per app action run

An SDK that supports app actions SHALL offer a public wrapper around the body of one app action. Each wrapped run SHALL capture exactly one `$app_action_invoked` event through the normal capture pipeline when the run ends. If the platform reports more than one outcome for a run, only the first SHALL be captured. The SDK SHALL start a flush right after capturing, and SHALL NOT wait for the upload before the action returns.

#### Scenario: A successful run sends one event right away
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a wrapped app action "createNote" succeeds
- **THEN** one event named "$app_action_invoked" should be captured
- **AND** the SDK should start a flush

#### Scenario: Only the first outcome is captured
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the platform reports the app action's outcome through a callback
- **WHEN** a wrapped app action "createNote" reports "cancelled" and then "success"
- **THEN** one event named "$app_action_invoked" should be captured
- **AND** its "$app_action_outcome" should be "cancelled"

### Requirement: App action properties

Every `$app_action_invoked` event SHALL carry these properties:

| Property | Type | Meaning |
|---|---|---|
| `$app_action_surface` | string | The platform feature that ran the action: `app_intent` (iOS App Intents) or `app_function` (Android App Functions) |
| `$app_action_name` | string | The action's stable identifier on its platform, which SHALL NOT vary by locale |
| `$app_action_outcome` | string | `success`, `error` or `cancelled` |
| `$app_action_is_error` | boolean | `true` only when the outcome is `error` |
| `$app_action_duration_ms` | integer | How long the body ran, from a monotonic clock |

An SDK SHALL send these properties under these names when it has the value and the row's condition holds, and SHALL omit them otherwise. The platform provides most of them; the developer provides `$app_action_parameters`:

| Property | Type | Meaning |
|---|---|---|
| `$app_action_error_type` | string | What failed. Sent only when the outcome is `error` |
| `$app_action_title` | string | The display title in the app's development language |
| `$app_action_process` | string | Where the action ran: `app`, `app_intents_extension`, `widget_extension`, `extension`, or another extension's point identifier |
| `$app_action_mode` | string | `foreground` or `background` |
| `$app_action_is_voice_only` | boolean | Whether the system ran the action in a voice-only context |
| `$app_action_caller_package` | string | The package of the app or agent that called the action |
| `$app_action_interaction_type` | string | Why the action was called: `user_query`, `user_scheduled`, `other`, or a custom value from the caller |
| `$app_action_parameters` | object | The parameter values the developer passed in |

#### Scenario: A successful run carries the required properties
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a wrapped app action "createNote" succeeds
- **THEN** the "$app_action_invoked" event should include "$app_action_name" "createNote", "$app_action_outcome" "success" and "$app_action_is_error" false
- **AND** it should include "$app_action_surface" and "$app_action_duration_ms"
- **AND** it should not include "$app_action_error_type"

### Requirement: Errors and cancellations

A run whose body fails SHALL have the outcome `error`. A run that was cancelled SHALL have the outcome `cancelled`, SHALL NOT count as an error and SHALL NOT carry `$app_action_error_type`.

`$app_action_error_type` SHALL be a stable snake_case label for a known error that the platform's app actions API defines, following the platform's own term. For any other error, including a platform error the SDK doesn't map, it SHALL identify the error's type or code, such as `domain:code` for an iOS `NSError` or `error_<code>` for an unknown Android error code. It SHALL NOT contain the error's message.

#### Scenario: A failed run is an error
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a wrapped app action "createNote" fails with an error of type "SyncError" and message "secret note text"
- **THEN** the "$app_action_invoked" event should include "$app_action_outcome" "error", "$app_action_is_error" true and "$app_action_error_type" "SyncError"
- **AND** no property of the event should contain "secret note text"

#### Scenario: A cancelled run is not an error
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a wrapped app action "createNote" is cancelled
- **THEN** the "$app_action_invoked" event should include "$app_action_outcome" "cancelled" and "$app_action_is_error" false
- **AND** it should not include "$app_action_error_type"

### Requirement: Parameters are opt-in

The SDK SHALL NOT send an app action's parameter values unless the developer passes them to the wrapper, because agents put what the user typed or said into them. Passed values SHALL be sent as `$app_action_parameters`. When no parameters are passed, or the passed map is empty, the SDK SHALL omit `$app_action_parameters`.

#### Scenario: Parameters are left out by default
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a wrapped app action "createNote" succeeds without parameters passed to the wrapper
- **THEN** the "$app_action_invoked" event should not include "$app_action_parameters"

#### Scenario: Passed parameters are sent
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a wrapped app action "createNote" succeeds with parameter "note_id" set to "n1" passed to the wrapper
- **THEN** the "$app_action_invoked" event should include "$app_action_parameters" with "note_id" set to "n1"

### Requirement: The action is unaffected

The wrapper SHALL return the body's result and pass on its error unchanged, and SHALL NOT raise an error of its own. When the SDK isn't set up in the process that runs the action, the body SHALL still run, nothing SHALL be captured, and the SDK SHALL log a warning that shows without debug logging turned on.

#### Scenario: An error reaches the caller unchanged
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a wrapped app action "createNote" fails with an error of type "SyncError"
- **THEN** the caller should receive the same error

#### Scenario: An action runs before setup
- **GIVEN** the SDK is not initialized
- **WHEN** a wrapped app action "createNote" returns "note-1"
- **THEN** the caller should receive "note-1"
- **AND** no event should be captured
- **AND** the SDK should log a warning that PostHog isn't set up

