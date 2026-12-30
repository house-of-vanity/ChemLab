# Publishing ChemLab Web to GitHub Pages

The workflow **Build and publish Web to Pages** in `.github/workflows/pages.yml`
deploys on newly pushed tags matching `v*` only. Manual workflow dispatch builds and smoke-tests without deployment. Ordinary commits and branch
pushes do not build or publish. It packages the exact tagged checkout, not a
prebuilt DLL or WASM from somebody's computer.

## One-time repository setup

1. Create a GitHub repository and push the source branch (see below).
2. In the repository, open **Settings → Pages → Build and deployment → Source**
   and select **GitHub Actions**. The included workflow is already the custom
   workflow; do not generate a second one.
3. Ensure Actions are enabled in **Settings → Actions → General**. If the
   repository/organization has an action allowlist, allow the four official
   GitHub actions referenced by the workflow.
4. In **Settings → Environments → github-pages**, permit release tags under
   deployment branches and tags (e.g. select **Selected branches and tags**
   and add a tag rule `v*`), if deployment protection restricts refs to the
   default branch. Each deployment job explicitly requests the minimum
   `pages: write` and `id-token: write` permissions. No personal token or
   publish key is needed.

For a new empty repository, using your own repository URL:

```sh
git remote add origin https://github.com/YOUR-OWNER/YOUR-REPO.git
git push -u origin main
```

Release only after the desired changes are on main and verified:

```sh
git tag -a v0.1.0 -m "ChemLab v0.1.0"
git push origin v0.1.0
```

The version is an example; use a new version tag each time. Do not move
previously published tags. The Actions run's deployment reports the actual
address (normally `https://YOUR-OWNER.github.io/YOUR-REPO/`). For an existing
repository, use its existing remote and branch rather than adding a second
origin. Repository creation and publication are deliberately not performed by
the local build.

## Reproduce the CI build locally

Use PowerShell 7 on Windows. The clean build script installs exact official
Godot 4.8 stable binaries, verifies its release SHA256 and both stock Web
extension-enabled non-threaded template hashes, pins Rust 1.100.0 and nightly
2026-12-27 (with rust-src), and installs emsdk 6.0.12. It compiles the native
helper (needed for the editor import) and the existing audited godot-ffi
Variant-alignment patch on the **WASM target only**; original Cargo.lock is
restored afterward.

```powershell
./tools/build_pages.ps1
python -m pip install playwright==1.66.1
python tools/smoke_pages.py target/web
```

The build produces `target/web/` in a fresh worktree, including the HTML,
PCK, engine/extension WASM, JS and audio assets. An existing export directory
is not overwritten; move it aside or use a clean worktree for a new build.
The smoke test needs installed Google Chrome and tests real desktop and
mobile-size loads under a repository-like path. It asserts no special cross-origin
headers, no isolation and no service worker or page errors. The workflow
uploads only this export directory, not the application source, build caches or native DLLs. Third-party notices and corresponding patched MPL source are staged under `licenses/` during the build. Open `https://YOUR-OWNER.github.io/YOUR-REPO/licenses/` for the notices and source links. See [license provenance](../third_party/licenses/README.md). Public visibility does not grant an open-source license for ChemLab's original code.

The `Web CPU` preset disables threads and enables GDExtensions; it is a
single-threaded Compatibility/WebGL 2 export. Official Godot documentation
states single-threaded Web exports avoid the cross-origin-isolation requirement
for threads. GitHub Pages serves HTTPS, so no custom headers, proxy, container,
or service-worker workaround is needed. The smoke server binds localhost only
(secure browser context) and uses plain static HTTP without special headers.
Local validation: the full native/WASM compile and Godot export succeeded in an isolated worktree using the same installed Godot, emsdk and Rust compiler revisions. The generated Web artifact then reached the Sandbox in Chrome at 1280×800 and 390×844, with zero browser errors. First-time SDK provisioning on a clean hosted runner and an actual Pages deployment have not yet been run; no claims about Safari are made.

References:
- [GitHub: custom workflows for Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages)
- [GitHub: configure your publishing source](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)
- [Godot: exporting for the Web](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html)
- [Official Godot 4.8 release](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable)

The published build.json declares the exact version and Git revision; CI smoke tests verify the running Rust/WASM version against it on both desktop and mobile. Proprietary NVIDIA runtime libraries and license terms are excluded from official stock Web exports.
