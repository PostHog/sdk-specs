## ADDED Requirements

### Requirement: Server identify sends person properties only in `$set`

A server SDK's `identify` takes person properties in one argument and puts them in `$set` (and
`$set_once` where the surface has a second argument). It SHALL NOT also copy those properties into
the `$identify` event's own `properties`, which carry only the SDK's event metadata (`$lib`,
`$lib_version`, `$is_server`, `$geoip_disable`, the person-processing control, and anything the
caller supplied as event properties through a dedicated argument).

The person profile is still updated: ingestion reads `$set` and `$set_once`, not the event's
`properties`. Copying them in duplicates the payload and makes the `$identify` event itself
filterable by values that belong to the person, which the rest of the event families do not do —
`$groupidentify` keeps group traits inside `$group_set` and does not mirror them.

Where the surface has a separate argument for the event's own properties, the person-property
argument SHALL NOT reach that map, and a `$set` key supplied through the event-property argument
is merged with the person-property argument, which wins key by key.

This is an observable wire change for an SDK that duplicated: an insight filtering `$identify`
events on an event property such as `email` stops matching and must filter on the person property
instead. The person property itself is unaffected.

Reference: posthog-ruby `origin/main` `19e50c3895d488a990ee3c4f71d3c971e47117ea`,
`lib/posthog/field_parser.rb` `parse_for_identify` now sets `properties: common[:properties] || {}`
instead of `properties.merge(common[:properties] || {})`
([PostHog/posthog-ruby#439](https://github.com/PostHog/posthog-ruby/pull/439), fixing
PostHog/posthog-ruby#438). The SDKs that already behave this way: posthog-go `identify.go`
(`Properties` is sent as `$set`, with a separate `EventProperties`), posthog-python
`posthog/client.py` `set()` / `set_once()` (builds `$set` with no property copy), and posthog-node
through `@posthog/core` `identifyStateless`, whose `properties` argument is documented as event
properties with person properties passed under `$set`. posthog-php `lib/Client.php` `identify()`
assigns `$message['$set'] = $message['properties']` and leaves `properties` in place, so it still
duplicates and does not conform.

Covering tests: posthog-ruby `spec/posthog/client_spec.rb`, "keeps person properties in `$set` and
out of the event properties", and the `$identify` entry of
`spec/posthog/fixtures/wire/event_family.json`.

#### Scenario: Server identify keeps person properties out of the event properties (@server)
- **GIVEN** an isolated SDK instance and a fresh receiver
- **AND** the SDK is initialized with token "test-token" and flush threshold 20
- **WHEN** identify is called with distinct id "user-123" and properties `{ "email": "user@test.test", "plan": "pro" }`
- **AND** pending captures are flushed
- **THEN** exactly one capture request contains exactly one `$identify` event
- **AND** its `$set` equals `{ "email": "user@test.test", "plan": "pro" }`
- **AND** the received event's `properties` has no key `email` and no key `plan`
- **AND** the received event's `properties` still carries the SDK's `$lib` and `$lib_version`

#### Scenario: Server identify keeps caller event properties and person properties apart (@server)
- **GIVEN** an isolated SDK instance and a fresh receiver
- **AND** the SDK is initialized with token "test-token" and flush threshold 20
- **AND** the SDK surface has a separate argument for the `$identify` event's own properties
- **WHEN** identify is called with distinct id "user-123", person properties `{ "plan": "pro" }` and event properties `{ "source": "signup-form" }`
- **AND** pending captures are flushed
- **THEN** exactly one capture request contains exactly one `$identify` event
- **AND** its `$set` equals `{ "plan": "pro" }`
- **AND** the received event's `properties` has `source` equal to "signup-form"
- **AND** the received event's `properties` has no key `plan`
