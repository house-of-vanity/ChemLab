# Local Web CPU preview

Godot 4.8 stable, Rust nightly with rust-src, Emscripten 6.0.12. The browser
uses the same Rust simulation core compiled to WASM; Godot uses WebGL 2
Compatibility; compute shaders are intentionally unavailable. No server-side
chemistry or fake UI. Chrome tested on local Windows; Safari/iPhone performance
and remote LAN access are not yet verified.

Install the web extension-enabled single-threaded release/debug templates
with tools/fetch_web_templates.py, and copy the two ZIPs from
target/web-tools/templates into %APPDATA%/Godot/export_templates/4.8.stable.
Install/activate emsdk 6.0.12 at target/web-tools/emsdk, install nightly
with rust-src, and fetch cargo dependencies. Copy the registry godot-ffi 0.5.6
source to target/web-tools/godot-ffi-0.5.6-wasm and apply
tools/godot-ffi-wasm-variant.patch in that copy (git apply). The patch aligns
only the generated Variant opaque storage to 8 bytes on wasm32. It does not
modify native dependencies or simulation formulas.

Run tools/build_web.ps1. It temporarily selects the patched dependency,
restores Cargo.lock, builds the extension and exports target/web/index.html.
Run python tools/serve_web.py to preview over port 8765 on all IPv4 interfaces.
Use the machine's LAN IP on a phone connected to the same network. An inbound
Windows firewall exception may be needed; do not expose the port publicly.
