# Laboratory rendering profile

The Sandbox uses a static, render-only room: a neutral tiled wall, light
fittings, low-poly reagent-bottle silhouettes and shelves, a cabinet bench,
and a subtle epoxy worktop. Parts remain within the original bench geometry.
Room geometry is batched once per material/shadow mode; the two backdrop
walls are individually hidden from behind on camera orbit. Room props do not
participate in simulation, collision, picking, or vessel capacity.

**Forward+ desktop:** existing cached procedural sky softboxes, three
direct/fill/rim lights, modest SSAO and 2x MSAA scoped to the Sandbox, a
single static-room box-projected reflection probe capturing only the room
layer (UPDATE_ONCE), dielectric Fresnel and a restrained screen-reading
transmission approximation. This is not ray traced refraction. Godot's
screen texture contains the opaque pass, not transparent objects, so the
glass shader uses a low opacity contribution, particularly below the
current liquid level. It does not claim nested glass-liquid optics.

**Compatibility / Web / Mobile:** the same bench and style, fewer background
props, reduced lighting, opaque-room batching, lighter Fresnel/specular
lobes without screen reads, SSAO or a reflection probe. No solver changes.

The liquid shader adds a wetting rim and slight optical meniscus normal
tilt on the existing volume-integrated fill plane. This is a material
approximation, not a deformation or alteration of calculated liquid volume,
and it does not invent simulated surface motion. Real indicator colors and
diagnostic fields remain sourced from the simulation.

All added resources are original procedural assets: the map generator and
attribution are in game/assets/lab_render. No external proprietary assets
were added.

Godot 4.8 references:
- https://docs.godotengine.org/en/4.8/tutorials/shaders/screen-reading_shaders.html
- https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/reflection_probes.html
- https://docs.godotengine.org/en/4.8/tutorials/3d/environment_and_post_processing.html

## Test observations

RTX 4070 Ti, isolated hidden render tests, 1280×800:
- Forward+ and Compatibility actual Color Change before/after screenshots,
  pH 8.97258 -> 4.02390, blue -> yellow, no visual shader errors.
- SANDBOX_REVIEW regression: identical pH and 44.998100 mL transfer accepted,
  remaining 135.0018998 mL.
- Distillation 3-vessel fixture, static scene, after warmup, hidden
  render-frame loop (not actual visible FPS): baseline Compatibility p95
  1.72 ms, new 1.74 ms; Forward+ baseline .56 ms, new 1.36-1.48 ms
  (Desktop has additional optical passes).
- Static batching reduced room draw calls from 427 / 551 to 281 per frame
  in both renderers, close to the prior 273. Hidden frame-loop results
  are indicative performance diagnostics only, not a mobile device benchmark.
