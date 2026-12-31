#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""Assemble a private ARM64 filesystem from signed upstream releases. No postinsts."""

import argparse
import concurrent.futures
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
import hashlib
import io
import json
import lzma
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile

BUILD = Path(__file__).resolve().parents[1] / "build"
CACHE = BUILD / "cache"
# Set only in the offline package builder, after the package manager has
# checked each distfile. Live release selection always checks current expiry.
SNAPSHOT = None
FEED = "https://product-details.mozilla.org/1.0/firefox_versions.json"
MOZ_KEY = "14F26682D0916CDD81E37B6D61B7B526D98F0353"
MOZ_SIGNER = "827E658608679618CD349F93678E455D76767AA3"
DEBIAN = [
    ("debian", "trixie", "archive-key-13", "04B54C3CDCA79751B16BC6B5225629DF75B188BD"),
    (
        "debian-security",
        "trixie-security",
        "archive-key-13-security",
        "5E04A1E3223A19A20706E20F9904613D4CCE68C6",
    ),
]
# Keep DejaVu for glyphs absent from the tablet and for older firmware.
# Only ELF libraries and fallback fonts. No package manager,
# init system, X server, audio server, shell or firmware libraries in the root.
PACKAGES = """
libc6 libgcc-s1 libstdc++6 zlib1g libx11-6 libx11-xcb1 libxcomposite1 libxdamage1
libxext6 libxfixes3 libxrandr2 libxrender1 libasound2t64 libfreetype6 libfontconfig1
libgtk-3-0t64 libpangocairo-1.0-0 libpango-1.0-0 libatk1.0-0t64 libcairo-gobject2
libcairo2 libgdk-pixbuf-2.0-0 libglib2.0-0t64 libdbus-1-3 libxcb-shm0 libxcursor1
libxi6 libxcb1 libxau6 libxdmcp6 libatomic1 libpng16-16t64 libbrotli1 libbz2-1.0
libexpat1 libatk-bridge2.0-0t64 libepoxy0 libfribidi0 libharfbuzz0b libpangoft2-1.0-0
libxinerama1 libxkbcommon0 libwayland-client0 libwayland-cursor0 libwayland-egl1
libffi8 libgraphite2-3 libthai0 libdatrie1 libpixman-1-0 libxcb-render0 libjpeg62-turbo
libmount1 libselinux1 libpcre2-8-0 libblkid1 libsystemd0 libatspi2.0-0t64 libxtst6
libcap2 libcloudproviders0 fonts-dejavu-core
""".split()

# Only take documents from these packages. GCC libraries share their copyright
# directory and GTK shares two documents. Debian's license texts live in base-files.
DOCUMENTATION = {
    "base-files": (),
    "gcc-14-base": ("libatomic1", "libgcc-s1", "libstdc++6"),
    "libgtk-3-common": ("libgtk-3-0t64",),
}


def fetch(url, name, digest=None):
    path = CACHE / name

    def valid():
        if not path.is_file():
            return False
        if not digest:
            return SNAPSHOT is not None
        with path.open("rb") as f:
            return (
                hashlib.file_digest(
                    f, "sha512" if len(digest) == 128 else "sha256"
                ).hexdigest()
                == digest
            )

    if not valid():
        if SNAPSHOT is not None:
            raise ValueError(f"Missing or incorrect offline input: {name}")
        subprocess.run(
            [
                "curl",
                "-fsSL",
                "--proto",
                "=https",
                "--retry",
                "3",
                "--max-time",
                "240",
                "-o",
                path,
                url,
            ],
            check=True,
        )
        if digest and not valid():
            raise ValueError(f"Checksum failed for {url}")
    return path


def verify(key, primary, *files):
    with tempfile.TemporaryDirectory() as home:
        gpg = ["gpg", "--batch", "--homedir", home]
        subprocess.run(gpg + ["--quiet", "--import", key], check=True)
        ring = Path(home) / "release.gpg"
        ring.write_bytes(subprocess.check_output(gpg + ["--export", primary]))
        if not ring.stat().st_size:
            raise ValueError("Release key fingerprint mismatch")
        # InRelease is co-signed for multiple Debian releases. Require our
        # pinned primary or a valid signing subkey belonging to that primary.
        result = subprocess.run(
            ["gpgv", "--status-fd=1", "--keyring", ring, *files],
            capture_output=True,
            text=True,
        )
        lines = result.stdout.splitlines()
        if any(
            "BADSIG" in line or "REVKEYSIG" in line or "EXPKEYSIG" in line
            for line in lines
        ) or not any(
            line.startswith("[GNUPG:] VALIDSIG ")
            and line.split()[-1] == primary
            and (primary != MOZ_KEY or line.split()[2] == MOZ_SIGNER)
            for line in lines
        ):
            raise ValueError("No trusted signature for " + str(files[-1]))


def verified_index(server, suite, part, suffix=""):
    # Binary and source indexes must come from the same signed snapshot.
    release = CACHE / (suite + ".asc")
    text = release.read_text()
    expiry = re.search(r"^Valid-Until: (.+)$", text, re.M)
    as_of = SNAPSHOT or datetime.now(timezone.utc)
    issued = re.search(r"^Date: (.+)$", text, re.M)
    if not issued or parsedate_to_datetime(issued[1]) > as_of:
        raise ValueError("Future or undated index for " + suite)
    if expiry and parsedate_to_datetime(expiry[1]) < as_of:
        raise ValueError("Expired index for " + suite)
    checksum = re.search(r"^ ([a-f0-9]{64}) +\d+ " + re.escape(part) + "$", text, re.M)[
        1
    ]
    return fetch(
        server + "dists/" + suite + "/" + part, suite + suffix + ".xz", checksum
    )


def index(archive, suite, key, primary):
    server = f"https://deb.debian.org/{archive}/"
    release = fetch(server + "dists/" + suite + "/InRelease", suite + ".asc")
    verify(
        fetch(f"https://ftp-master.debian.org/keys/{key}.asc", key + ".asc"),
        primary,
        release,
    )
    data = verified_index(server, suite, "main/binary-arm64/Packages.xz")
    packages = {}
    for section in lzma.decompress(data.read_bytes()).decode().split("\n\n"):
        name = section.partition("\n")[0].removeprefix("Package: ")
        if name not in PACKAGES and name not in DOCUMENTATION:
            continue
        fields = dict(re.findall(r"^(Version|SHA256|Filename): (.+)$", section, re.M))
        packages[name] = (
            server + fields["Filename"],
            fields["SHA256"],
            fields["Version"],
        )
    return packages


def mozilla(version):
    if not re.fullmatch(r"\d+\.\d+(?:\.\d+)?(?:esr)?", version):
        raise ValueError("Expected an upstream release number")
    base = f"https://archive.mozilla.org/pub/firefox/releases/{version}/"
    sums = fetch(base + "SHA512SUMS", "SHA512SUMS")
    verify(
        fetch(base + "KEY", "mozilla.asc"),
        MOZ_KEY,
        fetch(base + "SHA512SUMS.asc", "SHA512SUMS.asc"),
        sums,
    )
    name = f"firefox-{version}.tar.xz"
    path = "linux-aarch64/en-US/" + name
    digest = next(
        line.split()[0]
        for line in sums.read_text().splitlines()
        if line.split()[-1] == path
    )
    return fetch(base + path, name, digest), digest


def unpack(deb, root):
    if deb.stem in DOCUMENTATION:
        prefixes = (f"usr/share/doc/{deb.stem}/",)
        if deb.stem == "base-files":
            prefixes += ("usr/share/common-licenses/",)
    else:
        prefixes = ("usr/lib/aarch64-linux-gnu/", "usr/share/fonts/", "usr/share/doc/")
    part = next(
        x
        for x in subprocess.check_output(["ar", "t", deb], text=True).splitlines()
        if x.startswith("data.tar.")
    )
    data = subprocess.check_output(["ar", "p", deb, part])
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        for entry in archive:
            name = entry.name.removeprefix("./")
            if name.startswith(prefixes):
                if entry.isfile() or entry.issym() or entry.islnk():
                    archive.extract(entry, root, filter="data")


def build(version):
    packages = {}
    for args in DEBIAN:
        packages.update(index(*args))
    if missing := (set(PACKAGES) | DOCUMENTATION.keys()) - packages.keys():
        raise ValueError(f"Packages missing: {missing}")
    for docs, users in DOCUMENTATION.items():
        for name in users:
            # A binary-only rebuild can add +bN to an architecture's version.
            if re.sub(r"\+b\d+$", "", packages[name][2]) != re.sub(
                r"\+b\d+$", "", packages[docs][2]
            ):
                raise ValueError(f"Version mismatch between {name} and {docs}")
    print("Fetching verified dependencies for browser engine", version, flush=True)
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        browser = pool.submit(mozilla, version)
        downloads = [
            pool.submit(fetch, url, name + ".deb", sha)
            for name, (url, sha, _) in packages.items()
        ]
        tarball, digest = browser.result()
        debs = [f.result() for f in downloads]
    root = BUILD / "runtime"
    if root.exists():
        shutil.rmtree(root)
    for directory in [
        "usr/lib",
        "usr/share/firmware-fonts",
        "etc/fonts",
        "tmp",
        "dev",
        "proc",
        "sys",
        "run",
        "profile",
        "var/tmp",
    ]:
        (root / directory).mkdir(parents=True, exist_ok=True)
    (root / "lib").symlink_to("usr/lib")
    for deb in debs:
        unpack(deb, root)
    (root / "usr/lib/ld-linux-aarch64.so.1").symlink_to(
        "aarch64-linux-gnu/ld-linux-aarch64.so.1"
    )
    with tarfile.open(tarball) as tar:
        tar.extractall(root, filter="data")
    # The Linux launcher resolves its companion as <own filename>-bin.
    # Keep both executables and their detached signatures byte-for-byte intact.
    browser = root / "pallida"
    (root / "firefox").rename(browser)
    for suffix in ("", "-bin", ".sig", "-bin.sig"):
        (browser / ("firefox" + suffix)).rename(browser / ("pallida" + suffix))
    (root / "etc/passwd").write_text(
        "pallida:x:65534:65534:Pallida:/profile:/bin/false\n"
    )
    (root / "etc/group").write_text("pallida:x:65534:\n")
    (root / "etc/nsswitch.conf").write_text(
        "passwd: files\ngroup: files\nhosts: files dns\n"
    )
    (root / "etc/hosts").write_text("127.0.0.1 localhost\n::1 localhost\n")
    (root / "etc/resolv.conf").touch()
    (root / "etc/fonts/fonts.conf").write_text("""<fontconfig>
<dir>/usr/share/firmware-fonts</dir>
<dir>/usr/share/fonts</dir>
<cachedir>/profile/.cache/fontconfig</cachedir>
<alias><family>sans-serif</family><prefer><family>Noto Sans</family><family>DejaVu Sans</family></prefer></alias>
<alias><family>serif</family><prefer><family>EB Garamond</family><family>DejaVu Serif</family></prefer></alias>
<alias><family>monospace</family><prefer><family>Noto Sans Mono</family></prefer></alias>
</fontconfig>""")
    subprocess.run([BUILD.parent / "scripts/configure.sh", "runtime"], check=True)
    (root / "versions.json").write_text(
        json.dumps(
            dict(
                engine=version,
                sha512=digest,
                packages=packages,
                documentationOnly=sorted(DOCUMENTATION),
            ),
            indent=2,
            sort_keys=True,
        )
        + "\n"
    )
    print("Runtime assembled at", root)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--version")
    parser.add_argument("--latest", action="store_true")
    args = parser.parse_args()
    CACHE.mkdir(parents=True, exist_ok=True)
    version = (
        args.version
        or json.loads(fetch(FEED, "versions.json").read_bytes())[
            "LATEST_FIREFOX_VERSION"
        ]
    )
    if args.latest:
        print(version)
    else:
        build(version)
