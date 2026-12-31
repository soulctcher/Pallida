# SPDX-License-Identifier: MPL-2.0
"""Build inside the package toolchain, using only checksummed distfiles."""

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import shutil
import subprocess

import brand
from package import app_notices
from registry import STAMP, module
import runtime
from runtime import BUILD, CACHE


def compile_app():
    os.environ.update(
        GOTOOLCHAIN="local",
        GOWORK="off",
        GOFLAGS="-mod=readonly -modcacherw",
        GOPROXY=(BUILD / "proxy").as_uri(),
        GOMODCACHE=str(BUILD / "modules"),
        GOSUMDB="off",
        CGO_ENABLED="0",
        GOOS="linux",
        GOARCH="arm64",
    )
    name, version = module()
    target = BUILD / "proxy" / name / "@v"
    target.mkdir(parents=True, exist_ok=True)
    for suffix in ("mod", "info", "zip"):
        shutil.copyfile(
            CACHE / (version + "." + suffix), target / (version + "." + suffix)
        )
    before = Path("go.sum").read_bytes()
    subprocess.run(["go", "mod", "download"], check=True)
    subprocess.run(["go", "mod", "verify"], check=True)
    subprocess.run(["./scripts/build.sh", "arm64"], check=True)
    if Path("go.sum").read_bytes() != before:
        raise ValueError("Dependencies missing from go.sum")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version")
    parser.add_argument("engine")
    parser.add_argument("snapshot")
    args = parser.parse_args()
    runtime.SNAPSHOT = datetime.strptime(args.snapshot, STAMP).replace(
        tzinfo=timezone.utc
    )
    (CACHE / "engine.tar.xz").rename(CACHE / f"firefox-{args.engine}.tar.xz")
    compile_app()
    runtime.build(args.engine)
    brand.main()
    subprocess.run(["python3", "scripts/check-libs.py"], check=True)
    metadata = json.loads((BUILD / "runtime/versions.json").read_text())
    metadata["pallida"] = args.version
    for path, data in app_notices(metadata).items():
        dest = BUILD / "arm64/Pallida/licenses/notices" / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)


if __name__ == "__main__":
    main()
