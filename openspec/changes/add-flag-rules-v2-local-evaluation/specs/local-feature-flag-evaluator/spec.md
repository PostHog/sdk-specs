## ADDED Requirements

### Requirement: The config version selects the evaluator

The local evaluator SHALL choose how to evaluate each flag definition from its `filters.version`, by the version rule of contract 12.0.0 of the public rules v2 contract (`config_versions` in `contracts/feature_flag_rules_v2/registries/literals.json` in posthog-sdk-test-harness 1.39.0):

- absent, or a JSON number equal to `1`: config version 1, which the other requirements of this spec define. `filters.version` is also absent when `filters` itself is missing, `null` or not a JSON object;
- a JSON number equal to `2`, such as `2` or `2.0`: config version 2, which `flag-rules-v2-local-evaluation` defines, in an SDK that has that capability;
- any other value, such as another number, a string, a boolean or `null`: the flag is unsupported, and local evaluation is inconclusive with the reason `unsupported_definition`, whether or not the flag is active. A boolean is not a number here, so `true` is not `1`.

The SDK SHALL read `filters.version` before `active`. The config version 1 rules then return `false` for an inactive config version 1 flag, "Inactive config version 2 flags" in `flag-rules-v2-local-evaluation` decides an inactive config version 2 flag, and an inactive flag of any other version is unsupported, because the SDK cannot know what `active` means in that version.

The other requirements of this spec apply to config version 1 definitions only, except two: "Remote fallback carries known-absent keys" applies to every remote fallback request, and "A stable definition snapshot selects matching throughout local evaluation" applies to every evaluation pass, so a config version 2 flag is also evaluated with the definitions and the matching version of one snapshot. The SDK SHALL NOT evaluate a definition that is not config version 1 with the config version 1 rules, on any path: single reads, bulk reads, evaluated snapshots, payload reads, and the evaluation of a flag that another flag depends on. An SDK without `flag-rules-v2-local-evaluation` treats a config version 2 definition as unsupported, whether or not the flag is active.

A config version 1 condition whose `flag` filter names a definition that is not config version 1 SHALL make the dependent flag inconclusive with the reason `unsupported_definition`, as a dependency with no loaded definition does. This holds whether the named flag is active or not. The flags service does not send such a dependent: a config version 1 flag may not depend on a config version 2 flag, and the definitions feeds leave out a flag whose dependency they leave out.

Why: the config version 1 rules read a config version 2 document as a flag with no conditions and return `false` as a conclusive local result. That result also stops a remote fallback from replacing it.

#### Scenario Outline: The config version selects the evaluator (@server)
- **GIVEN** the definition of "checkout" has `filters.version` <version>
- **WHEN** "checkout" is evaluated locally
- **THEN** it is evaluated <outcome>

  | version | outcome |
  | absent | by the config version 1 rules |
  | `1` | by the config version 1 rules |
  | `2` | by the config version 2 evaluator, in an SDK that has one; otherwise it is inconclusive with the reason `unsupported_definition` |
  | `2.0` | by the config version 2 evaluator, in an SDK that has one; otherwise it is inconclusive with the reason `unsupported_definition` |
  | `3` | not at all: it is inconclusive with the reason `unsupported_definition` |
  | `"2"` | not at all: it is inconclusive with the reason `unsupported_definition` |
  | `null` | not at all: it is inconclusive with the reason `unsupported_definition` |
  | `true` | not at all: it is inconclusive with the reason `unsupported_definition` |

#### Scenario: An inactive flag of an unknown config version is unsupported (@server)
- **GIVEN** the inactive definition of "future-config-version" has `filters.version` 3
- **WHEN** "future-config-version" is read locally
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** no `$feature_flag_called` event claims config version 2 for it

#### Scenario: A config version 2 document never reaches the config version 1 rules (@server)
- **GIVEN** an SDK without a config version 2 evaluator holds a definition of "layout-preview" with `filters.version` 2 and no `groups`
- **WHEN** "layout-preview" is read
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** the read does not return `false` as a local result

#### Scenario: A config version 1 flag that depends on a config version 2 flag is inconclusive (@server)
- **GIVEN** the config version 1 flag "legacy-dependent" has a condition with a `flag_evaluates_to` filter on the config version 2 flag "layout-preview"
- **WHEN** "legacy-dependent" is evaluated locally
- **THEN** local evaluation is inconclusive with the reason `unsupported_definition`
- **AND** "layout-preview" is not evaluated with the config version 1 rules

### Requirement: Config version 1 dates use the project's timezone

For a config version 1 flag, the effective timezone of "Date criteria compare normalized instants in the effective timezone" SHALL be the definitions snapshot's project timezone when the SDK knows it, as "Definition snapshots retain the project's timezone" in `flag-definition-loader` and "Dates are read in the project's timezone" in `flag-rules-v2-local-evaluation` define. It applies to the condition value and to the supplied property value, as the flags service reads both: a date without an offset denotes that wall-clock time in the project's timezone, a bare date its midnight there, and a relative date counts back on that timezone's wall clock.

When the SDK does not know the timezone, config version 1 evaluation SHALL keep the effective timezone it uses without a project timezone, as that requirement defines, and its results SHALL NOT change. An unknown timezone SHALL NOT make a config version 1 criterion inconclusive.

Why: the flags service reads these dates in the project's timezone, so a local result read in another timezone can differ from the remote one near a boundary. Config version 1 has no fallback for this today, and adding one would send remote requests for every date flag of a project whose server does not send the timezone yet.

#### Scenario Outline: A config version 1 date without an offset uses the feed's timezone (@server)
- **GIVEN** the definitions feed has <timezone>
- **AND** the config version 1 flag "launch-window" has one condition: "signed_up_at" `is_date_before` "2024-03-31"
- **WHEN** it is evaluated locally with person property "signed_up_at" equal to "2024-03-30T23:30:00Z"
- **THEN** the result is <result>
- **AND** no remote evaluation request is sent

  | timezone | result |
  | `timezone` "Europe/Oslo" | `false`, because midnight on March 31 in Oslo is "2024-03-30T23:00:00Z" |
  | no `timezone` | `true`, as before the feed carried the timezone |
  | `timezone` "Mars/Olympus_Mons", which the runtime cannot resolve | `true`, as before the feed carried the timezone |
