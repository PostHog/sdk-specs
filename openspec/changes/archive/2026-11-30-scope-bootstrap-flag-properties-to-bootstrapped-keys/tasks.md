## 1. Spec delta

- [x] 1.1 Modify **Bootstrapped flag reporting on `$feature_flag_called`**: scope attachment of the three bootstrap properties to keys that were bootstrapped, keep the global meaning of the `$used_bootstrap_value` value, record the posthog-js known gap, add a not-bootstrapped scenario

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Run `openspec archive` to sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 posthog-js (web), posthog-js-lite and `@posthog/electron`: attach the bootstrap properties only for a key that was bootstrapped
- [ ] 3.2 Decide whether the "flags loaded from remote" signal survives a process restart (natives keep it in memory, the shared core persists it)
