<p align="center">
  <img src="docs/chemlab-logo.svg" alt="ChemLab — a playable chemistry lab" width="420">
</p>

<h3 align="center">Build a laboratory. Explore chemistry. Make the invisible visible.</h3>

<p align="center">
  <a href="https://house-of-vanity.github.io/ChemLab/"><img src="https://img.shields.io/badge/PLAY_THE_DEMO-0d756b?style=for-the-badge" alt="Play the demo"></a>
  <a href="https://github.com/house-of-vanity/ChemLab/actions/workflows/pages.yml"><img src="https://github.com/house-of-vanity/ChemLab/actions/workflows/pages.yml/badge.svg?event=push" alt="Web build and deploy"></a>
</p>

**ChemLab is a 3D chemistry sandbox game.** Assemble your own glassware, connect equipment, add substances and experiment with a simulation grounded in real chemical and physical principles.

- **Make it your own.** Build, heat, stir, pour and connect laboratory equipment. Save your experiments locally.
- **See what you normally can't.** Switch between pH, temperature, gas pressure, composition, phases and motion visualizations.
- **Explore the science.** Try distillation, gas exchange, organic acid–base chemistry, crystallization and heat transfer.
- **Play anywhere.** Launch in a desktop or mobile browser, or use the native desktop build.

## Simulation depth at a glance

| Area | Current model |
| --- | --- |
| Chemical reactions | Selected acid-base equilibria, organic models and approximate kinetics |
| Thermodynamics & phases | Reduced phase equilibria, evaporation, condensation, dissolution and crystallization |
| Heat transfer | Spatial conduction, approximate convection, wall and thin-plate heating |
| Liquid dynamics | Diffusion, stirring, inertia and gravity-driven transfer; no full CFD |
| Gas dynamics | Ideal-gas pressure, finite gas exchange, flow through connections and a local jet model |
| Visual chemistry | Composition, pH, phase, temperature and flow maps driven by the simulation |

ChemLab balances scientific accuracy with real-time play. Supported models are checked against numerical tests and published evidence, but the game uses explicit approximations and does not predict every possible reaction. It is an educational playground, not a laboratory safety or design tool.

[Scientific models & limitations](docs/sandbox.md)  |  [Verification](docs/verification.md)  |  [Development](docs/development.md)
