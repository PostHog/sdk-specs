## 1. Spec delta

- [x] 1.1 Modify **Per-event results drive what is resent and what is reported** (`capture`): optional `limit` and `size`, unknown entry fields ignored
- [x] 1.2 Modify **AI lane configuration is scoped to the AI lane**: the option's new meaning and range
- [x] 1.3 Modify **AI event size and batching on capture v1**: effective limit replaces the 8 MiB ceiling
- [x] 1.4 Modify **Oversized AI events are sent without their content**: size refusal and one resend
- [x] 1.5 Add **The AI per-event cap follows the project's cap reported by capture**

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Purpose, Configuration, Transport and Applicability describe the learned cap

## 3. Validation

- [x] 3.1 `openspec validate --specs --strict --no-interactive`
