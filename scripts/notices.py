# SPDX-License-Identifier: MPL-2.0
"""Collect unmodified, readable copies of the notices in the ARM64 payload."""

import gzip
import json
from pathlib import Path
import re

from omni import open_optimized


def read(root, relative):
    # Materialize Debian's shared documentation links as ordinary ZIP entries.
    path = (root / relative).resolve()
    if not path.is_relative_to(root.resolve()) or not path.is_file():
        raise ValueError(f"Missing or external notice: {relative}")
    data = path.read_bytes()
    if not data.strip():
        raise ValueError(f"Empty notice: {relative}")
    return data


def debian_notices(runtime):
    versions = json.loads((runtime / "versions.json").read_text())
    docs = Path("usr/share/doc")
    common = Path("usr/share/common-licenses")
    texts = {
        p.name: read(runtime, common / p.name) for p in (runtime / common).iterdir()
    }
    for name, text in sorted(texts.items()):
        yield f"debian/{common}/{name}", text
    for package in sorted(versions["packages"]):
        directory = docs / package
        copyright = read(runtime, directory / "copyright")
        # Some notices group references, e.g. {MPL-1.1,GPL-2,LGPL-2.1}.
        for ref in re.findall(
            rb"/usr/share/common-licenses/(\{[^}\r\n]+\}|[\w.+-]+)", copyright
        ):
            for name in ref.decode().rstrip(".").strip("{}").split(","):
                if name.strip() not in texts:
                    raise ValueError(f"Missing shared license for {package}: {name}")
        yield f"debian/{directory}/copyright", copyright
        for author in ("AUTHORS", "AUTHORS.gz"):
            if (runtime / directory / author).exists():
                data = read(runtime, directory / author)
                if author.endswith(".gz"):
                    data = gzip.decompress(data)
                yield f"debian/{directory}/AUTHORS", data
                break


def browser_notices(runtime):
    # The headless browser has no addressable about:license screen. Include
    # those pages and the shipped component notices without rewriting them.
    for name, source, page in (
        ("toolkit", "omni.ja", "chrome/toolkit/content/global/license.html"),
        ("browser", "browser/omni.ja", "chrome/browser/content/browser/license.html"),
    ):
        archive, _, _ = open_optimized((runtime / "pallida" / source).read_bytes())
        with archive:
            if page not in archive.namelist():
                raise ValueError(f"Review updated browser license layout in {source}")
            for path in sorted(archive.namelist()):
                filename = Path(path).name
                if not re.fullmatch(
                    r"(?:[\w.-]+-)?(?:licen[cs]e|copying|notice|copyright|patents)"
                    r"(?:[_-][\w.-]+)?(?:\.txt|\.html|\.md)?",
                    filename,
                    re.I,
                ):
                    continue
                data = archive.read(path)
                if not data.strip() or ".." in Path(path).parts or path.startswith("/"):
                    raise ValueError(f"Invalid browser notice: {path}")
                if path == page:
                    yield f"browser/{name}-license.html", data
                else:
                    yield f"browser/{name}/{path}", data


def notices(build, version):
    app = build / "arm64/Pallida"
    runtime = build / "runtime"
    copies = {
        "Pallida/MPL-2.0.txt": read(app, "LICENSE"),
        "Pallida/Gorilla-WebSocket.txt": read(app, "THIRD_PARTY_LICENSE"),
        "Pallida/Go-LICENSE.txt": read(app, "licenses/go/LICENSE"),
        "Pallida/Go-PATENTS.txt": read(app, "licenses/go/PATENTS"),
    }
    copies.update(debian_notices(runtime))
    copies.update(browser_notices(runtime))
    copies["README.txt"] = f"""Pallida licenses and notices

Pallida/ contains the application's MPL 2.0 license, the Go license and patent
grant, and the Gorilla WebSocket notice.

browser/ contains the browser and toolkit license pages and component notices.
Open browser/browser-license.html and browser/toolkit-license.html in a browser.
These upstream documents refer to the browser components. Their text is
readable offline. Internal links like about:rights and built-in stylesheets
may be unavailable outside the original browser.
Pallida is not officially associated with Mozilla or its products.
Mozilla and Firefox are trademarks of Mozilla.org in the U.S. and other countries.

debian/usr/share/doc/ contains the copyright notice for each package listed in
versions.json. For references to /usr/share/common-licenses/ see the matching
file under debian/usr/share/common-licenses/. That directory is a reference
collection. Each component's notice identifies the licenses that apply to it.

Bundled fonts

See debian/usr/share/doc/fonts-dejavu-core/copyright for DejaVu Sans and Serif
and browser/browser-license.html for Twemoji. The PDF viewer's internal font
resources have separate notices under browser/toolkit/chrome/pdfjs/content/web/standard_fonts/.
Pallida reads additional system fonts from the tablet. Those files stay on the device.

Get the source for Pallida {version} and its runtime from
https://github.com/soulctcher/Pallida/releases/tag/v{version}

The source code archive contains Pallida, its configuration and build scripts
under MPL 2.0. Pallida-sources.tar contains the matching upstream browser and
Debian sources. See sources.json for file hashes and the input packages for
each source. These downloads are optional for installation.
""".encode()
    return copies
