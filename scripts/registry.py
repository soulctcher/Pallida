# SPDX-License-Identifier: MPL-2.0
"""Pin an upstream source checkout and all third-party inputs for a package build."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
from tempfile import TemporaryDirectory

from package import DIST, ROOT, app_version, digest
from runtime import BUILD, CACHE, DEBIAN, fetch

DISTFILES = BUILD / "distfiles"
STAMP = "%Y%m%dT%H%M%SZ"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def checkout(local):
    # A rehearsal uses only the Git index. Its URL cannot be used in a release.
    if local:
        revision = git("write-tree")
        url = f"https://example.invalid/Pallida/{revision}"
        source = CACHE / "local.tar.gz"
        git(
            "archive", "--prefix=Pallida-" + revision + "/", "-o", str(source), revision
        )
    else:
        git("diff", "--quiet", "HEAD", "--")
        revision = git("rev-parse", "HEAD")
        url = f"https://codeload.github.com/soulctcher/Pallida/tar.gz/{revision}"
        source = fetch(url, "checkout.tar.gz")
    # Check the downloaded source against the local revision before using
    # scripts from it. Refuse missing files, links, mode changes and extras.
    expected = set(git("ls-files").splitlines())
    prefix = f"Pallida-{revision}/"
    with tarfile.open(source) as tar:
        for item in tar:
            if item.isdir():
                continue
            name = item.name.removeprefix(prefix)
            if (
                not item.name.startswith(prefix)
                or name not in expected
                or not item.isfile()
            ):
                raise ValueError(f"Unexpected source file {item.name}")
            path = ROOT / name
            if (item.mode ^ path.stat().st_mode) & 0o111 or tar.extractfile(
                item
            ).read() != path.read_bytes():
                raise ValueError(f"Source archive differs from checkout at {name}")
            expected.remove(name)
    if expected:
        raise ValueError(f"Source archive missing {sorted(expected)}")
    return revision, source, url


def module():
    # This is the complete non-standard Go dependency graph. Fail closed
    # if a new module needs pinning or the version syntax changes.
    spec = json.loads(subprocess.check_output(["go", "mod", "edit", "-json"], cwd=ROOT))
    (dep,) = spec["Require"]
    name, version = dep["Path"], dep["Version"]
    if name != "github.com/gorilla/websocket" or not re.fullmatch(
        r"v\d+\.\d+\.\d+", version
    ):
        raise ValueError("Review new Go dependencies before packaging")
    return name, version


def inputs(metadata, snapshot, local=False):
    version = metadata["engine"]
    base = f"https://archive.mozilla.org/pub/firefox/releases/{version}/"
    yield "mozilla.asc", base + "KEY"
    for part in ("SHA512SUMS", "SHA512SUMS.asc"):
        yield part, base + part
    engine = f"firefox-{version}.tar.xz"
    yield engine, base + "linux-aarch64/en-US/" + engine
    for archive, suite, key, _ in DEBIAN:
        base = (
            f"https://snapshot.debian.org/archive/{archive}/{snapshot}/dists/{suite}/"
        )
        yield key + ".asc", f"https://ftp-master.debian.org/keys/{key}.asc"
        yield suite + ".asc", base + "InRelease"
        yield suite + ".xz", base + "main/binary-arm64/Packages.xz"
        yield suite + "-source.xz", base + "main/source/Sources.xz"
    for name, (url, _, _) in sorted(metadata["packages"].items()):
        path = re.fullmatch(
            r"https://deb\.debian\.org/(debian(?:-security)?)/(pool/.+)", url
        )
        if not path:
            raise ValueError(f"Unexpected Debian URL for {name}")
        yield name + ".deb", f"https://snapshot.debian.org/archive/{path[1]}/{snapshot}/{path[2]}"
    name, version = module()
    for suffix in ("mod", "info", "zip"):
        filename = version + "." + suffix
        url = f"https://proxy.golang.org/{name}/@v/{filename}"
        if not local or not (CACHE / filename).is_file():
            fetch(url, filename)
        yield filename, url


def install_distfiles(staged):
    if DISTFILES.exists():
        shutil.rmtree(DISTFILES)
    staged.rename(DISTFILES)


def generate(local=False):
    metadata = json.loads((DIST / "versions.json").read_text())
    version = app_version()
    if metadata["pallida"] != version:
        raise ValueError("Rebuild the AppLoad ZIP for this version first")
    # Use the time of the signed index downloads, not the recipe generation time.
    observed = max(
        (CACHE / (suite + ".asc")).stat().st_mtime for _, suite, *_ in DEBIAN
    )
    snapshot = datetime.fromtimestamp(observed, timezone.utc).strftime(STAMP)
    revision, source, url = checkout(local)
    rows = [(source, url, "source.tar.gz")]
    for name, url in inputs(metadata, snapshot, local):
        label = "engine.tar.xz" if name.startswith("firefox-") else name
        # Defer unpacking the unmodified engine, modules and libraries to
        # the offline builder, which checks signed metadata before extraction.
        rows.append((CACHE / name, url, label + ".input"))
    sources, sums = [], []
    with TemporaryDirectory(dir=BUILD) as work:
        staged = Path(work) / "distfiles"
        staged.mkdir()
        for path, url, label in rows:
            if not re.fullmatch(r"https://[A-Za-z0-9._+%@~/-]+", url):
                raise ValueError(f"Unexpected URL {url}")
            if not re.fullmatch(r"[a-zA-Z0-9._+-]+", label):
                raise ValueError(f"Unexpected cache name {label}")
            checksum = digest(path, "sha512")
            filename = f"pallida-{checksum[:16]}-{label}"
            sources.append(f"{filename}::{url}")
            sums.extend((checksum, filename))
            shutil.copyfile(path, staged / filename)
        install_distfiles(staged)
    template = (ROOT / "packaging/VELBUILD.in").read_text()
    recipe = (
        # apk orders X.Y.Z_beta1 before X.Y.Z. Keep the original tag for
        # the catalog URLs, the app and its source notices.
        template.replace("@PKGVER@", version.replace("-beta.", "_beta"))
        .replace("@VERSION@", version)
        .replace("@REVISION@", revision)
        .replace("@ENGINE@", metadata["engine"])
        .replace("@SNAPSHOT@", snapshot)
        .replace("@INPUTS@", "\n".join(sources))
        .replace("@SUMS@", "\n".join(sums))
    )
    (DIST / "VELBUILD").write_text(recipe)
    print(f"Pinned {len(sources)} inputs for engine {metadata['engine']} at {snapshot}")


def verify_downloads():
    """Check public availability and digests independently of the local cache."""
    recipe = (DIST / "VELBUILD").read_text()
    urls = re.findall(
        r"^(pallida-[0-9a-f]{16}-[a-zA-Z0-9._+-]+)::(https://\S+)$", recipe, re.M
    )
    sums = re.search(r"^sha512sums='([^']+)'$", recipe, re.M)[1].splitlines()
    if (
        not urls
        or [name for name, _ in urls] != sums[1::2]
        or len(set(sums[1::2])) != len(urls)
        or any(not re.fullmatch(r"[a-f0-9]{128}", digest) for digest in sums[::2])
    ):
        raise ValueError("Incomplete checksum list")
    if "example.invalid/" in recipe:
        raise ValueError("Generate a recipe for a public commit first")

    BUILD.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=BUILD) as tmp:
        staged = Path(tmp) / "distfiles"
        staged.mkdir()

        def check(pair):
            (name, url), expected = pair
            fetch(url, staged / name, expected)

        with ThreadPoolExecutor(4) as pool:
            list(pool.map(check, zip(urls, sums[::2], strict=True)))
        install_distfiles(staged)
    print(f"Verified all {len(urls)} public source downloads")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group()
    action.add_argument(
        "--local", action="store_true", help="Rehearse with staged source only"
    )
    action.add_argument(
        "--verify", action="store_true", help="Re-download all pinned files"
    )
    args = parser.parse_args()
    if args.verify:
        verify_downloads()
    else:
        generate(args.local)
