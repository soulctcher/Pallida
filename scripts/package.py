# SPDX-License-Identifier: MPL-2.0
"""One AppLoad tree for manual placement, Vellum and the SSH installer."""

from gzip import GzipFile
from hashlib import file_digest
from io import BytesIO
import json
from pathlib import Path
import re
import shutil
import tarfile
from zipfile import ZIP_DEFLATED, ZipFile

from notices import notices

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
RUNTIME = BUILD / "runtime"
DIST = ROOT / "dist"
PAYLOAD = DIST / "Pallida-AppLoad-arm64.tar.gz"


def digest(path, algorithm="sha256"):
    with path.open("rb") as file:
        return file_digest(file, algorithm).hexdigest()


def normalize(info):
    if not (info.isfile() or info.isdir() or info.issym() or info.islnk()):
        raise ValueError(f"Unexpected special file: {info.name}")
    info.uname = info.gname = ""
    info.uid = info.gid = info.mtime = 0
    if not info.issym():
        info.mode = 0o755 if info.isdir() or info.mode & 0o111 else 0o644
    return info


def archive_app(copies):
    app = BUILD / "arm64/Pallida"
    for name in ("profile", "tmp", "var/tmp", "run", "dev", "sys", "proc"):
        directory = RUNTIME / name
        if directory.is_symlink() or not directory.is_dir() or any(directory.iterdir()):
            raise ValueError(f"Expected empty mount point runtime/{name}")
    for path in RUNTIME.rglob("*"):
        if path.is_symlink() and (
            path.readlink().is_absolute()
            or not path.resolve(strict=True).is_relative_to(RUNTIME)
        ):
            raise ValueError(f"External runtime link: {path}")
    pending = PAYLOAD.with_suffix(".tmp")
    with (
        pending.open("wb") as output,
        GzipFile(
            filename="", fileobj=output, mode="wb", mtime=0, compresslevel=6
        ) as compressed,
        tarfile.open(fileobj=compressed, mode="w", format=tarfile.GNU_FORMAT) as tar,
    ):
        # Do not include stale outputs, profiles or unrelated files from the build tree.
        tar.add(app, "Pallida", recursive=False, filter=normalize)
        for name in ("backend", "licenses", "licenses/go"):
            tar.add(app / name, f"Pallida/{name}", recursive=False, filter=normalize)
        for name in (
            "manifest.json",
            "resources.rcc",
            "icon.png",
            "backend/entry",
            "LICENSE",
            "THIRD_PARTY_LICENSE",
            "licenses/go/LICENSE",
            "licenses/go/PATENTS",
        ):
            path = app / name
            if path.is_symlink() or not path.is_file() or not path.stat().st_size:
                raise ValueError(f"Missing or linked AppLoad file: {name}")
            tar.add(path, f"Pallida/{name}", filter=normalize)
        for path, data in sorted(copies.items()):
            info = tarfile.TarInfo(f"Pallida/licenses/notices/{path}")
            info.size = len(data)
            tar.addfile(info, BytesIO(data))
        tar.add(RUNTIME, "Pallida/runtime", filter=normalize)
    pending.replace(PAYLOAD)


def main():
    DIST.mkdir(exist_ok=True)
    version = re.search(
        r'^const appVersion = "([0-9]+\.[0-9]+\.[0-9]+)"$',
        (ROOT / "backend/native.go").read_text(),
        re.M,
    )[1]
    metadata = json.loads((RUNTIME / "versions.json").read_text())
    metadata["pallida"] = version
    (DIST / "versions.json").write_text(
        json.dumps(metadata, indent=2, sort_keys=True) + "\n"
    )
    copies = notices(BUILD, version)
    archive_app(copies)
    shutil.copy2(ROOT / "scripts/install.sh", DIST)
    inputs = [PAYLOAD, DIST / "install.sh", DIST / "versions.json"]
    (DIST / "SHA256SUMS").write_text(
        "".join(f"{digest(f)}  {f.name}\n" for f in inputs)
    )
    pending = DIST / "Pallida-install.zip.tmp"
    with ZipFile(pending, "w") as archive:
        for path, data in sorted(copies.items()):
            archive.writestr(f"LICENSES/{path}", data, compress_type=ZIP_DEFLATED)
        for path in [*inputs, DIST / "SHA256SUMS"]:
            archive.write(path, path.name)
        archive.write(ROOT / "docs/install.md", "INSTALL.md")
    pending.replace(DIST / "Pallida-install.zip")
    template = (ROOT / "packaging/VELBUILD.in").read_text()
    (DIST / "VELBUILD").write_text(
        template.replace("@VERSION@", version).replace(
            "@SHA512@", digest(PAYLOAD, "sha512")
        )
    )
    print(
        f"Packaged Pallida {version} with {len(copies)-1} notices and a pinned Vellum recipe"
    )


if __name__ == "__main__":
    main()
