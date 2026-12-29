# Curated showcases and ambient reference

Eight user-facing built-ins plus Free lab, chosen by a stable ID allow-list in `sandbox_presets.gd`. Original preset IDs 0–26 and all internal fixture data remain intact. Curated multi-station presets use appended IDs 27–32. The selector resolves entries by explicit preset ID, saved experiments still persist the full graph and layout, and loading a hidden legacy preset does not add it back to the menu. The web fresh-session default remains Surface motion & optics. Portrait loads focus the first station; Overview restores the full scene.

1. Surface motion & optics (six stations; existing UV, iron, symbolic K/Na and turbidity)
2. Fluid motion & wetting (three meniscus materials + glycerol; equal virtual stir controls)
3. Heat, vapor & separation (water distillation + modeled water/ethanol vapor)
4. Air, gases & pH (connected chamber filling, open vs isolated aqueous gas contact, ambient CO2 pH)
5. Acid/base & diffusion (contact with and without stirring, independent indicator)
6. Solubility & crystals (existing three crystal materials)
7. Organic / reaction origin (glycine charge states, reversible water/ester origin, explicitly symbolic acyl contact)
8. Transfer & wall stress (game) (capacity-limited transfer, isolated game-only water boundary effect)

The atmosphere explorer descriptor is generated from the same Rust reference constants as vent exchange and gas near-field background. [NIST dry air reference](https://tsapps.nist.gov/publication/get_pdf.cfm?pub_id=921756) is normalized to four modeled species; CO2 fixed at 400 ppm dry, not current measured atmosphere. [IAPWS vapor pressure table](https://iapws.org/faqs/faq1) gives saturation pressure approximately 3.17 kPa at 25 C; the model chooses 1.58 kPa water vapor (roughly 50% RH). Actual gas inventory passes through open vents and the existing aqueous Henry and pH kernels, not a duplicated scripted reaction. The registry links each constituent to its substance record and states the fixed reference scope. The `liquid_amount` note binding reads actual phase-specific inventory, allowing observation of dissolved oxygen and ambient carbon dioxide.

Integrated fixture: `--sandbox-curated-smoke` exercises the real chooser at 1280×800 and 390×844, each scene, all desktop note actions, vial/note non-overlap and retained legacy loading. `--sandbox-curated-visual` gives portrait chooser and desktop captures. Ambient fixture: 20 s of model stepping produced positive aqueous CO2 and oxygen and a decrease in pH, while the connected chamber approached ambient pressure.
