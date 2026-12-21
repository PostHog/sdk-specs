## ADDED Requirements

### Requirement: Config version 1 dates use the project's timezone

For a config version 1 flag, the effective timezone of "Date criteria compare normalized instants in the effective timezone" SHALL be the definitions snapshot's project timezone when the SDK knows it, as "Definition snapshots retain the project's timezone" in `flag-definition-loader` defines. An unknown timezone is not available to the evaluator, so config version 1 results do not change and no criterion becomes inconclusive for lack of one.

Why: the flags service reads these dates in the project's timezone, so a local result read in another timezone can differ from the remote one near a boundary. Config version 1 has no fallback for this today, and adding one would send remote requests for every date flag of a project whose server does not send the timezone yet.

#### Scenario Outline: A config version 1 date without an offset uses the feed's timezone (@server)
- **GIVEN** the definitions feed has <timezone>
- **AND** the config version 1 flag "launch-window" has one condition: "signed_up_at" `is_date_before` "2024-03-31"
- **WHEN** it is evaluated locally with person property "signed_up_at" equal to "2024-03-30T23:30:00Z"
- **THEN** the result is <result>, which without a known timezone is the result from before the feed carried one
- **AND** no remote evaluation request is sent

  | timezone | result |
  | `timezone` "Europe/Oslo" | `false`, because midnight on March 31 in Oslo is "2024-03-30T23:00:00Z" |
  | no `timezone` | `true` |
  | `timezone` "Mars/Olympus_Mons", which the runtime cannot resolve | `true` |
