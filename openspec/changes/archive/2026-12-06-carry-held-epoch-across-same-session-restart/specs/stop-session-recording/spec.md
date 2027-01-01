## Narrative alignment

When syncing this delta, record in **Lifecycle behavior** that a stop does not discard the buffered
replay data of an epoch held under the interaction hold: the hold suppresses the stop's final
flush, and a start in the same session and window adopts the held data again, still held. Point at
"A held epoch survives an explicit stop and restart in the same session" in
`session-replay-ingestion-controls` for the adoption conditions and the cases that discard the
data. No requirement changes in this spec.
