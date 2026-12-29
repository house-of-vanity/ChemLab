# Android WebGL rendering budget

Android touch browsers use an adaptive 3D-only budget, beginning at **90% internal render resolution and 16 reflection march steps**. The canvas/UI, physics, textures and chemical state are unchanged. After two 2-second windows consistently below 28 FPS, the budget is reduced one level; after five windows above 43 FPS, it recovers one level, with a settling interval after each change. Levels are 100/24, 90/16, 80/12, 72/8 and 65/8 (3D resolution % / SSR steps). Inactive tabs do not count toward adjustment. iPad default and desktop Web and RTX defaults are unchanged.

The screen-space reflection trace preprojects its ray once, uses the same homogeneous projection at each step, reconstructs only necessary view depth coordinates, and keeps analytic environment fallback. On smaller mobile budgets, weak Fresnel/rough reflections do not march and hit refinement uses two iterations. A glass fragment whose underlying fill cannot transmit the opaque scene no longer fetches its color. Actual reflection and refraction paths remain available; no scene-specific material substitution.

The existing Web settings expose Auto (Android) or fixed resolution/reflection selections independently. For a reproducible fixed-quality A/B in a fresh session, use `?render_scale=100&reflection_steps=24` vs `?render_scale=80&reflection_steps=12`; explicit parameters suppress automatic adjustment for the corresponding field. DevTools can read `window.chemlabRenderBudget` for the current scale/step setting. This describes the mechanism, not a hardware measurement; physical device FPS must be measured on that device.

Logic smoke: `godot --headless --path game --script res://tests/web_render_budget_smoke.gd`.
