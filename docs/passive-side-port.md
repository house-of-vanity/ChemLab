# Ordinary passive side connections

An ordinary vessel's side port is not a permanent liquid-only channel. `lab_surface_temperature.gd` integrates the authored interior profile below the real mounted port seat and reports the contact fraction plus local height gradient via the bridge. The Rust sandbox uses its authoritative liquid inventory at every step to select transport. The solver does not accept a visual phase flag. Closed valves reset transport ledgers; opening them restores the modeled connection. The geometry is derived on scene restore, not duplicated in scenario files.

- When both ordinary port seats are above the liquid surface, the existing pressure relaxation and species diffusion kernel connects their headspaces. Species may travel in opposite directions at equal total pressure even when net bulk flow is zero.
- When a source seat is submerged, pressure and reduced hydrostatic head can move ordinary liquid. The capped relaxation respects the destination's remaining volume and numerical pressure domain, limits the source to liquid above its opening, and conserves species/provenance. It does not sweep source gas from the headspace. A dry seat cannot draw liquid below its opening. The phase changes when the seats emerge; explicit pumps and special cooled drains retain their prior semantics.
- Flow and material cues use the actual accepted solver ledger, not the connector family. Dry gas is visually transparent; water-vapor wisps require actual water-vapor transport.

This is a reduced virtual laboratory model, not measured hose conductance, resolved multiphase flow, or real equipment guidance. The wet contact height is approximate over large changes, and gas breakthrough into a submerged endpoint and hose liquid inventory are not resolved. The rate law is intentionally bounded; it is not calibrated to a specific physical apparatus.

Regression: Rust `cargo test -p chemlab-sim --test sandbox` and Godot `--sandbox-passive-connection-smoke` exercise ordinary dry and wet side links, valve isolation, net-zero diffusion, pressure-driven transfer, phase switching, and conservation.
