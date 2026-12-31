# SPDX-License-Identifier: MPL-2.0
"""Refresh Pallida raster assets after reviewing the upstream media inventory."""

from hashlib import file_digest, sha256
import json
from pathlib import Path
import subprocess
import tarfile

from brand import ARTWORK, ROOT, artwork_key, dimensions, raster, select
from omni import open_optimized


def images(archive):
    for bundle in ("omni.ja", "browser/omni.ja"):
        jar, _, _ = open_optimized(archive.extractfile("firefox/" + bundle).read())
        with jar:
            for path in jar.namelist():
                if Path(path).suffix in (".png", ".gif", ".webp", ".ico"):
                    if role := select(path):
                        yield role, path, jar.read(path)
    for path in archive.getnames():
        if path == "firefox/icons/updater.png":
            yield "update", path, archive.extractfile(path).read()
        elif path.startswith(
            "firefox/browser/chrome/icons/default/default"
        ) and path.endswith(".png"):
            yield "fox", path, archive.extractfile(path).read()


def main():
    build = ROOT / "build"
    metadata = json.loads((build / "runtime/versions.json").read_text())
    source = build / "cache" / f"firefox-{metadata['engine']}.tar.xz"
    with source.open("rb") as f:
        if file_digest(f, "sha512").hexdigest() != metadata["sha512"]:
            raise ValueError("Run scripts/runtime.py to verify this engine first")
    ARTWORK.mkdir(exist_ok=True)
    index = {}
    with tarfile.open(source) as archive:
        for role, path, old in images(archive):
            suffix = Path(path).suffix
            width, height = dimensions(path, old)
            name = f"{role}-{width}x{height}{suffix}"
            (ARTWORK / name).write_bytes(raster(role, suffix, width, height))
            index[artwork_key(role, suffix, old)] = name
    (ARTWORK / "icon.png").write_bytes(
        subprocess.check_output(
            ["rsvg-convert", "-w", "256", "-h", "256", ROOT / "ui/fox.svg"]
        )
    )
    sources = {
        name: sha256((ROOT / "ui" / name).read_bytes()).hexdigest()
        for name in ("fox.svg", "runtime-icons.svg")
    }
    (ARTWORK / "index.json").write_text(
        json.dumps(dict(sources=sources, images=index), sort_keys=True, indent=2) + "\n"
    )
    for path in ARTWORK.iterdir():
        if path.name not in {*index.values(), "icon.png", "index.json"}:
            print("Review unused artwork:", path)


if __name__ == "__main__":
    main()
