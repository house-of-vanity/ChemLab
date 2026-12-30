# Condensate appearance (visual layer)

Visual goal: a largely stable glass silhouette and background, matte fog from unresolved droplets, uneven clear local beads as coverage grows, and existing bounded growing/draining visible drops. The solver's vapor inventory, wall-temperature profile and condensate exchange remain authoritative. The 8×8 optical map and the shader's stable cell pattern are inexpensive display proxies, not independent material inventories or a resolved droplet simulation.

## References used for appearance
- [MIT: fogging versus continuous wetting film, photograph of glass slides](https://news.mit.edu/2005/fog). Dense microscopic drops scatter light and obscure detail without large geometric shifts; a uniform film is clearer.
- [Dropwise condensation: experiments and simulations of nucleation and growth of water drops in a cooling system](https://pmc.ncbi.nlm.nih.gov/articles/PMC2631394/), observed time series and coalescence on glass. Used qualitatively for progressive growth, uneven coverage, and merging.
- [Wikimedia Commons: condensed drops inside a laboratory condenser](https://commons.wikimedia.org/wiki/File:Condenser-droplets.jpg), visual reference for localized transparent beads on glass.
- User-supplied photograph of wet glass: a continuous matte background in cold regions, with differing local sizes and density of visible beads. No reference photograph is bundled in the game.

The shared GPU paths use a stationary hashed material-space pattern with moisture-dependent coverage and size, haze/scatter as the dominant response, and very small refraction changes confined to a bead. Only the existing small set of moving, volume-ledger-backed drops creates geometry. This is intentionally a stylized reduced visualization.
