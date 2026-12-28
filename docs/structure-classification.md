# Structural classification and reactive sites

Initial internet identity review: 2026-12-28. All 75 registry entries checked.
The snapshot `crates/sim/data/structure_identity_evidence.json` retains the PubChem PUG REST identity results (exact project SMILES and names).
66 existing structures matched, eight additional identities supplied by name;
silicone oil is a material family, not a single molecule. Unassigned stereo
stays unassigned. PubChem supplies computed structural identity, not reaction
measurements. The PDMS family was checked using PubChem and Gelest technical
data; no chain length or viscosity is inferred.

For new identities run `python tools/fetch_structure_identity.py` and review the recorded identity first. Use `--id <id>` for an intentional recheck. For families and ambiguous structures require human-reviewed evidence.

Regenerate offline: `python tools/classify_substances.py` (RDKit 2026.09.3 build
tool only); verify with `--check`. The Rust loader checks coverage, group counts,
and atom indices. The game has no RDKit runtime dependency.

Each substance has a classification source, canonical SMILES, formal charge,
functional groups and multiplicity, atom-indexed formal Lewis pair counts where
defined, contextual availability, and potential roles. O in water is a donor;
acetone has a carbonyl O donor and C electrophilic center, and two alpha-H
centers; pyridine and pyrrole differ even though both contain N. Protonated
ammonium lacks an available pair. A Lewis valence representation does not
describe bulk salts, electronic ground state, metal coordination, or kinetics.
No automatic pKa, reaction prediction, process conditions, or pairwise
compatibility is inferred. Exact equilibrium constants and observed data are
still required before a reaction runs.

Sources: [IUPAC functional group](https://goldbook.iupac.org/terms/view/F02555),
[Lewis base](https://goldbook.iupac.org/terms/view/L03511),
[nucleophile](https://goldbook.iupac.org/terms/view/N04249),
[electrophile](https://goldbook.iupac.org/terms/view/E02020),
[RDKit hierarchy](https://www.rdkit.org/docs/source/rdkit.Chem.FunctionalGroups.html),
[PubChem PUG REST](https://pubchem.ncbi.nlm.nih.gov/docs/pug-rest).
