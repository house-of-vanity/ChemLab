"""Create the flat Windows release archive and SHA256SUMS; reject missing payload."""
import hashlib
from pathlib import Path
import re
import sys
import zipfile

def pack(stage, dist, version):
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?", version):
        raise ValueError("Invalid version")
    required = ("ChemLab.exe", "ChemLab.pck", "chemlab_godot.dll", "README.md", "build.json", "licenses/Cargo-NOTICES.txt")
    if any(not (stage / f).is_file() or not (stage / f).stat().st_size for f in required):
        raise ValueError("Incomplete package")
    if any(dist.iterdir()):
        raise ValueError("Release directory must be empty")
    archive = dist / f"chemlab-windows-x86_64-{version}.zip"
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for path in sorted(stage.rglob("*")):
            if path.is_symlink():
                raise ValueError(f"Unexpected symlink: {path.name}")
            if path.is_file():
                relative = path.relative_to(stage).as_posix()
                # Canonical ordering/timestamp; build.json binds exact source revision.
                item = zipfile.ZipInfo(relative, (1980, 1, 1, 0, 0, 0))
                item.compress_type = zipfile.ZIP_DEFLATED
                with path.open("rb") as source, z.open(item, "w", force_zip64=True) as target:
                    import shutil
                    shutil.copyfileobj(source, target)
    with zipfile.ZipFile(archive) as z:
        if z.testzip() is not None or not set(required).issubset(z.namelist()):
            raise ValueError("Archive verification failed")
    with archive.open("rb") as source:
        checksum = hashlib.file_digest(source, "sha256").hexdigest()
    (dist / "SHA256SUMS").write_text(f"{checksum}  {archive.name}\n", encoding="ascii")
    print(f"Verified {archive.name}: {checksum}")

if __name__ == "__main__":
    pack(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])

