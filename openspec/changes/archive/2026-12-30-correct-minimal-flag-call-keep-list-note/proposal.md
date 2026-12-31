## Why

The non-normative note in "Per-team keep list for minimal flag-called events", added in PostHog/sdk-specs#359, says which kinds of filter entry add a key to the list and which keys the server leaves out. Those details do not match the server. For example, the note says that the server leaves out keys that capture or ingestion set, but a minimized event can lose such a key, so the server lists it.

The server's rules for single keys change as capture, ingestion and filters change, so a note that lists them goes out of date. SDKs do not need them, because they use every entry as sent.

## What Changes

- `feature-flag-called-tracker`: the note on how the server builds the list states the principle and names no keys or entry types:
  - the list names the event properties that the team's test-account filter reads, directly or through capture and ingestion;
  - it holds names only, never filter values;
  - the server sends neither the list nor a `true` boolean when it cannot show that the list is complete, or when the list would name something that a reader of the flags responses may not see.

The archived change `2026-12-29-keep-test-account-filter-keys-on-minimal-flag-calls` keeps its original note and its mention of "leave-outs" as history. This change supersedes them.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `feature-flag-called-tracker`: the non-normative note in the keep-list requirement.

## Impact

Not a breaking change. No normative text, scenario or wire format changes. No SDK needs a change, because SDKs use every entry as sent and must not depend on how the server builds the list.
