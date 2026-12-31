# SPDX-License-Identifier: MPL-2.0
"""Replace selected resources without losing the browser startup read-ahead index.

Format reference: Mozilla's python/mozbuild/mozpack/mozjar.py. The optimized
JAR has a 4-byte preload boundary, central directory and end record first,
then local entries in load order and another copy of the end record.
"""

from copy import copy
from io import BytesIO
from struct import Struct
from zipfile import ZipFile, sizeCentralDir

END = Struct("<4s4H2IH")
U32 = Struct("<I")


def open_optimized(raw):
    sig, disk, cd_disk, count, total, size, offset, comment = END.unpack_from(
        raw, len(raw) - END.size
    )
    if (sig, disk, cd_disk, count, offset, comment) != (
        b"PK\x05\x06",
        0,
        0,
        total,
        4,
        0,
    ) or total == 65535:
        raise ValueError("Unexpected omni.ja header. Review the new upstream format.")
    start = 4 + size + END.size
    if raw[4 + size : start] != raw[-END.size :]:
        raise ValueError("Inconsistent omni.ja index")
    # Expose an ordinary central directory at the end to Python's ZIP reader.
    plain = BytesIO(raw)
    end = plain.seek(-END.size, 2)
    plain.write(raw[4 : 4 + size])
    plain.write(END.pack(sig, 0, 0, count, total, size, end, 0))
    archive = ZipFile(plain)
    entries = archive.infolist()
    boundary = U32.unpack_from(raw)[0]
    offsets = [i.header_offset for i in entries]
    if (
        len(set(archive.namelist())) != total
        or not offsets
        or offsets[0] != start
        or offsets != sorted(offsets)
        or any(i.filename.upper().startswith("META-INF/") for i in entries)
    ):
        raise ValueError("Unexpected, duplicated or signed omni.ja entries")
    preloaded = (offsets + [end]).index(boundary)
    return archive, start, preloaded


def replace_resources(path, select, render, *, omit=()):
    raw = path.read_bytes()
    original, start, preloaded = open_optimized(raw)
    # Only omit explicitly named, unreferenced resources. Keep the same
    # remaining entries in the startup set, even if a removed entry was in it.
    kept = []
    startup = set(original.namelist()[:preloaded])
    for item in original.infolist():
        if item.filename in omit:
            start -= (
                sizeCentralDir
                + len(item.filename.encode("ascii"))
                + len(item.extra)
                + len(item.comment)
            )
            startup.discard(item.filename)
        else:
            kept.append(item)
    preloaded = len(startup)
    replacements = {}
    out = BytesIO()
    out.seek(start)
    with ZipFile(out, "w", allowZip64=False) as writer:
        for number, item in enumerate(kept):
            if number == preloaded:
                boundary = out.tell()
            content = original.read(item)
            role = select(item.filename)
            if role:
                replacements[item.filename] = content = render(
                    role, item.filename, content
                )
            writer.writestr(copy(item), content)
        data_end = out.tell()
        if preloaded == len(kept):
            boundary = data_end
    index = out.getvalue()[data_end : -END.size]
    if len(index) + END.size + 4 != start:
        raise ValueError("Unexpected change to the omni.ja index size")
    trailer = END.pack(b"PK\x05\x06", 0, 0, len(kept), len(kept), len(index), 4, 0)
    result = (
        U32.pack(boundary) + index + trailer + out.getvalue()[start:data_end] + trailer
    )
    rebuilt, _, read_ahead = open_optimized(result)
    if preloaded != read_ahead or [i.filename for i in kept] != rebuilt.namelist():
        raise ValueError("Startup read-ahead or file order changed")
    for name in rebuilt.namelist():
        expected = replacements[name] if name in replacements else original.read(name)
        if rebuilt.read(name) != expected:
            raise ValueError(f"Unexpected resource change in {name}")
    original.close()
    rebuilt.close()
    temp = path.with_suffix(".ja.tmp")
    temp.write_bytes(result)
    temp.replace(path)
    return sorted(replacements)
