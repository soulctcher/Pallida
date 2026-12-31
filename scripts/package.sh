#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh arm64
./scripts/firefox-config.sh runtime
python3 scripts/brand.py
python3 scripts/check-libs.py
mkdir -p dist
cp scripts/install.sh dist/
python3 - <<'PY'
from pathlib import Path
import json, re
metadata = json.loads(Path("build/runtime/versions.json").read_text())
version = re.search(r'^const appVersion = "([0-9]+\.[0-9]+\.[0-9]+)"$', Path("backend/native.go").read_text(), re.M)
metadata["pallida"] = version[1]
Path("dist/versions.json").write_text(json.dumps(metadata, indent=2, sort_keys=True) + "\n")
PY
# Only the empty mount point belongs in the archive.
if [[ ! -d build/runtime/profile || -L build/runtime/profile || -n $(find build/runtime/profile -mindepth 1 -print -quit) ]]; then
    echo "Expected an empty runtime/profile. Rebuild the runtime before packaging." >&2
    exit 1
fi
tar --owner=0 --group=0 -C build/arm64 -cf - Pallida -C .. runtime | gzip -6 > dist/Pallida.tar.gz
cd dist
sha256sum Pallida.tar.gz install.sh versions.json > SHA256SUMS
sha512sum Pallida.tar.gz > Pallida.tar.gz.sha512
PYTHONPATH=../scripts python3 - <<'PY'
from pathlib import Path
from zipfile import ZipFile
from notices import add_notices

# Keep the already compressed payload intact. Also retain separate assets
# for scripted installs and package managers.
pending = Path("Pallida-install.zip.tmp")
with ZipFile(pending, "w") as archive:
    add_notices(archive, Path("../build"))
    for name in ("install.sh", "Pallida.tar.gz", "versions.json", "SHA256SUMS"):
        archive.write(name)
    archive.write("../docs/install.md", "INSTALL.md")
pending.replace("Pallida-install.zip")
PY
