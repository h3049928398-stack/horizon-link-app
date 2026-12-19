"""Extract Mexico road strips from read-only Hendrix OWBS 1.3."""
import argparse
import hashlib
import math
from pathlib import Path
import struct


def simplify(points, first, last, keep):
    # Bound the error on BOTH edges to 10 cm, preserving width transitions.
    a, b = points[first], points[last]
    worst = 0.1
    split = None
    for index in range(first + 1, last):
        t = (index - first) / (last - first)
        expected = [x + (y - x) * t for x, y in zip(a, b)]
        error = max(math.dist(points[index][i:i+2], expected[i:i+2]) for i in (0, 2))
        if error > worst:
            worst, split = error, index
    if split is not None:
        keep.add(split)
        simplify(points, first, split, keep)
        simplify(points, split, last, keep)


def extract(data):
    magic, version, stamp, end, count = struct.unpack_from("<4s4I", data)
    if (magic, version) != (b"FBWO", 0x103) or len(data) != end + 32 or data[-16:] != data[:16]:
        raise ValueError("Invalid OWBS 1.3 header or trailer")
    offset = 32
    output = bytearray(b"MXR1")
    strips = samples = retained = 0
    for _ in range(count):
        tag, revision, source, size = struct.unpack_from("<4s3I", data, offset)
        stop = offset + size + 16
        if (tag, revision, source) != (b"LBWO", version, stamp) or data[stop:stop+16] != data[offset:offset+16]:
            raise ValueError("Invalid road block")
        roads, spans, total = struct.unpack_from("<III", data, offset + 88)
        table = offset + 128 + roads * 32
        base = table + spans * 16
        if roads != spans or base + total * 48 > stop:
            raise ValueError("Invalid road table")
        consumed = 0
        for index in range(spans):
            start, length = struct.unpack_from("<I4xI", data, table + index * 16)
            if start != consumed or not 2 <= length <= 255 or start + length > total:
                raise ValueError("Invalid sample span")
            points = []
            for j in range(start, start + length):
                x, z, dx, dy, dz = struct.unpack_from("<f4xf4x3f", data, base + j * 48)
                if not 0.1 < math.hypot(dx, dy, dz) < 60 or not math.isfinite(x + z):
                    raise ValueError("Invalid road sample")
                points.append((x-dx, z-dz, x+dx, z+dz))
            keep = {0, length-1}
            simplify(points, 0, length-1, keep)
            output.append(len(keep))
            for j in sorted(keep):
                output.extend(struct.pack("<4f", *points[j]))
            consumed += length
            retained += len(keep)
        if consumed != total:
            raise ValueError("Incomplete road table")
        samples += total
        strips += spans
        offset = stop + 16
    if offset != end + 16 or not strips:
        raise ValueError("Incomplete OWBS")
    print(strips, "strips", samples, "samples", retained, "retained")
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--media", type=Path, required=True)
    data = (parser.parse_args().media / "Tracks/Hendrix/extras/hendrix_00.owbs").read_bytes()
    print("SHA256", hashlib.sha256(data).hexdigest())
    surface = extract(data)
    target = Path(__file__).resolve().parents[2] / "flutter_app/assets/map_fh5/hendrix_surface.bin"
    temporary = target.with_suffix(".tmp")
    temporary.write_bytes(surface)
    temporary.replace(target)
