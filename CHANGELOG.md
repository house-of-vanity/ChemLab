# Changelog

## v0.1.0-rc8

- Read-only Registry Explorer: sortable structured views of substances, reactions, evidence, phase models, coverage and optical profiles, with chemical structures, missing-data statuses, searchable cross-references and navigation history.
- Shared visual optical profiles and inventory-driven illustrative calcite suspension, using bounded light transport approximations. Source and uncertainty are explicit; no unmodeled chemistry is activated.
- Reduced glass distortion, procedural laboratory finishes, rounded room and instrument details, independent surface wakes and viscosity-aware bubble advection.
- RTX physical notebook and instrument-face geometry, directional volume scattering from actual lights, and warm lamp with subtle filtered brightness variation.
- Desktop and compatibility smoke checks completed locally; the tag-triggered Pages workflow builds the packaged Web demo from source.

## v0.1.0-rc7

- Track reaction-formed fractions per substance and phase, preserving them across transport and experiment saves. Compact green origin badges in the shared vessel and flow inspector.
- New reversible Water cycle classroom demonstration, using existing equilibrium and transfer primitives.
- Restore environmental readouts and non-overlapping notes in the acyl substitution classroom. Use qualitative acid/base balance rather than an undefined numeric pH.
- Separate native ray-tracing assets from the browser export.

## v0.1.0-rc6

- Desktop RTX glass and liquid optics, warm adjustable desk lighting, scene materials, condensation and flow visualization.
- Expanded sourced structure and physical-property registry, evaporation/boiling cues and binary phase coverage.
- Unified reaction provenance and compact conversion indicators. New single-flask acyl substitution classroom model with independent input buttons and order-independent symbolic contact; no physical kinetics or numeric pH inferred for an unspecified medium.

## v0.1.0-rc5

- Clearer motion ribbons with compact direction markers, short fades through connector ends, and spreading ambient gas plumes. Passive equipment and pipe labels are disabled by default except pH; full live measurements remain in the inspector.
- Closer touch zoom, sideways stopper parking behind the opening, and illuminated red hotplate heat buttons.
- Live note digits briefly flash green or red when displayed values rise or fall; column note moved forward. Mode selector reveals every option, with distinct amber selection feedback.
- Small, lightweight interactive spring-bench figurine among the reagent bottles.

## v0.1.0-rc4

- Source-traceable substance registry and explicit model coverage, with six additional classroom substances and conservative mixture models.
- Fresh connected laboratory with water / propylene glycol staged separation, reflux, measured stream composition and a virtual indicator experiment. The binary separation is an ideal approximation.
- Compact phase and directional composition cards, measured throughput labels, live note bindings, and bounded time histories for amount, rate and temperature.
- Per-object visualization pins, portable compressed experiment codes, responsive touch-hold movement, independent valves and stoppers, and Web loading and iPad rendering refinements.

## v0.1.0-rc3

- Fresh Lab Showcase combines three independently working stations on a shared bench at 1x: water distillation (70 C target), warm-air jet (200 C dry-air source target), and connected evacuated flasks with an Admit air action.
- All hotplates expose a 0–200 C source setting; ordinary chemistry explicitly limits the modeled medium to its 95 C domain.
- Notes explain each station and visualization modes; camera framing adapts to portrait/landscape.
- Retired the qualitative metal-grain illustration; generic conservative material physics is unchanged. Legacy saves remain readable with the obsolete illustration action removed.

## v0.1.0-rc2

- New responsive workbench, Parts and Chem catalogs with searchable species and metadata, exact surface picking and hover/selection outlines.
- Unified live inspector with compact actions, heater/stir controls, pinned cards, clear incoming/outgoing flow and fixed/scrollable mobile panels.
- Local named experiment saves, copies and restore; all 15 built-in experiments remain available.
- Fixed-step acceleration up to 60× with CPU time budget and typed/draggable numeric controls.
- Legible motion indicators, independent pan/pinch/twist gestures, stable visualization rail and short-tap animated labels.
- Fresh sessions open Water distillation in Motion, with heating initially off; the header displays the Cargo build version.

Release candidate: the scientific calculations remain educational approximations, not lab safety or engineering predictions.
