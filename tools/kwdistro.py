#!/usr/bin/env python3
"""Make an erofs image ready for unkernel (run by build.sh).

    kwdistro.py IMAGE NAME ID RELEASE_INDEX OUT_INDEX

1. Writes the distro header into the first 1024 bytes of IMAGE, which erofs
   leaves unused (the superblock is at 1024). Format: unkernel's
   js/core/distro.ts. prefetch is the whole image: the SDK fetches it in one
   streaming GET, which the browser's HTTP cache keeps for the next visit.
   A boot of Coolify reads nearly all of it anyway (lazily, that is hundreds
   of range requests), and the image is not laid out for a smaller prefetch.
2. Writes OUT_INDEX (distros.json) with one entry for IMAGE. "abi" and
   "base" come from RELEASE_INDEX, the distros.json of the unkernel release
   whose unkernel.wasm goes next to it.
"""
import hashlib
import json
import os
import struct
import sys

SB = 1024
EROFS_MAGIC = 0xE0F5E1E2


def main() -> None:
    image, name, image_id, release_index, out_index = sys.argv[1:]
    size = os.path.getsize(image)
    with open(image, "r+b") as f:
        head = f.read(SB + 4)
        if struct.unpack_from("<I", head, SB)[0] != EROFS_MAGIC:
            sys.exit(f"{image}: not an erofs image")
        if any(head[:SB]):
            sys.exit(f"{image}: the first {SB} bytes are not empty")
        prefetch = size
        header = struct.pack(
            "<8sIIQQ32s64sQ",
            b"KWDISTRO", 1, 136, size, prefetch,
            name.encode(), image_id.encode(), 0,
        )
        assert len(header) == 136
        f.seek(0)
        f.write(header)

    sha = hashlib.sha256()
    with open(image, "rb") as f:
        while chunk := f.read(1 << 20):
            sha.update(chunk)

    with open(release_index) as f:
        release = json.load(f)
    index = {
        "abi": release["abi"],
        "base": release["base"],
        "distros": [{
            "name": name,
            "file": os.path.basename(image),
            "size": size,
            "sha256": sha.hexdigest(),
            "image": image_id,
        }],
    }
    with open(out_index, "w") as f:
        json.dump(index, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
