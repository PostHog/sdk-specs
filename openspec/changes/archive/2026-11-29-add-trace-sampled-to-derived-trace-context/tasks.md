## 1. Spec delta

- [x] 1.1 Require `$trace_sampled` alongside the derived IDs in **Active trace context on exception
  events**, with the omit-rather-than-guess allowance
- [x] 1.2 State that caller-supplied suppression keys off `$trace_id` and `$span_id` alone
- [x] 1.3 Add the sampled, unsampled and caller-supplied-ID scenarios
- [x] 1.4 Name `$trace_sampled` in **Absent or unreadable trace context on exception events**
- [x] 1.5 Name `$trace_sampled` in `capture`'s step-3 fill list

## 2. Validation

- [x] 2.1 Check the property name, type and precedence against posthog-python
  `posthog/exception_utils.py` and `posthog/capture_event.py` on `main`
- [x] 2.2 Confirm no other SDK ships a different `$trace_sampled` shape today
- [x] 2.3 Archive the change and sync the deltas into `openspec/specs/`
