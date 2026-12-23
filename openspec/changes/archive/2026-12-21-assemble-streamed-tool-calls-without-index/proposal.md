## Why

A streamed OpenAI chat completion sends each tool call as a run of deltas, normally named by an
`index`. OpenAI-compatible providers (Gemini's OpenAI-compatible endpoint, Ollama, ...) often omit
`index`, and a wrapper that falls back to a per-chunk counter puts every parallel call in slot `0`:
the later call overwrites the earlier `id` and name, their argument fragments concatenate into
invalid JSON, and `$ai_output_choices` holds one corrupted call instead of two.

Three wrappers now resolve those deltas the same way — match by `id`, let a new `id` or a tool name
start a call, otherwise continue the current one, and keep index-less calls under keys a later
`index` cannot collide with:

- posthog-python `posthog/ai/openai/openai_converter.py:400-431,831-870` ([`7e90099`](https://github.com/PostHog/posthog-python/tree/7e9009942691e233c381c35992b2de3d56d9ea3c))
- posthog-js `packages/ai/src/openai/stream-accumulators.ts:110-161` ([`8d484af`](https://github.com/PostHog/posthog-js/tree/8d484afb5778a626399c04fe80a8938bdff5b799))
- posthog-dotnet `src/PostHog.AI/PostHogOpenAIHandler.cs:1141-1243` ([posthog-dotnet#440](https://github.com/PostHog/posthog-dotnet/pull/440)), the last of the three, merged 2026-12-19

`capture-ai` says nothing about how a streamed response is assembled, so the rule lives only in
three implementations and the next wrapper has nothing to follow.

## What Changes

- Add one requirement to `capture-ai`, **Streamed tool calls are assembled per call**, stating how a
  tool-call delta is routed to a call with and without an `index`, that an index-less call is kept
  under a key a later `index` cannot collide with, how a call's fields are built from its deltas, and
  that the result is captured in the same shape as a non-streamed completion's tool calls.
- Cover each routing rule with a scenario, including parallel calls with neither `index` nor `id`.
- Note in `Applicability` which SDKs the requirement binds.

## Impact

- Affected spec: `capture-ai`. No existing requirement or scenario changes.
- Binds SDKs shipping an OpenAI-style streaming wrapper: posthog-python, posthog-js (`@posthog/ai`)
  and posthog-dotnet (`PostHog.AI`). An SDK without one is conformant.
- **Needs human review (low confidence on one corner):** posthog-python and posthog-js start a new
  call for any index-less delta carrying a tool name, and the delta spec states that. posthog-dotnet
  instead continues the current call when that call has no name yet
  (`PostHogOpenAIHandler.cs:1232-1238`), which differs only when a call's opening delta carried an
  `id` but no name and the next delta carries a name but no `id` or `index`. The winner stated here
  is the two-SDK behavior; confirm it is the intended contract rather than recording .NET's rule.
