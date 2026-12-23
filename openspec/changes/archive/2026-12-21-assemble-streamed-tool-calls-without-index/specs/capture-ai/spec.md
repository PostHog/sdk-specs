## Narrative alignment

When syncing this delta, add to `Applicability`: the **Streamed tool calls are assembled per call**
requirement binds any SDK shipping a wrapper that assembles an OpenAI-style streamed chat
completion — today posthog-python, posthog-js (`@posthog/ai`) and posthog-dotnet (`PostHog.AI`) —
whether or not that SDK exposes `capture_ai`.

## ADDED Requirements

### Requirement: Streamed tool calls are assembled per call

A wrapper that assembles an OpenAI-style streamed chat completion SHALL rebuild each tool call from
its own deltas, so parallel tool calls stay separate entries in `$ai_output_choices`.
The requirement binds any SDK that ships such a wrapper, today posthog-python, posthog-js
(`@posthog/ai`) and posthog-dotnet (`PostHog.AI`), whether or not that SDK exposes `capture_ai`. An
SDK without one is conformant.

Deltas are grouped by the choice they arrive on (`choices[].index`, a missing choice index meaning
choice 0). Within a choice, each tool-call delta SHALL be routed to a call as follows, in this
order:

- A delta with a numeric `index` SHALL go to the call under that `index`, starting it if it is the
  first delta with that `index`.
- A delta with no `index` whose non-empty `id` equals the `id` of a call already being assembled
  SHALL go to that call.
- A delta with no `index` that matches no call by `id` and carries an `id` or a tool name
  (`function.name`, or a custom tool's `custom.name`) SHALL start a new call.
- Any other delta with no `index` SHALL go to the call the previous delta of that choice went to,
  and SHALL start a new call when the choice has none yet.

A call started by a delta with no `index` SHALL be kept under a key of its own that no `index` sent
later in the stream can collide with. The SDK SHALL NOT route an index-less delta by its position in
the chunk or by a counter that an `index` can also reach.

Each delta updates the call it is routed to: a non-empty `id`, tool type or tool name SHALL replace
what the call holds, and an argument fragment (`function.arguments`, or a custom tool's
`custom.input`) SHALL be appended to the call's arguments in arrival order. The assembled calls SHALL
be captured in the order they were started, in the same shape as the tool calls of a non-streamed
completion.

#### Scenario: Parallel tool calls streamed without an index stay separate (@server)
- **GIVEN** a wrapper assembling a streamed chat completion
- **WHEN** one chunk carries a tool-call delta with `id` "call_a", name "get_weather" and arguments `{"city":`
- **AND** a later chunk carries a tool-call delta with `id` "call_b", name "get_time" and arguments `{"tz":`, neither delta carrying an `index`
- **THEN** `$ai_output_choices` should hold two tool calls
- **AND** the first should keep `id` "call_a", name "get_weather" and arguments `{"city":`
- **AND** the second should keep `id` "call_b", name "get_time" and arguments `{"tz":`

#### Scenario: An argument fragment without an index or id continues the current call (@server)
- **GIVEN** a wrapper assembling a streamed chat completion whose last tool-call delta had `id` "call_b", name "get_time" and arguments `{"tz":`
- **WHEN** a chunk carries a tool-call delta with no `index`, no `id` and no name, holding arguments `"UTC"}`
- **THEN** `$ai_output_choices` should hold that call with arguments `{"tz":"UTC"}`
- **AND** no further tool call should be added

#### Scenario: Parallel tool calls streamed with neither an index nor an id stay separate (@server)
- **GIVEN** a wrapper assembling a streamed chat completion
- **WHEN** chunks carry a tool-call delta with name "get_weather", then one with arguments `{}`, then one with name "get_time", then one with arguments `{}`, none of them carrying an `index` or an `id`
- **THEN** `$ai_output_choices` should hold two tool calls, "get_weather" then "get_time"
- **AND** each should hold arguments `{}`

#### Scenario: A later index does not collide with a call started without one (@server)
- **GIVEN** a wrapper assembling a streamed chat completion whose first tool-call delta had no `index`, with `id` "call_a" and name "get_weather"
- **WHEN** a later chunk carries a tool-call delta with `index` 0, `id` "call_b" and name "get_time"
- **THEN** `$ai_output_choices` should hold two tool calls
- **AND** "get_weather" should keep `id` "call_a"

#### Scenario: Deltas with an explicit index are grouped by it (@server)
- **GIVEN** a wrapper assembling a streamed chat completion
- **WHEN** chunks carry tool-call deltas with `index` 0 and `index` 1 interleaved, each opening with an `id` and a name and continuing with argument fragments
- **THEN** `$ai_output_choices` should hold one tool call per `index`
- **AND** each call's arguments should be its own fragments concatenated in arrival order
