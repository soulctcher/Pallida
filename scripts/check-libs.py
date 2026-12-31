# SPDX-License-Identifier: MPL-2.0
"""Check transitive ELF dependencies without executing target binaries."""

from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1] / "build/runtime"
search = [root / "pallida", root / "usr/lib/aarch64-linux-gnu"]
pending = [
    root / "pallida" / f
    for f in ("pallida", "pallida-bin", "libxul.so", "libmozgtk.so", "libmozwayland.so")
]
seen = set()
while pending:
    path = pending.pop()
    if path in seen:
        continue
    seen.add(path)
    info = subprocess.check_output(["readelf", "-d", path], text=True)
    for name in re.findall(r"NEEDED.*?\[(.*?)\]", info):
        for directory in search:
            if (directory / name).is_file():
                pending.append(directory / name)
                break
        else:
            raise SystemExit(f"Missing {name} for {path.name}")
print(f"Checked {len(seen)} ARM64 ELF files")
