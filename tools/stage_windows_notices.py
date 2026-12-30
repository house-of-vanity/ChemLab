"""Stage native dependency notices from the exact resolved locked Cargo metadata."""
import json
from pathlib import Path
import shutil
import sys
from stage_web_notices import STATIC, checkout, license_files

stage, metadata, rust_std = map(Path, sys.argv[1:])
licenses = stage / "licenses"
licenses.mkdir()
for name in ("Godot-LICENSE.txt", "Godot-COPYRIGHT.txt", "Godot-AUTHORS.md",
             "godot-rust-MPL-2.0.txt", "LiberationSansBoldLICENSE.txt"):
    shutil.copyfile(STATIC / name, licenses / name)
shutil.copyfile(rust_std, licenses / "Rust-std-COPYRIGHT-library.html")
root = STATIC.parents[1]
shutil.copyfile(root / "game/addons/True_Ray_Tracing/LICENSE.txt", licenses / "True_Ray_Tracing-LICENSE.txt")
shutil.copyfile(root / "game/assets/labware/README.md", licenses / "labware-attributions.md")
shutil.copyfile(root / "game/assets/lab_render/README.md", licenses / "texture-attributions.md")
packages = [p for p in json.loads(metadata.read_text(encoding="utf-8-sig"))["packages"] if p.get("source")]
lines = ["Third-party Cargo dependencies (including build-only crates):", ""]
for p in sorted(packages, key=lambda p: (p["name"], p["version"])):
    name, version, spdx = p["name"], p["version"], p.get("license")
    if p["source"] != "registry+https://github.com/rust-lang/crates.io-index" or not spdx:
        raise ValueError(f"Unverified dependency source/license: {name}")
    files = license_files(p)
    if not files and name == "nanoserde-derive" and spdx == "MIT":
        siblings = [q for q in packages if q["name"] == "nanoserde" and q["version"] == version and checkout(q) == checkout(p)]
        if len(siblings) == 1:
            f = Path(siblings[0]["manifest_path"]).parent / "LICENSE-MIT"
            files[f.name] = f
    if not files and spdx != "MPL-2.0":
        raise ValueError(f"No notice for {name} {version}")
    dest = licenses / "rust" / f"{name}-{version}"
    dest.mkdir(parents=True)
    for filename, file in files.items():
        shutil.copyfile(file, dest / filename)
    lines += [f"{name} {version}: {spdx}", f"https://crates.io/api/v1/crates/{name}/{version}/download"]
    if spdx == "MPL-2.0":
        lines.append("MPL text: godot-rust-MPL-2.0.txt; upstream corresponding source is the exact crate link above.")
    lines.append("")
(licenses / "Cargo-NOTICES.txt").write_text("\n".join(lines), encoding="utf-8")

