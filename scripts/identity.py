# SPDX-License-Identifier: MPL-2.0
"""Create the application definition for the bundled browser's -app option."""

from configparser import ConfigParser
from pathlib import Path
import sys
from tempfile import NamedTemporaryFile


def configure(directory):
    build = Path(__file__).resolve().parents[1] / "build"
    if directory.resolve() not in (build / "runtime/pallida", build / "integration/ff"):
        raise ValueError("Only configure staged browser copies")
    # The browser directory determines where Gecko finds the desktop resources.
    # An application.ini in the parent directory alone has no effect at launch.
    original = directory / "application.ini"
    target = directory / "browser/application.ini"
    if original.is_symlink() or target.is_symlink() or target.parent.is_symlink():
        raise ValueError("Refusing linked application definition")
    # package.sh may configure the same staging tree more than once.
    source = original if original.exists() else target
    config = ConfigParser(interpolation=None)
    config.optionxform = str
    with source.open(encoding="utf-8") as f:
        config.read_file(f)
    app = config["App"]
    if app["Name"] not in ("Firefox", "Pallida") or not all(
        app.get(key) for key in ("ID", "Version", "BuildID")
    ):
        raise ValueError("Review the upstream application identity")
    # Keep the upstream application ID, build, source and Gecko version fields.
    # UAName requests the standard compatibility token, including version rounding.
    app.update(Name="Pallida", Vendor="", RemotingName="pallida", UAName="Firefox")
    with NamedTemporaryFile(
        "w", dir=target.parent, encoding="utf-8", delete=False
    ) as out:
        config.write(out, space_around_delimiters=False)
    pending = Path(out.name)
    pending.chmod(0o644)
    pending.replace(target)
    if original.exists():
        original.unlink()


if __name__ == "__main__":
    configure(Path(sys.argv[1]))
