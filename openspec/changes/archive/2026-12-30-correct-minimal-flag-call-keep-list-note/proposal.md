## Why

The non-normative note in "Per-team keep list for minimal flag-called events", added in PostHog/sdk-specs#359, says that the server leaves out keys that capture or ingestion set, because those keys survive minimization anyway. The server does not leave them out. Ingestion sets keys such as `$ip` and `$geoip_*` only on some events, and on the others a test-account filter reads the value that the caller sent, so a minimized event has to keep it.

The note also does not say that a filter entry on `$active_feature_flags` or `$feature_flags` makes the server fail closed, or which properties a virtual property expands to.

## What Changes

- `feature-flag-called-tracker`: the note on how the server builds the list says that
  - the list includes every event property key that a filter reads, such as `distinct_id`, `$ip`, `$geoip_*` and `$group_0` to `$group_4`;
  - an `event_metadata` entry adds no key, because it reads event columns;
  - `$virt_is_bot` expands to both `$ip` and `$raw_user_agent`, but `$virt_mcp_harness` adds no key;
  - an entry on `$active_feature_flags` or `$feature_flags` fails closed, like a `hogql` entry.

The archived change `2026-12-29-keep-test-account-filter-keys-on-minimal-flag-calls` keeps its original note and its mention of "leave-outs" as history. This change supersedes them.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `feature-flag-called-tracker`: the non-normative note in the keep-list requirement.

## Impact

Not a breaking change. No normative text, scenario or wire format changes. No SDK needs a change, because SDKs use every entry as sent and must not depend on how the server builds the list.
