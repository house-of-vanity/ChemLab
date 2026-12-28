# Model time acceleration

The Sandbox clock supports 1–60× requested model time. A 0.10 simulated-second
fixed step is executed repeatedly, never enlarged when rate increases. The
scheduler permits at most 60 substeps per rendered frame, queues at most 6
simulated seconds, and stops further steps once the measured work reaches a
6 ms frame budget (one step is always permitted when due). Excess requested
wall-clock advancement is discarded, not added to simulation time. The
clock displayed by the solver is `SandboxWorld.time()`, so a slower CPU
cannot silently skip chemistry. Slowing down drops old high-rate debt.
Animations consume only credit from completed model steps; manual transfers
advance with those steps while preserving the readable interaction duration.

The numerical model is unchanged. 1×, 8×, and 60× produce equal graph snapshots
after 60 identical 0.10 s steps in the built-in diffusion fixture. Headless
Windows native tests of the three-vessel distillation preset advanced 60 model
seconds for one simulated wall-second of scheduler inputs (24.7 ms measured CPU,
last step about 0.05 ms; actual rate depends on scene and device). Chrome desktop
observed about 60× on the Color change preset; the existing measured-rate HUD is
the authoritative rate, and the numeric control marks budgeting when limited.

The existing corrosion reference model is independently covered by
`cargo test -p chemlab-sim --test corrosion`, but is not an active Sandbox
reaction or interactive preset. Accelerating Sandbox time does not invent or
enable it.

Click/tap a number to edit it with text, or hold and drag horizontally; values
are snapped/clamped by the shared Range control. Transfer, temperature, dosing,
note quantity, pump flow and requested simulation speed use the same control.
On Web, Godot's official experimental virtual-keyboard export option is enabled
to support touchscreen text entry; hardware phone behavior still requires a
test on the actual device.

Native smoke: `godot --headless --path game res://sandbox.tscn -- --sandbox-speed-smoke`.
