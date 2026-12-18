## Why

The `identify` spec says what `$set` carries, but never says whether the person properties also
appear in the `$identify` event's own `properties`. Server SDKs diverged on that silence:
posthog-go, posthog-python and posthog-node keep them out, while posthog-ruby copied them into
both until [PostHog/posthog-ruby#439](https://github.com/PostHog/posthog-ruby/pull/439)
(fixing PostHog/posthog-ruby#438), and posthog-php still copies them.

The duplicate has a cost beyond payload size: it makes the `$identify` event itself filterable by
values that belong to the person, so an insight written against one SDK's `$identify` events
silently finds nothing against another's. No other event family does this — `$groupidentify`
keeps group traits inside `$group_set` and does not mirror them.

## What Changes

- One new `identify` requirement, **Server identify sends person properties only in `$set`**: the
  person-property argument goes to `$set` (and `$set_once`), and SHALL NOT also be copied into
  the event's `properties`, which carry the SDK's event metadata and whatever the caller passed
  through a dedicated event-property argument. A `$set` supplied through the event-property
  argument merges under the person-property argument, which wins key by key.
- The requirement records the observable consequence: an insight filtering `$identify` events on
  an event property such as `email` stops matching for an SDK that drops the duplicate, and must
  filter on the person property instead.
- Prose update: the `identify` server flow (Behavior step 2) says `properties` carries event
  metadata only.
- `acceptance/public/identify.feature` gains the two scenarios. They stay on the descriptive
  `@server` tag; the second needs a surface with a separate event-property argument, which no
  adapter declares yet.

## Reference mapping

- posthog-ruby `origin/main` `19e50c3895d488a990ee3c4f71d3c971e47117ea`,
  `lib/posthog/field_parser.rb` `parse_for_identify`: `properties: common[:properties] || {}`,
  previously `properties.merge(common[:properties] || {})` (PostHog/posthog-ruby#439, merged
  2026-12-15).
- posthog-go `identify.go`: `Properties` is sent as `$set`; `EventProperties` is the separate
  event-property argument, and a `$set` inside it merges under `Properties`.
- posthog-python `posthog/client.py` `set()` / `set_once()`: builds `$set` with no copy.
- posthog-node through `@posthog/core` `packages/core/src/posthog-core-stateless.ts`
  `identifyStateless`: the `properties` argument is documented as event properties, with person
  properties passed under `$set`.
- posthog-php `origin/main` `13c33c94b51cb14f462b9ebc706059a91588a7dc`, `lib/Client.php`
  `identify()`: `$message['$set'] = $message['properties']` and `properties` is left in place, so
  it still duplicates.

Covering tests: posthog-ruby `spec/posthog/client_spec.rb` and
`spec/posthog/fixtures/wire/event_family.json`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `identify`: one added requirement.

## Non-goals

- Client SDKs. The client flow already lists the `$identify` event's properties as
  `$anon_distinct_id`, `$set` and `$set_once`, and no client divergence was found.
- `$set_once` semantics, the person-properties dedup hash, and the `set` / `set_once` surfaces
  beyond the no-copy rule.
- Re-scoring `compliance/posthog-php.md`; posthog-php is recorded as not conforming yet.
