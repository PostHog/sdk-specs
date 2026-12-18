## 1. Spec

- [x] 1.1 Add the "Definition polling interval default and minimum" requirement with scenarios for the default, the floor, a negative interval, and a valid interval.
- [x] 1.2 Modify "Automatic definition polling can be disabled": make it mandatory and name the disabled values, including the boolean option for SDKs whose zero value means "omitted".
- [x] 1.3 Require a startup log line when polling is disabled, and a backoff for read-triggered retries of a failed initial load.
- [x] 1.4 Allow the read that starts a retry to wait for it or start it in the background, and state how per-poll delay callbacks warn and yield to the disabled setting.
- [x] 1.5 Add the matching acceptance scenarios to `acceptance/private/flag-definition-loader.feature`.

## 2. Validation and publishing

- [x] 2.1 Validate OpenSpec strictly.
- [x] 2.2 Sync and archive the change and validate canonical specs.
