## ADDED Requirements

### Requirement: Events with person processing create a person on first sight

PostHog ingestion SHALL create one person for a distinct ID the first time it processes an event for that distinct ID with person processing on.
The new person SHALL own that distinct ID, SHALL take the event's `$set` and `$set_once` properties, SHALL take the event's timestamp as `created_at`, and SHALL have `is_identified = false`.

An event with person processing off SHALL NOT create a person.

An `$identify` event without the property `$anon_distinct_id` is not a link.
Ingestion SHALL process it as any other event: it creates the person when none exists, applies `$set` and `$set_once`, links nothing, and leaves `is_identified` unchanged.

#### Scenario: The first event for a distinct ID creates an unidentified person
- **GIVEN** no person owns `user_1`
- **WHEN** ingestion processes a `$pageview` event with `distinct_id` `user_1`
- **THEN** one person owns exactly `user_1`
- **AND** that person has `is_identified = false`

#### Scenario: An event with person processing off creates no person
- **GIVEN** no person owns `user_1`
- **WHEN** ingestion processes a `$pageview` event with `distinct_id` `user_1` and `$process_person_profile` `false`
- **THEN** no person owns `user_1`

#### Scenario: An identify event with no anonymous ID sets properties and links nothing
- **GIVEN** no person owns `user_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1`, `$set` `{"email": "user@example.com"}` and no `$anon_distinct_id`
- **THEN** one person owns exactly `user_1`
- **AND** that person has the property `email` equal to `user@example.com`
- **AND** that person has `is_identified = false`

### Requirement: Only three events link distinct IDs

Ingestion SHALL treat exactly the three events below as links.
A link is an event that tells PostHog that two distinct IDs belong to one person.
The **target** of a link is the event's `distinct_id`.
The **source** is the other distinct ID that the event names.

| Event | Source | Condition |
| --- | --- | --- |
| `$identify` | `properties.$anon_distinct_id` | the property is present |
| `$create_alias` | `properties.alias` | the property is present and not empty |
| `$merge_dangerously` | `properties.alias` | the property is present and not empty |

Ingestion SHALL NOT link distinct IDs for any other event, whatever properties it carries.
Ingestion SHALL NOT read `alias` on an `$identify` event, or `$anon_distinct_id` on a `$create_alias` or `$merge_dangerously` event.

#### Scenario: An identify event with an anonymous ID links it to the distinct ID
- **GIVEN** no person owns `user_1` or `anon_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1` and `$anon_distinct_id` `anon_1`
- **THEN** one person owns exactly `user_1` and `anon_1`

#### Scenario: A create alias event links the alias to the distinct ID
- **GIVEN** no person owns `user_1` or `anon_1`
- **WHEN** ingestion processes a `$create_alias` event with `distinct_id` `user_1` and `alias` `anon_1`
- **THEN** one person owns exactly `user_1` and `anon_1`

#### Scenario: A merge dangerously event links the alias to the distinct ID
- **GIVEN** no person owns `user_1` or `anon_1`
- **WHEN** ingestion processes a `$merge_dangerously` event with `distinct_id` `user_1` and `alias` `anon_1`
- **THEN** one person owns exactly `user_1` and `anon_1`

#### Scenario: Another event that carries an anonymous ID links nothing
- **GIVEN** no person owns `user_1`, `user_2`, `anon_1` or `anon_2`
- **WHEN** ingestion processes a `$set` event with `distinct_id` `user_1` and `$anon_distinct_id` `anon_1`
- **AND** ingestion processes a `signed_up` event with `distinct_id` `user_2`, `$anon_distinct_id` `anon_2` and `alias` `anon_2`
- **THEN** one person owns exactly `user_1`
- **AND** another person owns exactly `user_2`
- **AND** no person owns `anon_1` or `anon_2`

#### Scenario: A link property on the wrong link event links nothing
- **GIVEN** no person owns `user_1`, `user_2`, `anon_1` or `anon_2`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1`, `alias` `anon_1` and no `$anon_distinct_id`
- **AND** ingestion processes a `$create_alias` event with `distinct_id` `user_2`, `$anon_distinct_id` `anon_2` and no `alias`
- **THEN** one person owns exactly `user_1`
- **AND** another person owns exactly `user_2`
- **AND** no person owns `anon_1` or `anon_2`

### Requirement: The outcome of a link depends on which persons exist

When ingestion processes a link whose target and source are different distinct IDs that can be linked, the outcome SHALL be the one this table gives for the state at the time the event is processed.
A source is **restricted** when its person has `is_identified = true` and the event is not `$merge_dangerously` (see "A person that was the target of a link cannot be the source of a later link").

| Target has a person | Source has a person | Outcome |
| --- | --- | --- |
| no | no | Ingestion creates one person that owns both distinct IDs. |
| yes | no | Ingestion attaches the source distinct ID to the target's person. |
| no | yes, not restricted | Ingestion attaches the target distinct ID to the source's person. |
| no | yes, restricted | Ingestion refuses the link. It creates a new person that owns only the target distinct ID. The source's person does not change. |
| yes | yes, not restricted | Ingestion merges the source's person into the target's person. The target's person then owns every distinct ID that the source's person owned, and the source's person no longer exists. |
| yes | yes, restricted | Ingestion refuses the link. Neither person gains or loses a distinct ID. |
| the same person | the same person | No distinct ID moves. Ingestion does not refuse the link, whichever of the two IDs is the target. |

When the target and the source are the same string, ingestion SHALL link nothing and SHALL process the event as an event that is not a link.

In every row, ingestion SHALL also apply the event's `$set` and `$set_once` properties to the person that owns the target distinct ID after the link.

The outcomes SHALL be the same for `$identify` and `$create_alias`.

#### Scenario: A link attaches an unseen source to the target's person
- **GIVEN** a person owns exactly `user_1` and has the property `name` equal to `target`
- **AND** no person owns `anon_1`
- **WHEN** ingestion processes a link with target `user_1` and source `anon_1`
- **THEN** one person owns exactly `user_1` and `anon_1`
- **AND** that person has the property `name` equal to `target`

#### Scenario: A link attaches an unseen target to the source's unidentified person
- **GIVEN** a person owns exactly `anon_1`, has `is_identified = false` and has the property `name` equal to `source`
- **AND** no person owns `user_1`
- **WHEN** ingestion processes a link with target `user_1` and source `anon_1`
- **THEN** one person owns exactly `user_1` and `anon_1`
- **AND** that person has the property `name` equal to `source`

#### Scenario: A link from an unseen target to a restricted source is refused
- **GIVEN** a person owns exactly `user_0` and `anon_0` and has `is_identified = true`
- **AND** no person owns `user_1`
- **WHEN** ingestion processes a link with target `user_1` and source `user_0`
- **THEN** one person still owns exactly `user_0` and `anon_0`
- **AND** another person owns exactly `user_1`
- **AND** ingestion emits the warning `cannot_merge_already_identified`

#### Scenario: A link merges the source's unidentified person into the target's person
- **GIVEN** a person owns exactly `user_1` and has the property `name` equal to `target`
- **AND** another person owns exactly `anon_1`, has `is_identified = false` and has the property `name` equal to `source`
- **WHEN** ingestion processes a link with target `user_1` and source `anon_1`
- **THEN** one person owns exactly `user_1` and `anon_1`
- **AND** that person has the property `name` equal to `target`
- **AND** no other person owns either distinct ID

#### Scenario: A link between two persons is refused when the source is restricted
- **GIVEN** a person owns exactly `user_1` and `anon_1` and has `is_identified = true`
- **AND** another person owns exactly `user_2`
- **WHEN** ingestion processes a link with target `user_2` and source `user_1`
- **THEN** one person still owns exactly `user_1` and `anon_1`
- **AND** another person still owns exactly `user_2`
- **AND** ingestion emits the warning `cannot_merge_already_identified`

#### Scenario: A link between two distinct IDs of one person changes nothing
- **GIVEN** a person owns exactly `user_1` and `anon_1` and has `is_identified = true`
- **WHEN** ingestion processes a link with target `user_1` and source `anon_1`
- **AND** ingestion processes a link with target `anon_1` and source `user_1`
- **THEN** one person still owns exactly `user_1` and `anon_1`
- **AND** ingestion emits no warning

#### Scenario: A link from a distinct ID to itself links nothing
- **GIVEN** no person owns `user_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1` and `$anon_distinct_id` `user_1`
- **THEN** one person owns exactly `user_1`
- **AND** that person has `is_identified = false`
- **AND** ingestion emits no warning

### Requirement: A merge keeps the target's properties and the earlier creation time

When ingestion merges the source's person into the target's person, the surviving person SHALL have these values:

1. Each property of the target's person keeps its value.
2. Each property that only the source's person has is copied to the surviving person.
3. The event's `$set` properties then replace the values of the same keys.
4. The event's `$set_once` properties then fill only the keys that are still absent.
5. `created_at` is the earlier of the two persons' `created_at` values.

#### Scenario: The target's value wins a property conflict and the source fills the gaps
- **GIVEN** a person owns exactly `user_1`, with properties `name` `target` and `plan` `pro`, created at `2026-01-02T00:00:00Z`
- **AND** another person owns exactly `anon_1`, with properties `name` `source` and `referrer` `newsletter`, created at `2026-01-01T00:00:00Z`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1`, `$anon_distinct_id` `anon_1`, `$set` `{"email": "user@example.com"}` and `$set_once` `{"plan": "free", "first_seen_on": "web"}`
- **THEN** one person owns exactly `user_1` and `anon_1`
- **AND** that person has `name` `target`, `plan` `pro`, `referrer` `newsletter`, `email` `user@example.com` and `first_seen_on` `web`
- **AND** that person has `created_at` equal to `2026-01-01T00:00:00Z`

### Requirement: A person that was the target of a link cannot be the source of a later link

Ingestion SHALL keep a merge restriction on each person, in the person field `is_identified`.
It is `false` when the person is created by an event that is not a link.

When ingestion processes a link whose target and source are different distinct IDs that can be linked, it SHALL set `is_identified = true` on the person that owns the target distinct ID after the link.
This SHALL hold when the link attaches a distinct ID, when it merges two persons, when both IDs already belong to one person, and when the link is refused.
`is_identified` SHALL NOT go back to `false`.

Ingestion SHALL refuse an `$identify` or `$create_alias` link whose source's person has `is_identified = true`, unless the source and the target already belong to one person.
A refused link SHALL emit the ingestion warning `cannot_merge_already_identified`.
The linking event itself is still ingested.

Ingestion SHALL NOT apply the restriction to `$merge_dangerously`.

No other event SHALL set `is_identified`.
A person that has received only events that are not links has `is_identified = false`, so a later link can merge it into another person as the source.

#### Scenario: The target of a link becomes restricted
- **GIVEN** no person owns `user_1` or `anon_1`
- **WHEN** ingestion processes a link with target `user_1` and source `anon_1`
- **THEN** the person that owns `user_1` has `is_identified = true`

#### Scenario: A refused link still restricts the target
- **GIVEN** a person owns exactly `user_1` and `anon_1` and has `is_identified = true`
- **AND** another person owns exactly `user_2` and has `is_identified = false`
- **WHEN** ingestion processes a `$create_alias` event with `distinct_id` `user_2` and `alias` `user_1`
- **THEN** the link is refused
- **AND** the person that owns `user_2` has `is_identified = true`

#### Scenario: A distinct ID that was the target of an alias cannot be merged by a later identify
- **GIVEN** ingestion processed a `$create_alias` event with `distinct_id` `anon_1` and `alias` `tmp_1`
- **AND** a different person owns exactly `user_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1` and `$anon_distinct_id` `anon_1`
- **THEN** one person still owns exactly `anon_1` and `tmp_1`
- **AND** another person still owns exactly `user_1`
- **AND** ingestion emits the warning `cannot_merge_already_identified`

#### Scenario: A person that received no link stays unrestricted and can be merged as a source
- **GIVEN** ingestion processed a `$pageview` event, an `$identify` event with no `$anon_distinct_id`, and a `$set` event, each with `distinct_id` `user_1`
- **AND** another person owns exactly `other_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `other_1` and `$anon_distinct_id` `user_1`
- **THEN** one person owns exactly `other_1` and `user_1`
- **AND** ingestion emits no warning

#### Scenario: Merge dangerously merges a restricted source
- **GIVEN** a person owns exactly `user_1` and `anon_1` and has `is_identified = true`
- **AND** another person owns exactly `user_2` and `anon_2` and has `is_identified = true`
- **WHEN** ingestion processes a `$merge_dangerously` event with `distinct_id` `user_2` and `alias` `user_1`
- **THEN** one person owns exactly `user_1`, `anon_1`, `user_2` and `anon_2`
- **AND** ingestion emits no warning

### Requirement: Blocked distinct IDs cannot be linked

Ingestion SHALL NOT perform a link whose target or source is a blocked distinct ID.
It SHALL emit the ingestion warning `cannot_merge_with_illegal_distinct_id`.
It SHALL then process the event as an event that is not a link: the person for the event's `distinct_id` is created when none exists, the event's `$set` and `$set_once` properties are applied, and `is_identified` does not change.
No person SHALL be created for the source.

A distinct ID is blocked when any of these is true:

- It is empty, or it contains only whitespace.
- Compared without regard to case, it equals one of: `anonymous`, `guest`, `distinctid`, `distinct_id`, `id`, `not_authenticated`, `email`, `undefined`, `true`, `false`.
- Compared with regard to case, it equals one of: `[object Object]`, `NaN`, `None`, `none`, `null`, `0`, `undefined`, `$posthog_cookieless`.
- It equals one of the values above wrapped in a pair of single quotes or a pair of double quotes, with the same case rule.
- It contains the NUL character (U+0000).
- It is longer than 400 Unicode code points.

The block applies to links only.
An event that is not a link, with a `distinct_id` from the lists above, is processed as usual.

#### Scenario: A link with a blocked source is not performed
- **GIVEN** no person owns `user_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1`, `$anon_distinct_id` `anonymous` and `$set` `{"email": "user@example.com"}`
- **THEN** one person owns exactly `user_1`
- **AND** that person has `is_identified = false` and the property `email` equal to `user@example.com`
- **AND** no person owns `anonymous`
- **AND** ingestion emits the warning `cannot_merge_with_illegal_distinct_id`

#### Scenario: A link with a blocked target is not performed
- **GIVEN** no person owns `guest` or `anon_1`
- **WHEN** ingestion processes a `$create_alias` event with `distinct_id` `guest` and `alias` `anon_1`
- **THEN** one person owns exactly `guest` and has `is_identified = false`
- **AND** no person owns `anon_1`
- **AND** ingestion emits the warning `cannot_merge_with_illegal_distinct_id`

#### Scenario: Each blocked distinct ID is refused as a source
- **GIVEN** no person owns `user_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1` and `$anon_distinct_id` equal to one of the blocked values `Anonymous`, `GUEST`, `distinctId`, `distinct_id`, `ID`, `not_authenticated`, `Email`, `UNDEFINED`, `True`, `false`, `[object Object]`, `NaN`, `None`, `none`, `null`, `0`, `$posthog_cookieless`, `'null'`, `"undefined"`, a string of three spaces, or a string of 401 characters
- **THEN** one person owns exactly `user_1`
- **AND** ingestion emits the warning `cannot_merge_with_illegal_distinct_id`

#### Scenario: A value that differs only in case from a case-sensitive blocked ID can be linked
- **GIVEN** no person owns `user_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1` and `$anon_distinct_id` equal to one of `nan`, `NULL`, `NONE` or `[OBJECT OBJECT]`
- **THEN** one person owns exactly `user_1` and that value
- **AND** ingestion emits no warning

### Requirement: Link events are dropped when person processing is off

Ingestion SHALL drop an `$identify`, `$create_alias` or `$merge_dangerously` event whose `$process_person_profile` is `false`.
The link SHALL NOT happen, no person SHALL be created, and the event SHALL NOT be stored.
Ingestion SHALL emit the ingestion warning `invalid_event_when_process_person_profile_is_false`.
When person processing is off because the project has turned it off for all events, ingestion SHALL drop the event in the same way and SHALL emit the warning `event_dropped_person_processing_disabled` instead.

This is the ingestion side of the rule in "Caller-supplied event properties take precedence" in `capture`, which keeps a registered `$process_person_profile` off the identity events.
The same drop applies to `$groupidentify`, which is not a link.

#### Scenario: A link event with person processing off is dropped
- **GIVEN** no person owns `user_1` or `anon_1`
- **WHEN** ingestion processes an `$identify` event with `distinct_id` `user_1`, `$anon_distinct_id` `anon_1` and `$process_person_profile` `false`
- **THEN** no person owns `user_1` or `anon_1`
- **AND** the event is dropped
- **AND** ingestion emits the warning `invalid_event_when_process_person_profile_is_false`

#### Scenario: An identify event that links nothing is also dropped when person processing is off
- **GIVEN** no person owns the distinct ID on the event
- **WHEN** ingestion processes an `$identify` event with `$set` `{"source": "server"}`, `$process_person_profile` `false` and no `$anon_distinct_id`
- **THEN** no person owns that distinct ID
- **AND** the event is dropped
- **AND** ingestion emits the warning `invalid_event_when_process_person_profile_is_false`

### Requirement: A merge is refused when the source's person owns too many distinct IDs

Ingestion SHALL refuse to merge a source's person that owns more distinct IDs than the merge limit.
The limit is 10,000 distinct IDs unless the deployment sets another value.
Ingestion SHALL NOT merge part of such a person.
It SHALL emit the ingestion warning `merge_move_limit_exceeded`, and SHALL send the linking event to the dead-letter queue instead of storing it.
The person that owns the target distinct ID SHALL still get `is_identified = true`, as for any refused link.

#### Scenario: A source's person over the merge limit is not merged
- **GIVEN** the merge limit is 2 distinct IDs
- **AND** a person owns exactly `user_1`
- **AND** another person owns exactly `anon_1`, `anon_2` and `anon_3`
- **WHEN** ingestion processes a `$merge_dangerously` event with `distinct_id` `user_1` and `alias` `anon_1`
- **THEN** one person still owns exactly `user_1` and has `is_identified = true`
- **AND** another person still owns exactly `anon_1`, `anon_2` and `anon_3`
- **AND** the event is sent to the dead-letter queue
- **AND** ingestion emits the warning `merge_move_limit_exceeded`
