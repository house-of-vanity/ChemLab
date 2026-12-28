# Responsive presentation architecture

ChemLab has one Rust world, scenario store and Godot command surface. The mobile
and desktop interfaces should be alternative arrangements of the same view data,
actions, units, current selection, active layer and validated device ranges.
Neither view should own a separate chemistry model or save format.

- Keep catalog entries, species metadata, device values and selection state
  independent of Control geometry. Emit the same action IDs and call the same
  model methods regardless of layout.
- Compact portrait: a bottom sheet for the catalog; compact landscape and large
  windows: a side sheet. Keep the layer rail anchored to the viewport, not to the
  scroll position or sheet visibility. Desktop may show labels beside icons.
- Use Godot ScrollContainer for bounded, clipped vertical content. Keep action
  headers fixed outside the scroll content. A scroll or control drag owns its
  pointer until release; do not also orbit, zoom, select or move the lab object.
- Aim for a 48 x 48 dp touch target even when an icon itself is smaller.
  Godot canvas coordinates are not necessarily CSS pixels or Android dp: verify
  actual hit areas at the intended display scaling, with both orientations.
- Separate frequent input/position events from slower live-data refreshes.
  Update values in place rather than rebuilding the inspector each frame.
  Keep the simulation step and slider mappings consistent across platforms.
- Use existing Godot Controls and reusable scripts rather than an external UI
  framework. Validate actual Web touch input, desktop mouse input, last catalog
  row, fixed action headers, modal layering, rail selection, and saved scenario
  reloads; report browser emulation separately from physical device testing.

References for design and implementation:
- [Android accessibility: touch targets](https://developer.android.com/guide/topics/ui/accessibility/apps)
- [Material 3: bottom sheet guidelines and adaptation to side sheets](https://m3.material.io/components/bottom-sheets/guidelines)
- [Material 3: desktop components](https://m3.material.io/foundations/desktop/components)
- [Godot 4.8 ScrollContainer](https://docs.godotengine.org/en/4.8/classes/class_scrollcontainer.html)
