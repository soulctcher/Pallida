# SPDX-License-Identifier: MPL-2.0
"""Verify packaged resources against the matching upstream archive and review record."""

from collections import defaultdict
from configparser import ConfigParser
from hashlib import file_digest, sha256
import json
from pathlib import Path
import re
import stat
import tarfile
from zipfile import ZipFile

from brand import ROOT, OMIT, EXTENSIONS, render, select
from display import INDEPENDENT
from omni import open_optimized

BUILD = ROOT / "build"
DIST = ROOT / "dist"
PAYLOAD = DIST / "Pallida-AppLoad-arm64.tar.gz"
REVIEW = ROOT / "packaging/resource-review.json"
MEDIA = EXTENSIONS | {
    ".jpg",
    ".jpeg",
    ".avif",
    ".bmp",
    ".webm",
    ".mp4",
    ".wav",
    ".apng",
    ".ogg",
}
EMBEDDED = re.compile(
    rb"data:(?:image|video)/|<svg\b|%3[cC]svg\b|iVBORw0KGgo|/9j/4A", re.I
)
MARK = re.compile(
    rb"\b(?:firefox|mozilla|paperfox)\b|-vendor-short-name|non[- ]?profit|backed by",
    re.I,
)
CREDIT = b"With thanks to Mozilla and its contributors for the open source browser technology behind Pallida."
OWNERSHIP = b"Mozilla and Firefox are trademarks of Mozilla.org in the U.S. and other countries."
BUNDLES = ("omni.ja", "browser/omni.ja")
SIGNED = {
    f"firefox{suffix}": f"pallida{suffix}"
    for suffix in ("", "-bin", ".sig", "-bin.sig")
}
SIGNED.update({"libxul.so": "libxul.so", "libxul.so.sig": "libxul.so.sig"})


def is_media(name, data):
    return (
        Path(name).suffix.lower() in MEDIA
        or ("/search-config-icons/" in name and not name.endswith(".json"))
        or data.startswith(
            (b"\x89PNG\r\n", b"GIF8", b"\xff\xd8\xff", b"RIFF", b"\0\0\1\0")
        )
        or data.lstrip().startswith(b"<svg ")
    )


def digest(data):
    return sha256(data).hexdigest()


def file_hash(path, kind="sha256"):
    with path.open("rb") as f:
        return file_digest(f, kind).hexdigest()


def check_copy(name, data):
    if name in ("resources.rcc", "README.md", "catalog.md"):
        last = -1
        for phrase in (
            CREDIT,
            INDEPENDENT.encode(),
            OWNERSHIP,
            b"Pallida by Erik Winblad.",
            b"Development assistance from Codex and GPT-6.3 Astra.",
        ):
            if data.count(phrase) != 1 or data.index(phrase) <= last:
                raise ValueError(
                    f"Missing, repeated or misplaced attribution in {name}"
                )
            last = data.index(phrase)
        data = data.replace(OWNERSHIP, b"")
    if name in ("install.sh", "VELBUILD", "INSTALL.md"):
        # Retain legacy filenames, service IDs and migration guards only.
        data = re.sub(
            rb"(?<=[/.])(?:PaperFox|paperfox|firefox)\b|paperfox-browser\.service",
            b"",
            data,
        )
    if re.search(rb"firefox|paperfox", data, re.I):
        raise ValueError(f"Review product wording in {name}")


def check_appload_zip():
    """Verify every file, empty directory and link against the installer tree."""
    path = DIST / "Pallida-AppLoad.zip"
    with ZipFile(path) as archive, tarfile.open(PAYLOAD, "r:gz") as tar:
        names = set(archive.namelist())
        if len(names) != len(archive.infolist()):
            raise ValueError("Duplicate AppLoad ZIP path")
        # A firmware directory mounted during testing must never be bundled.
        fonts = {
            n
            for n in names
            if n.lower().endswith((".ttf", ".ttc", ".otf", ".otc", ".woff", ".woff2"))
        }
        expected = {
            f"Pallida/runtime/usr/share/fonts/truetype/dejavu/DejaVu{family}{style}.ttf"
            for family in ("Sans", "Serif")
            for style in ("", "-Bold")
        }
        expected.add("Pallida/runtime/pallida/fonts/TwemojiMozilla.ttf")
        if fonts != expected:
            raise ValueError(
                f"Review changed fonts and their licenses: {sorted(fonts ^ expected)}"
            )
        for item in tar:
            name = item.name + ("/" if item.isdir() else "")
            if (
                name not in names
                or not name.startswith("Pallida/")
                or ".." in Path(name).parts
            ):
                raise ValueError(f"Missing or unsafe AppLoad ZIP entry: {name}")
            names.remove(name)
            info = archive.getinfo(name)
            mode = info.external_attr >> 16
            if info.create_system != 3 or stat.S_IMODE(mode) != item.mode:
                raise ValueError(f"Wrong Unix permissions in AppLoad ZIP: {name}")
            if item.issym():
                same = (
                    stat.S_ISLNK(mode) and archive.read(name) == item.linkname.encode()
                )
            elif item.isdir():
                same = stat.S_ISDIR(mode) and info.file_size == 0
            elif item.isfile() and stat.S_ISREG(mode):
                with archive.open(info) as zipped, tar.extractfile(item) as original:
                    same = (
                        file_digest(zipped, "sha256").digest()
                        == file_digest(original, "sha256").digest()
                    )
            else:
                same = False
            if not same:
                raise ValueError(f"Changed content or type in AppLoad ZIP: {name}")
        if names:
            raise ValueError(f"Unexpected AppLoad ZIP entries: {sorted(names)}")
    return file_hash(path)


def packaged():
    payload_hash = file_hash(PAYLOAD)
    with ZipFile(DIST / "Pallida-Linux-installer.zip") as z:
        with z.open(PAYLOAD.name) as f:
            if file_digest(f, "sha256").hexdigest() != payload_hash:
                raise ValueError("AppLoad and installer payloads differ")
        for name in ("install.sh", "INSTALL.md"):
            check_copy(name, z.read(name))
    for path in (
        ROOT / "README.md",
        ROOT / "docs/catalog.md",
        ROOT / "CHANGELOG.md",
        ROOT / "docs/using-pallida.md",
        DIST / "VELBUILD",
        DIST / "RELEASE.md",
    ):
        check_copy(path.name, path.read_bytes())
    # Read back the distributed copy, including any unexpected standalone art.
    files = {}
    required = {"Pallida/manifest.json", "Pallida/resources.rcc", "Pallida/icon.png"}
    with tarfile.open(PAYLOAD, "r|gz") as t:
        for item in t:
            if not item.isfile():
                continue
            rel = item.name.removeprefix("Pallida/runtime/pallida/")
            if item.name in required:
                required.remove(item.name)
                data = t.extractfile(item).read()
                if item.name == "Pallida/icon.png":
                    if data != (BUILD / "arm64/Pallida/icon.png").read_bytes():
                        raise ValueError("AppLoad icon changed during packaging")
                    continue
                check_copy(Path(item.name).name, data)
                if (
                    item.name.endswith("manifest.json")
                    and json.loads(data)["name"] != "Pallida"
                ):
                    raise ValueError("Unexpected AppLoad name")
            elif rel in SIGNED.values():
                files[rel] = file_digest(t.extractfile(item), "sha256").hexdigest()
            elif rel != item.name and (
                rel in BUNDLES or Path(rel).suffix in MEDIA or rel.endswith(".ini")
            ):
                files[rel] = t.extractfile(item).read()
    if required:
        raise ValueError(f"Missing app resources: {required}")
    ini = ConfigParser(interpolation=None)
    ini.read_string(files["browser/application.ini"].decode())
    if (
        ini["App"]["Name"] != "Pallida"
        or ini["App"]["Vendor"]
        or ini["App"]["UAName"] != "Firefox"
    ):
        raise ValueError("Unexpected application identity")
    for name in ("updater.ini", "distribution/distribution.ini"):
        check_copy(name, files[name])
    return files, payload_hash


def compare_bundle(rel, raw, packaged, review):
    before, _, old_count = open_optimized(raw)
    after, _, new_count = open_optimized(packaged)
    counts = {"entries": 0, "graphics": 0, "text": 0, "removed": 0}
    with before, after:
        names = before.namelist()
        if [p for p in names if p not in OMIT] != after.namelist() or [
            p for p in names[:old_count] if p not in OMIT
        ] != after.namelist()[:new_count]:
            raise ValueError(f"Entry order or startup set changed in {rel}")
        for name in names:
            key = rel + "/" + name
            original = before.read(name)
            media = is_media(name, original)
            role = select(name)
            if media:
                review["media"][key] = [role, digest(original)]
            if name in OMIT:
                review["omitted"][key] = digest(original)
                counts["removed"] += 1
                continue
            data = after.read(name)
            counts["entries"] += 1
            expected = render(role, name, original) if role else original
            if data != expected:
                raise ValueError(f"Unexpected change to {key}")
            if data != original:
                counts["graphics" if media else "text"] += 1
            if media:
                continue
            if b"splash-screen.webm" in data:
                raise ValueError(f"Desktop animation is referenced by {key}")
            # Review the entire container for inline artwork, including JS,
            # percent-encoded SVG, HTML bookmarks and CSS data URLs.
            if EMBEDDED.search(original) or EMBEDDED.search(data):
                review["embedded"][key] = [digest(original), digest(data)]
            if name.endswith(
                (
                    ".ftl",
                    ".properties",
                    ".html",
                    ".xhtml",
                    ".dtd",
                    ".json",
                    ".js",
                    ".mjs",
                    ".css",
                    ".xml",
                    ".md",
                    ".txt",
                )
            ):
                lines = [
                    s.strip()
                    for s in data.splitlines()
                    if not s.lstrip().startswith((b"//", b"#", b"*", b"/*", b"<!--"))
                    and MARK.search(s)
                ]
                if lines:
                    review["references"][key] = digest(b"\n".join(lines))
                if role:
                    review["labels"][key] = [digest(original), digest(data)]
    return counts


def main():
    versions = json.loads((DIST / "versions.json").read_bytes())
    source = BUILD / "cache" / f"firefox-{versions['engine']}.tar.xz"
    if file_hash(source, "sha512") != versions["sha512"]:
        raise ValueError("Upstream archive does not match the runtime manifest")
    files, payload_hash = packaged()
    zip_hash = check_appload_zip()
    if zip_hash not in (DIST / "RELEASE.md").read_text():
        raise ValueError("AppLoad ZIP checksum missing from the release notes")
    review = defaultdict(dict)
    for folder in ("ui", "docs/images"):
        for path in (ROOT / folder).rglob("*"):
            if path.suffix.lower() in MEDIA:
                review["project_art"][str(path.relative_to(ROOT))] = file_hash(path)
    totals = defaultdict(int)
    with tarfile.open(source, "r|xz") as t:
        for item in t:
            name = item.name.removeprefix("firefox/")
            if name in SIGNED:
                if file_digest(t.extractfile(item), "sha256").hexdigest() != files.pop(
                    SIGNED[name]
                ):
                    raise ValueError(f"Signed component differs from upstream: {name}")
                continue
            if not item.isfile() or not (
                name in BUNDLES or Path(name).suffix.lower() in MEDIA
            ):
                continue
            original = t.extractfile(item).read()
            data = files.pop(name)
            if name in BUNDLES:
                for kind, value in compare_bundle(name, original, data, review).items():
                    totals[kind] += value
            else:
                role = "update" if name == "icons/updater.png" else "fox"
                if data != render(role, name, original):
                    raise ValueError(f"Unexpected standalone artwork in {name}")
                review["media"][name] = [role, digest(original)]
                totals["graphics"] += 1
    if any(not p.endswith(".ini") for p in files):
        raise ValueError("Unexpected media or browser resource archive")
    # Never update the reviewed record during a build. Keep per-file hashes
    # outside the distributable so maintainers can diff two inventories.
    (BUILD / "resource-inventory.json").write_text(
        json.dumps(review, indent=2, sort_keys=True) + "\n"
    )
    record = {
        name: digest(json.dumps(items, sort_keys=True).encode())
        for name, items in review.items()
    }
    (BUILD / "resource-review.json").write_text(
        json.dumps(record, indent=2, sort_keys=True) + "\n"
    )
    approved = json.loads(REVIEW.read_text()) if REVIEW.exists() else {}
    changed = sorted(
        k for k in set(record) | set(approved) if record.get(k) != approved.get(k)
    )
    print(dict(totals), {k: len(v) for k, v in review.items()}, flush=True)
    if changed:
        raise ValueError(
            f"Review {', '.join(changed)} in build/resource-inventory.json before release"
        )
    (DIST / "RESOURCE-AUDIT.md").write_text(
        f"""# Pallida {versions['pallida']} resource review

The primary download, `Pallida-AppLoad.zip`, has SHA-256 digest `{zip_hash}`. Every file, link, directory and Unix mode matches the app in the Linux installer. The installer's internal tarball has SHA-256 digest `{payload_hash}`.

## Checks on this build

- Compared {totals['entries']:,} shipped entries in both browser resource archives with the matching engine {versions['engine']} download. Checked file order, the startup set and every unchanged entry byte for byte.
- Verified {totals['graphics']} replacement graphics, including standalone icons, and changes to {totals['text']} text resources in the archives. Omitted {totals['removed']} files covering the unused desktop animation and a cached search icon with its metadata. Fresh profiles omit the upstream promotional bookmarks and their embedded icons.
- Compared the inventory of {len(review['media']):,} upstream media files, {len(review['embedded'])} resources with embedded artwork or image references, and the identified product and vendor references against the reviewed record in `packaging/resource-review.json`.
- Checked the compiled About text, application identity, README, catalog overview, changelog, user guide, installation instructions, installer, Vellum recipe and release notes. Matched the project’s artwork and documentation screenshots to the reviewed files.

## Scope

{INDEPENDENT}
{OWNERSHIP.decode()}

The review distinguishes the app’s identity from license notices, third-party service names, developer tools, disabled desktop features, legacy upgrade paths, web compatibility identifiers and source metadata. These can still contain upstream names. The launcher, browser executable, engine library and their detached signatures matched the upstream archive byte for byte.

The checks cover packaged resources. They do not inspect every compiled code path, website, downloaded icon, existing profile or future remote content. This report records technical checks and does not confer trademark permission or legal clearance.
"""
    )


if __name__ == "__main__":
    main()
