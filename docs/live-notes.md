# Live notebook stickers

Sticker text may include read-only live values. In the existing sticker editor, pick a vessel and value next to **+ Live** to insert a token with units. The optional decimal suffix `:0`, `:1`, `:2` or `:3` selects precision (default 1). The visible vessel numbers are stable IDs, not the current position in the list. A removed vessel or an unknown/mistyped field/species renders a dash; a known substance truly absent from a vessel renders zero.

Examples:

| Template | Meaning |
| --- | --- |
| `{{1.temp:0}} °C` | Current vessel 1 temperature |
| `{{5.ph:2}}` | Measured model pH, or dash when undefined |
| `{{4.water:1}} mL` | Current liquid water inventory, converted from accepted mmol |
| `{{4.amount.Sucrose:2}} mmol` | Actual current inventory of sucrose across phases |
| `{{2.stage_delta:1}} °C` | Max–min temperature of modeled column stages |
| `{{3.condense:2}} mmol/s` | Signed modeled water condensation (positive) / evaporation (negative) |
| `{{time:1}} s` | Model time, not wall time |

Additional numeric fields: `pressure` (kPa), `volume` (total mL), `liquid` (liquid mL) and `stir` (0–1). The grammar is deliberately not a formula evaluator: no arithmetic, conditions, custom expressions, methods, scripts or object access. Templates retain the existing 180-character sticker limit, with at most eight bindings and bounded formatting. Rendered data never changes the template or triggers its independent optional action button.

The existing snapshots and CL1 share codes already save note text exactly; no storage schema changes are necessary. Old plain notes remain plain. Templates are tokenized once at card rebuild, then rendered from cached current snapshot rows at up to four refreshes per wall second (plus explicit scene edits). Rounded text only redraws the existing paper texture when it changes; the sticker geometry is resized only on actual layout size changes. No physics model or bridge changes.

The connected default demo now exposes source temperature, downstream liquid water inventory and sucrose (accurately zero if retained upstream), indicator pH and column stage temperature range. It does not assert an unsupported separation or reaction.

Native `--sandbox-live-note-smoke` exercises source heating, collected downstream water, absent sucrose, unchanged template and geometry object identity, invalid bindings without side effects, editor insertion, existing action, CL1 roundtrip and old plain note restoration. A local native run rendered 2,000 compile/render iterations in about 31 ms; this is a parser microcheck, not a browser performance benchmark.
