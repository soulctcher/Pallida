# SPDX-License-Identifier: MPL-2.0
"""Collect corresponding upstream sources for one verified Pallida build."""

from concurrent.futures import ThreadPoolExecutor
import json
import lzma
from pathlib import Path
import re
import tarfile

from runtime import (
    BUILD,
    CACHE,
    DEBIAN,
    DOCUMENTATION,
    MOZ_KEY,
    MOZ_SIGNER,
    PACKAGES,
    fetch,
    verified_index,
    verify,
)

DIST = BUILD.parent / "dist"


def fields(section):
    return dict(
        re.findall(
            r"^(Package|Source|Version|Directory|SHA256|Filename): (.+)$", section, re.M
        )
    )


def debian_files(packages):
    remaining = set(PACKAGES) | DOCUMENTATION.keys()
    if remaining != set(packages):
        raise ValueError("Unexpected set of Debian inputs")
    for archive, suite, key, primary in DEBIAN:
        verify(CACHE / (key + ".asc"), primary, CACHE / (suite + ".asc"))
        server = f"https://deb.debian.org/{archive}/"
        binary = verified_index(server, suite, "main/binary-arm64/Packages.xz")
        needed = {}
        for section in lzma.decompress(binary.read_bytes()).decode().split("\n\n"):
            name = section.partition("\n")[0].removeprefix("Package: ")
            if name not in remaining:
                continue
            p = fields(section)
            if packages[name] != [server + p["Filename"], p["SHA256"], p["Version"]]:
                continue
            # Source: name (version) takes precedence for binary-only rebuilds.
            source = p.get("Source", name).split()
            version = source[1].strip("()") if len(source) == 2 else p["Version"]
            needed.setdefault((source[0], version), []).append(name)
            remaining.remove(name)
        if not needed:
            continue
        index = verified_index(server, suite, "main/source/Sources.xz", "-source")
        for section in lzma.decompress(index.read_bytes()).decode().split("\n\n"):
            if not section:
                continue
            p = fields(section)
            pair = (p["Package"], p["Version"])
            if pair not in needed:
                continue
            names = sorted(needed.pop(pair))
            files = re.findall(r"^ ([a-f0-9]{64}) +\d+ +(\S+)$", section, re.M)
            if not any(f.endswith(".dsc") for _, f in files) or len(files) < 2:
                raise ValueError(f"Incomplete source package {pair}")
            for digest, filename in files:
                yield {
                    "file": f"debian/{p['Package']}/{filename}",
                    "url": server + p["Directory"] + "/" + filename,
                    "sha256": digest,
                    "version": pair[1],
                    "inputs": names,
                }
        if needed:
            raise ValueError(f"Missing source packages: {needed}")
    if remaining:
        raise ValueError(f"Unmatched binaries: {remaining}")


def browser_source(versions):
    sums = CACHE / "SHA512SUMS"
    verify(CACHE / "mozilla.asc", MOZ_KEY, CACHE / "SHA512SUMS.asc", sums)
    hashes = {
        name: digest
        for digest, name in (
            line.split(maxsplit=1)
            for line in sums.read_text().splitlines()
            if line.strip()
        )
    }
    version = versions["engine"]
    if hashes[f"linux-aarch64/en-US/firefox-{version}.tar.xz"] != versions["sha512"]:
        raise ValueError("Browser binary does not match the signed source release")
    filename = f"source/firefox-{version}.source.tar.xz"
    return {
        "file": "browser/" + Path(filename).name,
        "url": f"https://archive.mozilla.org/pub/firefox/releases/{version}/"
        + filename,
        "sha512": hashes[filename],
        "version": version,
    }


def download(item):
    name = Path(item["file"])
    if name.is_absolute() or ".." in name.parts:
        raise ValueError("Unexpected source path")
    (CACHE / "sources" / name.parent).mkdir(parents=True, exist_ok=True)
    return fetch(
        item["url"], "sources/" + str(name), item.get("sha256") or item["sha512"]
    )


def source_files(versions):
    files = [browser_source(versions), *debian_files(versions["packages"])]
    if len(set(f["file"] for f in files)) != len(files):
        raise ValueError("Duplicate source paths")
    return files


def main():
    versions = json.loads((BUILD / "runtime/versions.json").read_text())
    files = source_files(versions)
    print(f"Verifying {len(files)} upstream source files", flush=True)
    DIST.mkdir(exist_ok=True)
    pending = DIST / "Pallida-sources.tar.tmp"
    with ThreadPoolExecutor(5) as pool, tarfile.open(pending, "w") as tar:
        for item, path in zip(files, pool.map(download, files)):
            info = tarfile.TarInfo("sources/" + item["file"])
            info.size = path.stat().st_size
            with path.open("rb") as src:
                tar.addfile(info, src)
        manifest = DIST / "sources.json"
        manifest.write_text(json.dumps(files, indent=2, sort_keys=True) + "\n")
        info = tarfile.TarInfo("sources/sources.json")
        info.size = manifest.stat().st_size
        with manifest.open("rb") as src:
            tar.addfile(info, src)
    pending.replace(DIST / "Pallida-sources.tar")
    print("Prepared browser sources and complete Debian source packages")


if __name__ == "__main__":
    main()
