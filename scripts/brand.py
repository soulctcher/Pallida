# SPDX-License-Identifier: MPL-2.0
"""Set Pallida display names and graphics in the verified staging tree only."""

from functools import cache
from hashlib import sha256
import json
from pathlib import Path
import re
import shutil
import subprocess
from xml.etree import ElementTree as ET

import display
from omni import replace_resources

ROOT = Path(__file__).resolve().parents[1]
BROWSER = ROOT / "build/runtime/pallida"
ARTWORK = ROOT / "packaging/artwork"
CONVERT = shutil.which("magick") or "convert"
EXTENSIONS = {".svg", ".ico", ".png", ".webp", ".gif"}
LABELS = {
    "branding/brand.properties": {
        "brandShorterName",
        "brandShortName",
        "brandFullName",
    },
    "branding/brand.ftl": {
        "-brand-shorter-name",
        "-brand-short-name",
        "-brand-full-name",
        "-brand-shortcut-name",
        "-brand-product-name",
    },
}
BRAND_PATHS = tuple("/" + key for key in LABELS)
# This unreferenced desktop animation has no static fallback inside the video.
# Its separate splash-logo.svg is rendered from Pallida's own mark below.
SPLASH = "chrome/browser/content/activity-stream/data/content/assets/splash-screen.webm"
# The search service caches attachments under UUIDs. Omit the MDN icon with
# its cache metadata. Never change signed provider records or their hashes.
MDN_ICON = (
    "defaults/settings/main/search-config-icons/2cb3ddd3-0b70-4a4b-b487-fb36cb9658ca"
)
OMIT = {SPLASH, MDN_ICON, MDN_ICON + ".meta.json"}
# Names that have no indication of the brand they contain.
ILLUSTRATIONS = {
    "line.svg",
    "agent-watch-empty.svg",
    "smart-window-promo-default.svg",
    "set-default-onboarding.svg",
    "mr-rtamo-background-image.svg",
    "hnt-center-animated-no-loop.svg",
    "widget-privacy-planet.svg",
}
WINDOWS = {
    "spaces-preview-widgets.png",
    "desktop-to-mobile-eu-QR.svg",
    "desktop-to-mobile-non-eu-QR.svg",
    "mobile-download-qr-existing-user.svg",
    "more-from-mozilla-qr-code-simple.svg",
    "person-typing.svg",
    "tab-groups.svg",
    "desktop-to-mobile-banner.svg",
    "windows-guidance-static.svg",
    "windows-guidance.gif",
    "widgets-cta.svg",
    "widget-non-worldcup.png",
    "omc-newtab-wallpapers.svg",
    "onboarding-link-preview-image-longpress.svg",
}


def select(path):
    if display.selected(path):
        return "display"
    if path.endswith(BRAND_PATHS):
        return "brand"
    if path.endswith(("/appstrings.properties", "/jsonview.properties")):
        return "message"
    if "/neterror/supportpages/" in path and path.endswith(".html"):
        return "help"
    name = Path(path).name
    if Path(name).suffix not in EXTENSIONS:
        return None
    if name == "mdn.svg":
        return "paper"
    if name == "indicator-private-browsing.svg":
        return "private"
    if name == "hero-relay-email-masks.svg":
        return "mail"
    if name in ("shield-alert.svg", "breach-alert-shield-warning.svg"):
        return "shield-warning"
    if name in ("breach-alert-shield-cross.svg", "widget-privacy-etp-off.svg"):
        return "shield-off"
    if name in (
        "etp-mobile.svg",
        "etp-advanced-banner.svg",
        "pic-shield.svg",
        "widget-privacy-shield.svg",
        "widget-privacy-shield-check.svg",
        "shield-check.svg",
        "breach-alert-shield-check.svg",
        "ipprotection-unauthenticated.svg",
    ) or name.startswith("cfr-vpn-bandwith-reset-"):
        return "shield"
    if "/branding/" in path:
        if "wordmark" in name:
            return "wordmark"
        if "private" in name:
            return "private"
        if name == "document.ico":
            return "document"
        if name == "document_pdf.svg":
            return "pdf"
        return "fox"
    if name in (
        "security-error.svg",
        "no-connection.svg",
        "trustpanel-graphic-warning.svg",
    ) or re.search(r"(?:fox|kit)-(?:concern|.*error)", name):
        return "warning"
    if name.startswith(
        ("kit-checkmark", "fox-with-checkmark", "trustpanel-graphic-enabled")
    ):
        return "success"
    if name in (
        "fox-with-locked-box.svg",
        "kit-holding-lock.svg",
        "cpm-fox-illustration.svg",
    ):
        return "lock"
    if name == "trustpanel-graphic-disabled.svg":
        return "fox"
    if name.startswith(("addons-mozilla", "extensions-panel-empty", "puzzle-fox.")):
        return "addon"
    if name in WINDOWS or name.startswith(
        (
            "spaces-preview-kit-",
            "download-qr-code-var-",
            "kit-tabs-devices-",
            "kit-qr-tabs-devices-",
            "fox-with-device",
            "fox-with-mobile",
        )
    ):
        return "window"
    if (
        name in ("pbm-logo.svg", "kit-pbw.svg", "private-promo-asset.svg")
        or "/privatebrowsing/" in path
        and name in ("favicon.svg", "fox-tail.svg")
    ):
        return "private"
    if name.startswith(("thunderbird-", "relay-", "moz-vpn-mail")) or name in (
        "relay.svg",
        "send.svg",
    ):
        return "mail"
    if name.startswith(
        (
            "vpn-logo",
            "moz-vpn",
            "cfr-mozilla-vpn",
            "mozilla-vpn-promo",
            "vpn-promo-logo",
            "vpn-settings-get-started",
        )
    ) or name in (
        "vpn.svg",
        "lockwise.svg",
        "tracking-protection.svg",
        "tracking-protection-dark-theme.svg",
    ):
        return "shield"
    if name in ("focus-logo.svg", "monitor.svg"):
        return "lens"
    if "/content/browser/icons/" in path and name.endswith(".ico"):
        return "fox"
    # Limit illustration matching to browser-owned files. Leave search,
    # payments, third-party sites, other browsers and unrelated icons alone.
    if name in ILLUSTRATIONS or name in (
        "splash-logo.svg",
        "pocket-swoosh.svg",
        "foxy.svg",
    ):
        return "fox"
    if re.search(r"(?:^|-)(?:fox|firefox|mozilla|kit|fenix)(?:-|\.)", name):
        if name in (
            "firefox-view.svg",
            "firefox-wallpaper-desktop-hills-light-rgb.svg",
        ):
            return None
        return "fox"
    return None


@cache
def graphic(role):
    # Use only original vector sources, with a tight viewBox for the wordmark.
    ns = "{http://www.w3.org/2000/svg}"
    ET.register_namespace("", ns[1:-1])
    ET.register_namespace("xlink", "http://www.w3.org/1999/xlink")
    mark = ET.parse(ROOT / "ui/fox.svg").getroot()
    art = ET.parse(ROOT / "ui/runtime-icons.svg").getroot()
    pieces = {node.get("id"): node for node in art}
    canvas = ET.Element(
        ns + "svg", viewBox="0 0 224 70" if role == "wordmark" else "0 0 96 96"
    )
    defs = ET.SubElement(canvas, ns + "defs")
    if role in (
        "fox",
        "window",
        "private",
        "document",
        "pdf",
        "warning",
        "lock",
        "success",
    ):
        ET.SubElement(defs, ns + "g", id="mark").extend(mark)
    if role in ("document", "pdf"):
        defs.append(pieces["paper"])
    if role.startswith("shield"):
        defs.append(pieces["shield-outline"])
    canvas.append(pieces[role])
    return ET.tostring(canvas)


@cache
def raster(role, suffix, width, height):
    svg = ET.fromstring(graphic(role))
    svg.set("width", str(width))
    svg.set("height", str(height))
    png = subprocess.check_output(["rsvg-convert"], input=ET.tostring(svg))
    if suffix == ".png":
        return png
    opts = ["-define", "icon:auto-resize=16,32,48,256"] if suffix == ".ico" else []
    return subprocess.check_output(
        [CONVERT, "png:-", "-strip", *opts, suffix[1:] + ":-"], input=png
    )


def labels(role, path, old):
    # Keep the vendor, trademark notice, comments and localization keys intact.
    text = old.decode("utf-8")
    if role == "help":
        # A historical version number and obsolete override instructions in
        # the offline TLS article describe the upstream desktop application.
        text = re.sub(
            r"Starting in Firefox version 74,.*?(?=</p>)",
            "Pallida requires TLS 1.2 or later by default.\n      ",
            text,
            flags=re.S,
        )
        text = text.replace(", an option to report the error to Mozilla and", " and")
        return re.sub(r"\bFirefox\b", "Pallida", text).encode()
    required = set(LABELS.get("/".join(path.split("/")[-2:]), ()))
    lines = text.splitlines(keepends=True)
    for i, line in enumerate(lines):
        key, sep, value = line.partition("=")
        if not sep or key.lstrip().startswith(("#", "!")):
            continue
        if role == "brand":
            if key.strip() not in required:
                continue
            required.remove(key.strip())
            if value.strip() not in ("Firefox", "Mozilla Firefox", "Pallida"):
                raise ValueError(f"Review the new value for {key} in {path}")
            value = value.replace(value.strip(), "Pallida")
        else:
            value = value.replace("Firefox Profiler", "profiler")
            value = value.replace("Mozilla Firefox", "Pallida").replace(
                "Firefox", "Pallida"
            )
        lines[i] = key + sep + value
    if required:
        raise ValueError(f"Review changed product names in {path}: {sorted(required)}")
    return "".join(lines).encode()


def render(role, path, old):
    if role == "display":
        return display.localize(path, old)
    if role in ("brand", "message", "help"):
        return labels(role, path, old)
    suffix = Path(path).suffix
    if suffix == ".svg":
        canvas = ET.fromstring(graphic(role))
        previous = ET.fromstring(old)
        for attribute in ("width", "height"):
            if attribute in previous.attrib:
                canvas.set(attribute, previous.get(attribute))
        return ET.tostring(canvas)
    key = artwork_key(role, suffix, old)
    name = artwork().get(key)
    if name is None:
        raise ValueError(
            f"Review changed artwork for {path} and run scripts/artwork.py"
        )
    return (ARTWORK / name).read_bytes()


def artwork_key(role, suffix, original):
    return role + suffix + "/" + sha256(original).hexdigest()


@cache
def artwork():
    index = json.loads((ARTWORK / "index.json").read_text())
    for name, digest in index["sources"].items():
        if sha256((ROOT / "ui" / name).read_bytes()).hexdigest() != digest:
            raise ValueError(
                f"Changed {name}. Refresh the artwork with scripts/artwork.py"
            )
    # A local package may be rebuilt from an already branded runtime.
    images = index["images"]
    for key, name in list(images.items()):
        role = key.partition("/")[0]
        images[role + "/" + sha256((ARTWORK / name).read_bytes()).hexdigest()] = name
    return images


def dimensions(path, old):
    if Path(path).suffix == ".ico":
        return 256, 256
    fmt = "-[0]"  # Some upstream .png assets contain AVIF data.
    size = subprocess.check_output(
        [CONVERT, fmt, "-format", "%w %h", "info:"], input=old
    )
    width, height = map(int, size.split())
    if not (0 < width <= 4096 and 0 < height <= 4096):
        raise ValueError(f"Check the new asset dimensions for {path}")
    return width, height


def main():
    changed = []
    localized = []
    for rel in ("omni.ja", "browser/omni.ja"):
        names = replace_resources(BROWSER / rel, select, render, omit=OMIT)
        for name in names:
            inventory = changed if Path(name).suffix in EXTENSIONS else localized
            inventory.append(f"{rel}/{name}")
    for suffix in (*LABELS, "appstrings.properties"):
        if not any(name.endswith("/" + suffix) for name in localized):
            raise ValueError(f"Missing {suffix}. Review the upstream locale layout.")
    # The application definition is generated separately by identity.py.
    # Keep signed binaries and update channel metadata intact.
    distribution = BROWSER / "distribution/distribution.ini"
    distribution.write_text("[Global]\nid=pallida\nversion=1.0\nabout=Pallida\n")
    updater = BROWSER / "updater.ini"
    text = updater.read_text()
    for key, value in {
        "Title": "Pallida Update",
        "Info": "Installing the update…",
        "MozillaMaintenanceDescription": "Pallida updates are installed manually.",
    }.items():
        text = re.sub(rf"^{key}=.*$", f"{key}={value}", text, flags=re.M)
    updater.write_text(text)
    localized += [str(path.relative_to(BROWSER)) for path in (distribution, updater)]
    (ROOT / "build/label-inventory.txt").write_text("\n".join(localized) + "\n")
    print(
        f"Set Pallida labels in {len(localized)} resources. See build/label-inventory.txt."
    )
    icons = BROWSER / "browser/chrome/icons/default"
    files = sorted(icons.glob("default*.png"))
    if not files or not any("/branding/icon" in name for name in changed):
        raise ValueError("Missing browser icons. Review the upstream layout.")
    for image in [*files, BROWSER / "icons/updater.png"]:
        role = "update" if image.name == "updater.png" else "fox"
        image.write_bytes(render(role, image.name, image.read_bytes()))
        changed.append(str(image.relative_to(BROWSER)))
    (ROOT / "build/icon-inventory.txt").write_text("\n".join(changed) + "\n")
    print(f"Replaced {len(changed)} browser graphics. See build/icon-inventory.txt.")


if __name__ == "__main__":
    main()
