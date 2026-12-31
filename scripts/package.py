# SPDX-License-Identifier: MPL-2.0
"""Prepare the AppLoad downloads and the two offline Vellum build inputs."""

from contextlib import contextmanager
from gzip import GzipFile
from hashlib import file_digest
from io import BytesIO
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tarfile
from tempfile import TemporaryDirectory
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

from notices import notices
from sources import source_files

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
RUNTIME = BUILD / "runtime"
DIST = ROOT / "dist"
PAYLOAD = DIST / "Pallida-AppLoad-arm64.tar.gz"
APP_ZIP = DIST / "Pallida-AppLoad.zip"
SOURCE = DIST / "Pallida-app-source.tar.gz"
ENGINE = DIST / "Pallida-runtime-arm64.tar.gz"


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


@contextmanager
def archive(path):
    pending = path.with_suffix(".tmp")
    with (
        pending.open("wb") as output,
        GzipFile(
            filename="", fileobj=output, mode="wb", mtime=0, compresslevel=6
        ) as compressed,
        tarfile.open(fileobj=compressed, mode="w", format=tarfile.GNU_FORMAT) as tar,
    ):
        yield tar
    pending.replace(path)


def add_notices(tar, prefix, copies):
    for path, data in sorted(copies.items()):
        info = tarfile.TarInfo(f"{prefix}/notices/{path}")
        info.size = len(data)
        tar.addfile(info, BytesIO(data))


def archive_app(copies):
    app = BUILD / "arm64/Pallida"
    for name in (
        "profile",
        "tmp",
        "var/tmp",
        "run",
        "dev",
        "sys",
        "proc",
        "usr/share/firmware-fonts",
    ):
        directory = RUNTIME / name
        if directory.is_symlink() or not directory.is_dir() or any(directory.iterdir()):
            raise ValueError(f"Expected empty mount point runtime/{name}")
    for path in RUNTIME.rglob("*"):
        if path.is_symlink() and (
            path.readlink().is_absolute()
            or not path.resolve(strict=True).is_relative_to(RUNTIME)
        ):
            raise ValueError(f"External runtime link: {path}")
    with archive(PAYLOAD) as tar:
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
        add_notices(tar, "Pallida/licenses", copies)
        tar.add(RUNTIME, "Pallida/runtime", filter=normalize)


def appload_zip():
    """Convert the checked installer payload to a single, unpacked AppLoad tree."""
    pending = APP_ZIP.with_suffix(".zip.tmp")
    with tarfile.open(PAYLOAD, "r:gz") as tar, ZipFile(pending, "w") as archive:
        for item in tar:
            # Store the Unix file type and mode for Info-ZIP and the tablet's
            # BusyBox unzip. Empty runtime mount points must survive extraction.
            info = ZipInfo(item.name + ("/" if item.isdir() else ""))
            info.create_system = 3
            if item.isdir():
                info.external_attr = ((stat.S_IFDIR | item.mode) << 16) | 0x10
                archive.writestr(info, b"")
            elif item.issym():
                info.external_attr = (stat.S_IFLNK | 0o777) << 16
                archive.writestr(info, item.linkname.encode())
            elif item.isfile():
                info.external_attr = (stat.S_IFREG | item.mode) << 16
                info.compress_type = ZIP_DEFLATED
                info.file_size = item.size
                with tar.extractfile(item) as src, archive.open(info, "w") as dest:
                    shutil.copyfileobj(src, dest, length=1024 * 1024)
            else:
                raise ValueError(f"Unsupported AppLoad ZIP entry: {item.name}")
    pending.replace(APP_ZIP)


def archive_runtime(copies):
    # The Vellum build installs these files from the matching application source.
    generated = {
        "pallida-runtime/runtime/pallida/pallida.cfg",
        "pallida-runtime/runtime/pallida/defaults/pref/pallida.js",
        "pallida-runtime/runtime/pallida/distribution/policies.json",
    }

    def runtime_file(info):
        if info.name in generated:
            generated.remove(info.name)
            return None
        return normalize(info)

    with archive(ENGINE) as tar:
        tar.add(RUNTIME, "pallida-runtime/runtime", filter=runtime_file)
        if generated:
            raise ValueError(f"Missing generated configuration: {sorted(generated)}")
        add_notices(tar, "pallida-runtime", copies)


def archive_source(version):
    # Use the compiler's target-specific input list. Never copy the checkout,
    # local browser profiles or previously built executables into the bundle.
    env = dict(
        os.environ,
        GOOS="linux",
        GOARCH="arm64",
        CGO_ENABLED="0",
        GOCACHE=str(BUILD / "go-cache"),
    )
    package = json.loads(
        subprocess.check_output(["go", "list", "-json", "./backend"], cwd=ROOT, env=env)
    )
    resources = ElementTree.parse(BUILD / "resources.qrc")
    names = [
        "go.mod",
        "go.sum",
        "LICENSE",
        "THIRD_PARTY_LICENSE",
        "licenses/go/LICENSE",
        "licenses/go/PATENTS",
        "manifest.json",
        "scripts/build.sh",
        "scripts/configure.sh",
        "scripts/identity.py",
        "browser/pallida.cfg",
        "browser/pallida.js",
        "browser/bookmarks.js",
        "browser/page-tools.js",
        "browser/policies.json",
        *(node.attrib["alias"] for node in resources.iter("file")),
        *(f"backend/{name}" for name in package["GoFiles"] + package["EmbedFiles"]),
    ]
    with TemporaryDirectory(dir=BUILD) as tmp:
        tree = Path(tmp) / f"pallida-{version}"
        for name in names:
            path = ROOT / name
            if (
                not path.is_file()
                or path.resolve() != path
                or ".." in path.parts
                or not path.is_relative_to(ROOT)
            ):
                raise ValueError(f"Invalid source input: {name}")
            (tree / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(path, tree / name)
        shutil.copy(BUILD / "arm64/Pallida/icon.png", tree)
        for action in ("verify", "vendor"):
            subprocess.run(["go", "mod", action], cwd=tree, env=env, check=True)
        with archive(SOURCE) as tar:
            tar.add(tree, tree.name, filter=normalize)


def release_notes(version):
    changelog = (ROOT / "CHANGELOG.md").read_text()
    sections = re.split(r"^## (.+)$", changelog, flags=re.M)
    if (
        sections[1:2] != [version]
        or sections[1::2].count(version) != 1
        or not sections[2].strip()
    ):
        raise ValueError(f"Expected a single leading changelog entry for {version}")
    template = (ROOT / "packaging/release.md").read_text()
    return template.replace("@TAG@", f"v{version}").replace(
        "@CHANGES@", sections[2].strip()
    )


def main():
    DIST.mkdir(exist_ok=True)
    version = re.search(
        r'^const appVersion = "([0-9]+\.[0-9]+\.[0-9]+)"$',
        (ROOT / "backend/native.go").read_text(),
        re.M,
    )[1]
    notes = release_notes(version)
    metadata = json.loads((RUNTIME / "versions.json").read_text())
    notes = notes.replace("@ENGINE@", metadata["engine"])
    metadata["pallida"] = version
    (DIST / "versions.json").write_text(
        json.dumps(metadata, indent=2, sort_keys=True) + "\n"
    )
    copies = notices(BUILD, version)
    # Keep verified upstream source locations available inside the one download.
    copies["sources.json"] = (
        json.dumps(source_files(metadata), indent=2, sort_keys=True) + "\n"
    ).encode()
    archive_source(version)
    archive_app(copies)
    appload_zip()
    archive_runtime(copies)
    shutil.copy2(ROOT / "scripts/install.sh", DIST)
    inputs = [PAYLOAD, DIST / "install.sh", DIST / "versions.json"]
    (DIST / "SHA256SUMS").write_text(
        "".join(f"{digest(f)}  {f.name}\n" for f in inputs)
    )
    pending = DIST / "Pallida-Linux-installer.zip.tmp"
    with ZipFile(pending, "w") as archive:
        for path, data in sorted(copies.items()):
            archive.writestr(f"LICENSES/{path}", data, compress_type=ZIP_DEFLATED)
        for path in [*inputs, DIST / "SHA256SUMS"]:
            archive.write(path, path.name)
        archive.write(ROOT / "docs/install.md", "INSTALL.md")
    pending.replace(DIST / "Pallida-Linux-installer.zip")
    template = (ROOT / "packaging/VELBUILD.in").read_text()
    (DIST / "VELBUILD").write_text(
        template.replace("@VERSION@", version)
        .replace("@SOURCE_SHA512@", digest(SOURCE, "sha512"))
        .replace("@RUNTIME_SHA512@", digest(ENGINE, "sha512"))
    )
    (DIST / "RELEASE.md").write_text(notes.replace("@APP_SHA256@", digest(APP_ZIP)))
    print(
        f"Packaged Pallida {version} with {len(copies)-1} notices and a pinned Vellum recipe"
    )


if __name__ == "__main__":
    main()
