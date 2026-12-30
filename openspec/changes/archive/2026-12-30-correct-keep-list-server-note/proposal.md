## Why

The non-normative note "how the server builds the list" under "Per-team keep list for minimal flag-called events", added in #359, says the list leaves out `distinct_id`, `$ip`, `$geoip_*` except `$geoip_disable`, and `$group_0` to `$group_4`, because they survive minimization anyway. That is wrong. Ingestion sets those keys only on some events. On the others, the test-account filter reads the value that the caller sent, and a minimized event without that value can pass the filter as real traffic. The server therefore lists these keys when a filter entry reads them as event properties.

The note also doesn't say that the server fails closed for a filter entry on `$active_feature_flags` or `$feature_flags`, or how many keys are too many.

## What Changes

- `feature-flag-called-tracker`, the note "how the server builds the list":
  - The list holds every event property key that the test-account filters read, including `distinct_id`, `$ip`, `$geoip_*` and `$group_<n>`. `event_metadata` entries still add no key.
  - The server fails closed for an entry on `$active_feature_flags` or `$feature_flags`, and for more than 50 keys.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `feature-flag-called-tracker`: the non-normative note on how the server builds the keep list.

## Impact

Not a breaking change. No normative requirement or scenario text changes. No SDK needs a change because of this edit: the requirement already tells SDKs to use every entry as sent.
