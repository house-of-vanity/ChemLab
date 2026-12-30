# Changelog

## v0.1.0-rc16 (release candidate)

- Expanded shared chemical/physical models and phase visuals, including thin films, surface foam, gas handling, and experimental controls.
- Stock WebGL 2 edition retains the shared simulation and Web-compatible renderer; desktop-only GPU capability lookups are isolated from Web parsing.
- NVIDIA desktop renderer is an internal evaluation candidate with verified native Path Tracing / Ray Reconstruction and classic RTX / DLSS Super Resolution profiles; public Windows distribution remains gated pending runtime marks/terms approval. The existing RC15 public Windows installer remains available.

## v0.1.0-rc15

- Enclosed shared laboratory with a fixed common workbench, compatible placement and saved experiment restoration.
- Real neon artwork with optical geometry, simulation-time analogue wall clock, and a colored articulated bench figurine in the shared scene.
- Unified desktop RTX and browser room rendering, lighting and fixture improvements.

## v0.1.0-rc14

- Passive, pressure- and gravity-driven transfer through ordinary side ports, including gas exchange when those ports are above the liquid surface.
- Smooth receding shallow films and realistic condensate microdroplets with gravity-wiped tracks, based on the physical vapor/wall film model; preserve clear dry glass at low liquid volumes.
- More stable glass seating, dielectric boundaries, bubbles, boiling surfaces and translucent vapor without synthetic normal interference, plus explicit separation of RTX glass and liquid descriptors.
- Adaptive Balanced RTX optical sampling and shared instanced material descriptors reduce rendering overhead; the web renderer uses the same lightweight condensate pattern.

## v0.1.0-rc13

- Rebuild the web Registry as a browser-native responsive catalog with compact cards, real scrolling, search/filter, lazy canonical evidence records and desktop browse/detail layout. The native app has a matching compact responsive catalog.
- Make lamp touch capture and height/aim gestures more reliable; prevent native long-press callouts on the game canvas. Compact the visualization mode rail and keep it clear of the inspector.
- Add five authored material sets (wall/plate ceramic, bench, metal and rubber) with lossless albedo/normal/roughness imports, shared mipmapped material textures and existing RTX/Web fallback paths.

## v0.1.0-rc12

- Native-feeling mobile Registry Explorer scrolling: touch swipes track the finger and decay with inertia; rows and nested reference controls activate only on completed taps. Desktop mouse/wheel controls remain unchanged.
- Unified pointer capture for interactive equipment controls, including stopper pulls, valves, switches, and lamp gestures, without accidental camera motion.
- Shared substance add form with validated molar, mass and applicable volume units, phase-aware conversions, and accepted amount feedback. Solids do not offer volume dosing.
- Two virtual potassium showcase stations with the existing symbolic reaction ledger and bounded educational visual effects; still and stirred variants in the visualization group.

## v0.1.0-rc11

- Shared interactive platforms with fitted placement, stacking, movable supported apparatus, elevated hose connections and side-mounted notebook stickers. Save/reload retains the platform and sticker relationships.
- Consolidated bubbles, boiling, condensation, wetting and layered-liquid/emulsion comparisons into one visualization group with a selectable tall-column variant. Eight thematic groups plus Free Lab remain visible.
- Solver-driven bottom nucleation, growing and coalescing bubbles, material-dependent rise, surface drainage and finite rupture, with shared Web/RTX cap geometry and thin-film interference. A bounded condensation film tracks available vapor and wall-temperature bands; larger drops drain and clear tracks.
- Provenance-aware material and reaction registry, physical-property references shared across optical rendering, explicit data gaps and audited interaction/coverage evidence. Layered transport and emulsion behavior remain tied to the common simulation.
- Improved RTX direct lighting, dielectric transmission, finite-area highlights and contact shadows; bounded caustic visibility cue. Correct packed wetness/temperature diagnostic separation and platform outline depth behavior.
- Responsive bottom inspector preview/edit interaction, common camera/long-hold lamp controls, more responsive mobile and desktop pan with safe rear bounds, and adaptive browser rendering budget.

## v0.1.0-rc10

- Replace the mobile Registry Explorer with a true full-viewport browse/detail overlay, searchable categories and evidence filters, paged results and vertically scrolling expandable field cards. The desktop explorer is unchanged.
- Give hosted software-WebGL smoke checks sufficient time to confirm a visible canvas after the actual scene-ready callback; all validation remains required.

## v0.1.0-rc9

- Full-screen Registry Explorer on narrow screens, with separate browse/details navigation; Android home-screen installation from Settings and desktop-client placeholder.
- Common inventory-driven formal stoichiometric ledger for the virtual potassium/water and sodium/water demonstrations. Products and source provenance are visible; released hydrogen is a symbolic record, not a pressure, combustion or kinetics prediction.
- Shared home-laboratory scene, colored glass reagent bottles, procedural finishes, warm adjustable lamp with smooth variation, camera orbit/pan/focus and overview reset. Rounded PTFE-style magnetic stir anchor.
- Registry-defined fluorescence, local conserved composition-driven excitation/emission and independent visible/UV controls; reduced optical transport shared by the RTX and Web Compatibility paths.
- Shared wetting/contact-angle and surface-tension meniscus geometry, plus a separate educational comparison scene. Material boundary registry for borosilicate glass with sourced composition and explicit contact-model coverage; does not certify real lab safety or predict wall failure. Separate fictional topology stress test demonstrates merged outlets and conserved neutral-water flow.
- Eight curated showcase groups plus Free Lab; all underlying legacy presets retain their IDs. Shared registry composition for ambient room air feeds existing gas-transfer and aqueous models.
- Hybrid WebGL optics reuse shared material descriptors and geometry: screen-space depth-tested reflections (up to 24 steps), optical volume sample and render-scale settings, transparent shadow casters, visible condensate and wall runoff.
- Local shallow liquid deposits merge and transition to the volume-integrated fill mesh. Meniscus micro-ripples use viscosity, surface tension and fill geometry with deliberately reduced contact-line motion.
- Worn hotplates share procedural albedo, normal and roughness maps in both renderers; RTX uses a dynamic GPU-resolution budget and adaptive sampling on converged matte regions.
- Consistent mouse/touch hold-to-move, bounded camera navigation and micro performance graphs with real-time lag thresholds, hold-to-copy diagnostics and fixed-size layout.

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
