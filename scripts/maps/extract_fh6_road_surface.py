"""Read Brio OWBS 2.4 spline controls and transverse vectors for replay."""
import argparse
import hashlib
import math
from pathlib import Path
import struct


def extract(data):
    magic, version, stamp, end, count = struct.unpack_from("<4s4I", data)
    if (magic, version) != (b"FBWO", 0x204) or end + 32 != len(data):
        raise ValueError("Unsupported OWBS format")
    if data[end+16:] != data[:16]:
        raise ValueError("Invalid OWBS trailer")
    offset = 32
    output = bytearray(b"RDS1")
    for _ in range(count):
        tag, revision, source, size = struct.unpack_from("<4s3I", data, offset)
        if (tag, revision, source) != (b"LBWO", version, stamp):
            raise ValueError("Unexpected road block")
        roads, lanes = struct.unpack_from("<II", data, offset + 40)
        stop = offset + size + 16
        if (stop > end or size != 48 + ((roads * 108 + 15) & ~15) + lanes * 96
                or data[stop:stop+16] != data[offset:offset+16]):
            raise ValueError("Invalid road block size or footer")
        for index in range(roads):
            record = struct.unpack_from("<18f", data, offset + 64 + index * 108)
            if not all(map(math.isfinite, record)):
                raise ValueError("Invalid coordinates")
            for start in (12, 15):
                if not 0.1 < math.hypot(*record[start:start+3]) < 60:
                    raise ValueError("Unexpected transverse vector")
            # Retain X/Z of four Bezier controls and both banked half-widths.
            output.extend(struct.pack("<12f", *(v for i, v in enumerate(record) if i % 3 != 1)))
        offset = stop + 16
    if offset != end + 16 or len(output) == 4:
        raise ValueError("Incomplete road surface")
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--media", type=Path, required=True)
    args = parser.parse_args()
    raw = (args.media / "OpenWorld/Brio/Freeroam/Brio_00.owbs").read_bytes()
    surface = extract(raw)
    target = Path(__file__).resolve().parents[2] / "flutter_app/assets/map/brio_surface.bin"
    temporary = target.with_suffix(".tmp")
    temporary.write_bytes(surface)
    temporary.replace(target)
    print("OWBS SHA256", hashlib.sha256(raw).hexdigest(), "segments", (len(surface)-4)//48)
