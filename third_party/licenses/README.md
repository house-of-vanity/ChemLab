# Third-party license source notices

These files are third-party copyright/notice texts, not a license grant for the original ChemLab code.

- Godot Engine 4.8 stable: official source commit `6b1d9928daae3867beddb1110a99468b4b09cf34`, [LICENSE.txt](https://github.com/godotengine/godot/blob/6b1d9928daae3867beddb1110a99468b4b09cf34/LICENSE.txt) and [COPYRIGHT.txt](https://github.com/godotengine/godot/blob/6b1d9928daae3867beddb1110a99468b4b09cf34/COPYRIGHT.txt). Git blob hashes checked against the GitHub API: respectively `0e3ba08d6b2e8cf435241829c96f10b74e4356fe` and `01eae4b19e8f0e57ae39b10d664f3e8b30be3d34`. The referenced AUTHORS list is included (verified Git blob `9507fb0134958c27564d2b15efbee7eccd3c2250`).
- godot-rust 0.5.6, [MPL-2.0 License.txt](https://github.com/godot-rust/gdext/blob/a139167c33195f2e002dc29defb4a5b3216b74d8/License.txt), Git blob `ee6256cdb62a765749a71aae3abea32884301cd1`. Corresponding published crate sources are listed in the web notices; the actual patched godot-ffi source is bundled.
- Rust nightly 2026-12-27, compiler commit `087137af9877bea8fb2762d1d50d3930e220acb5`: `COPYRIGHT-library.html` supplied by the official rust-docs component, copied verbatim (SHA256 `8fd2872a5864e510309cf96473b83980361b6d8d20d1722bbcee1e262f0bcb1f`).
- Emscripten SDK 6.0.12: installed upstream Emscripten `LICENSE`, copied verbatim (SHA256 `620a78084fc7ca97c0b5dea9abf891f3ffcadfdbf305276f099c9c4e12fc1d86`).
- Additional Cargo package notices are copied from source crates according to their exact resolved versions and SPDX metadata when building Pages. This conservatively includes build-only crates.
- [Asset attribution](../../game/assets/labware/README.md) records the Tevy GLB sources and their CC0 license. [Visual material provenance](../../game/assets/lab_render/README.md) records the original generated textures.

- Liberation Sans Bold 2.00.5, copied unchanged from the local Emscripten 6.0.12 FreeType test fixture. SIL OFL 1.1 copyright and license in `LiberationSansBoldLICENSE.txt`, bundled for deterministic scientific glyph rendering.

The build stages all public notices at `target/web/licenses/`, linked via an HTML license relation from the game page. See [Pages deployment documentation](../../docs/pages.md).
