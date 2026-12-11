## ADDED Requirements

### Requirement: Setup replaces a stored distinct id it cannot use

When setup restores persisted identity, a stored distinct id that cannot be used as an identifier SHALL be treated as missing: the SDK SHALL generate a new anonymous id, store it as the distinct id, and mark the user anonymous, instead of restoring the stored value. A stored value is usable when it is a non-empty string, or a finite number in an SDK whose storage decodes numbers. Any other stored value — JSON `null`, a boolean, an object, an array, an empty or whitespace-only string, or a non-finite number — SHALL NOT be restored. An SDK SHOULD also refuse a stored string that its own `identify` refuses, because ingestion will not merge such an id and every install that holds one would otherwise share one person; browser refuses `undefined`, `null`, `distinct_id` and `distinctid` in any case, and its cookieless sentinel outside cookieless mode. The SDK SHOULD log a warning that names the unusable value's type and not the value itself, and SHALL NOT warn when no id was stored at all.

The replacement id is a new identity, so before feature flags load the SDK SHALL drop the persisted state bound to whoever owned the unusable id: the identified user id, groups and stored group properties, stored person properties, the person-processing flag, the alias marker, cached feature flags with their payloads, errors and request metadata, and the record of which flag reads were already reported. It SHALL keep consent, the session, initial person info, and the super properties the app registered — unlike `reset`, which also clears them.

A stored device id that is itself usable SHALL be kept, so the device keeps its identity across the repair; a missing or unusable one SHALL be replaced with the generated id. An identified bootstrapped distinct id SHALL win over an unusable stored id, rather than the stored id winning as an already-identified user. Generating the replacement id can run application code (a configured id generator) and a sibling context can publish an identity through shared storage meanwhile, so an SDK whose storage is shared SHALL re-read it immediately before writing and SHALL keep a usable identity that appeared in the meantime.

The repair runs when setup restores identity. An unusable id that application code stores while the SDK is running is out of scope until the next setup.

#### Scenario: An unusable stored distinct id is replaced with an anonymous id (@client)
- **GIVEN** persistent storage holds the distinct id `null`
- **WHEN** the SDK is set up with token "test-token"
- **AND** an event is captured
- **THEN** get distinct id should return a newly generated anonymous id
- **AND** the captured event's `distinct_id` should be that id
- **AND** the user state should be anonymous

#### Scenario: A usable stored device id survives the repair (@client)
- **GIVEN** persistent storage holds the distinct id `false` and the device id "existing-device"
- **WHEN** the SDK is set up with token "test-token"
- **THEN** get distinct id should return a newly generated anonymous id
- **AND** the stored device id should still be "existing-device"

#### Scenario: The previous owner's state does not follow the replacement id (@client)
- **GIVEN** persistent storage holds the distinct id `null`, the identified user id "user-123", a group of type "company" with key "acme", stored person properties, cached feature flags, and a super property "plan" equal to "pro"
- **WHEN** the SDK is set up with token "test-token"
- **THEN** the identified user id, the groups, the stored person properties and the cached feature flags should be cleared
- **AND** the super property "plan" should still equal "pro"
- **AND** no feature flag request should be sent for "user-123"

#### Scenario: An identified bootstrapped id wins over an unusable stored id (@client)
- **GIVEN** persistent storage holds the distinct id `false` and the user state identified
- **WHEN** the SDK is set up with token "test-token" and a bootstrapped identified distinct id "bootstrap-user"
- **THEN** get distinct id should return "bootstrap-user"
- **AND** the user state should be identified

#### Scenario: A usable stored distinct id is restored unchanged (@client)
- **GIVEN** persistent storage holds the distinct id "user-123" and the user state identified
- **WHEN** the SDK is set up with token "test-token"
- **THEN** get distinct id should return "user-123"
- **AND** no replacement warning should be logged

## Narrative alignment

When syncing this delta, extend **Behavior** item 5 to say that restoring identity checks the
stored distinct id, and that a stored value the SDK cannot use is replaced rather than restored.
Add the replacement identity and the dropped identity-bound state to **State written**. No other
requirement changes.
