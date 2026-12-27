# Solid-body support: educational prototype

The Rust `SolidContactGrid` is a generic, equal-capacity spatial lattice for a passive,
benign normalized tracer. It distinguishes a finite liquid reservoir from solid
cells, uses conservative pair exchanges across declared faces, and has no model
of mechanical strength. Cost is O(cells) per step; mesh topology and edges are
cached. Small grids are CPU-first, including the browser build; this avoids GPU
dispatch and readback overhead. The independent solver can later be adapted to
safe material-specific validated models.

The Al/Ga Sandbox preset is **a qualitative storyboard, not a simulation of
material failure**. It illustrates the concept of grain boundary interaction and
schematic separation using deterministic prebuilt grain meshes. Playback percent
is a normalized animation coordinate: no relation to actual times, temperatures,
loads, proportions, weakening parameters, or material performance. Existing
speed/pause controls only change viewing speed. No actual experimental procedure
or material damage parameters are included. See qualitative mechanism discussion
in *Molecular Dynamics Simulation of Ga Penetration along Grain Boundaries in Al:
A Dislocation Climb Mechanism*, Phys. Rev. Lett. 99, 025501,
https://doi.org/10.1103/PhysRevLett.99.025501.
