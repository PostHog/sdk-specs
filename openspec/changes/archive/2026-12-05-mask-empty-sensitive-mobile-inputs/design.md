## Overview

The contract already defaults to masking sensitive inputs (Behavior items 2, 7 and the always-mask
requirement) and already says an uncertain snapshot should fail closed (Behavior item 11). This
change states the one case those rules left open: what the mask measurement does with an input whose
content is empty at the moment it is measured.

## Key Decisions

- The rule is written as a property of the measurement, not of the renderer: sensitivity decides the
  rectangle, content does not. That is what makes the autofill race safe, and it is testable by
  measuring, then filling, then checking the frame.
- It is scoped to **editable** inputs. A read-only text view cannot gain text between measurement and
  rendering, so masking an empty one adds mask rectangles with no privacy gain; posthog-ios keeps the
  presence check there. The exception is a text view that is secure or carries a sensitive content
  type — multiline React Native `TextInput` lands there — which is masked while empty.
- The subview walk is part of the same requirement because it is the same failure: a subview drawn
  outside a masked field's bounds was returned unmasked.
- The visible consequence (an empty field now renders as a masked block) is stated in the
  requirement, so an SDK author does not read a masked empty field as a defect.
- Android is recorded as already conforming and iOS as conforming from 4.x with #1153, rather than
  stating a winner without naming who implements it.

## Alternatives Considered

- **Mask every empty input, editable or not.** Rejected: it changes read-only text views for no
  privacy gain and would make posthog-ios non-conforming on a case it deliberately kept.
- **Fold this into "Always-mask rules are unchanged by remote masking".** Rejected: that requirement
  is about remote flags not unmasking, and this case applies equally when no remote config is in
  play.
- **Leave it to each platform.** Rejected: the two platforms already disagreed, and the disagreement
  leaked a password into a recording.
