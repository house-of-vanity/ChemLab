"""Stage public third-party notices for the exact exported Cargo dependency graph."""
import argparse
import html
import json
from pathlib import Path
import re
import shutil
import zipfile

ROOT = Path(__file__).resolve().parents[1]
STATIC = ROOT / "third_party" / "licenses"
NOTICE = re.compile(r"^(LICENSE|LICENCE|COPYRIGHT|NOTICE|COPYING|UNLICENSE|AUTHORS)", re.I)


def license_files(package):
    directory = Path(package["manifest_path"]).parent
    found = {f.name: f for f in directory.iterdir() if f.is_file() and NOTICE.match(f.name)}
    if package.get("license_file"):
        f = directory / package["license_file"]
        if not f.is_file():
            raise ValueError(f"{package['name']}: missing declared license_file")
        found[f.name] = f
    return found


def checkout(package):
    data = json.loads((Path(package["manifest_path"]).parent / ".cargo_vcs_info.json").read_text())
    return data["git"]["sha1"]


def stage(site, metadata, ffi):
    site = site.resolve(strict=True)
    metadata = json.loads(metadata.read_text(encoding="utf-8-sig"))
    licenses = site / "licenses"
    licenses.mkdir(exist_ok=True)
    # Web uses only the stock Godot engine/Rust/Emscripten and never the
    # proprietary NVIDIA SDK. Explicitly list applicable notices.
    for name in ("Godot-LICENSE.txt", "Godot-COPYRIGHT.txt", "Godot-AUTHORS.md",
                 "godot-rust-MPL-2.0.txt", "LiberationSansBoldLICENSE.txt",
                 "Rust-std-COPYRIGHT-library.html", "Emscripten-LICENSE.txt"):
        f = STATIC / name
        shutil.copyfile(f, licenses / name)
    packages = sorted((p for p in metadata["packages"] if p.get("source")),
                      key=lambda p: (p["name"], p["version"]))
    rows = []
    for package in packages:
        name, version = package["name"], package["version"]
        spdx = package.get("license")
        key = f"{name}-{version}"
        if not spdx or not re.fullmatch(r"[a-zA-Z0-9._+-]+", key):
            raise ValueError(f"Unknown license or package identity: {name}")
        # Never publish local manifests, private registry URLs, or credentials.
        if package["source"] != "registry+https://github.com/rust-lang/crates.io-index":
            raise ValueError(f"{key}: unsupported non-crates.io dependency")
        files = license_files(package)
        # nanoserde-derive omits the MIT file. Its sibling has the same source commit.
        if not files and name == "nanoserde-derive" and spdx == "MIT":
            siblings = [p for p in packages if p["name"] == "nanoserde" and
                        p["version"] == version and checkout(p) == checkout(package)]
            if len(siblings) == 1:
                f = Path(siblings[0]["manifest_path"]).parent / "LICENSE-MIT"
                files[f.name] = f
        links = []
        if spdx == "MPL-2.0":
            links.append('<a href="godot-rust-MPL-2.0.txt">MPL-2.0 text</a>')
        if files:
            dest = licenses / "rust" / key
            dest.mkdir(parents=True, exist_ok=True)
            for filename, f in sorted(files.items()):
                shutil.copyfile(f, dest / filename)
                links.append(f'<a href="rust/{html.escape(key)}/{html.escape(filename)}">'
                             f'{html.escape(filename)}</a>')
        if not links:
            raise ValueError(f"{key}: no license notice available")
        links.append(f'<a href="https://crates.io/api/v1/crates/{name}/{version}/download">'
                     'published source</a>')
        if name == "godot-ffi":
            if version != "0.5.6" or spdx != "MPL-2.0":
                raise ValueError("Revalidate the existing WASM Variant patch")
            source = licenses / "godot-ffi-0.5.6-patched-source.zip"
            with zipfile.ZipFile(source, "w", compression=zipfile.ZIP_DEFLATED) as z:
                z.write(STATIC / "godot-rust-MPL-2.0.txt", "LICENSE-MPL-2.0.txt")
                z.write(ROOT / "tools" / "godot-ffi-wasm-variant.patch", "godot-ffi-wasm-variant.patch")
                for f in sorted(ffi.rglob("*")):
                    if f.is_file() and f.name != ".cargo-ok" and not f.is_symlink():
                        z.write(f, Path("godot-ffi-0.5.6") / f.relative_to(ffi))
            links.append(f'<a href="{source.name}">corresponding patched MPL source</a>')
        rows.append(f"<tr><td>{html.escape(key)}</td><td>{html.escape(spdx)}</td>"
                    f"<td>{' · '.join(links)}</td></tr>")
    page = """<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>ChemLab — third-party notices</title>
<style>body{font:16px system-ui;max-width:70rem;margin:2rem auto;padding:0 1rem}
table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:.6rem;border-bottom:1px solid #bbb}
</style>
<h1>ChemLab — third-party notices</h1>
<p><a href="../">Return to ChemLab</a></p>
<p>The following licenses pertain to third-party components, not to ChemLab's original code.
Public visibility alone does not grant an open-source license for that code.</p>
<h2>Engine and runtime</h2>
<ul>
<li>Godot Engine 4.8 stable: <a href="Godot-LICENSE.txt">MIT license</a>,
<a href="Godot-COPYRIGHT.txt">Godot and bundled third-party copyright notices</a>,
<a href="Godot-AUTHORS.md">authors</a>.
<a href="https://godotengine.org/license">Godot licensing information</a>.</li>
<li>Liberation Sans Bold: <a href="LiberationSansBoldLICENSE.txt">SIL Open Font License 1.1</a>.</li>
<li>Rust standard library (nightly 2026-12-27): <a href="Rust-std-COPYRIGHT-library.html">copyright and license notices</a>.</li>
<li>Emscripten 6.0.12: <a href="Emscripten-LICENSE.txt">MIT / University of Illinois–NCSA license</a>.</li>
</ul>
<h2>Visual assets</h2>
<p>Models: <a href="https://tevy.dev/models">Tevy</a>, <a href="https://creativecommons.org/publicdomain/zero/1.0/">CC0 1.0</a>.
Beaker, round-bottom flask, test tube rack (single tube extracted), conical flask.
Other visual materials are original procedural geometry and epoxy maps; the molecular
diagrams are generated by the project's RDKit-based development script (RDKit is not a runtime dependency).</p>
<h2>Rust crates</h2>
<p>Notices include the full locked dependency graph conservatively, including build tools.
The source links point to exact published crate versions. The modified godot-ffi package is
provided separately with the actual applied WASM alignment patch and MPL license.</p>
<table><thead><tr><th>Package</th><th>SPDX license</th><th>Notice / source</th></tr></thead><tbody>
""" + "\n".join(rows) + "\n</tbody></table></html>\n"
    (licenses / "index.html").write_text(page, encoding="utf-8")
    index = site / "index.html"
    game_html = index.read_text(encoding="utf-8")
    marker = '<link rel="license" href="licenses/">'
    if marker not in game_html:
        if "</head>" not in game_html:
            raise ValueError("Godot HTML head unavailable")
        index.write_text(game_html.replace("</head>", marker + "\n\t</head>", 1), encoding="utf-8")
    print(f"WEB_NOTICES_READY crates={len(packages)} license=licenses/index.html", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("site", type=Path)
    parser.add_argument("metadata", type=Path)
    parser.add_argument("patched_ffi", type=Path)
    args = parser.parse_args()
    stage(args.site, args.metadata, args.patched_ffi.resolve(strict=True))
