"""Small bounded RGBA8 PNG I/O for this pilot; no image-library dependency."""
import struct
import zlib
from pathlib import Path

SIGNATURE = b"\x89PNG\r\n\x1a\n"


def read(path, maximum=2048):
    path = Path(path)
    maximum_bytes = 64 * 1024 * 1024
    if path.stat().st_size > maximum_bytes:
        raise ValueError("Oversized PNG payload")
    with path.open("rb") as stream:
        data = stream.read(maximum_bytes + 1)
    if len(data) > maximum_bytes or not data.startswith(SIGNATURE):
        raise ValueError("Missing PNG signature or oversized payload")
    position, compressed, size, ended = 8, bytearray(), None, False
    while position < len(data):
        if position + 12 > len(data):
            raise ValueError("Truncated PNG chunk")
        length = struct.unpack(">I", data[position:position + 4])[0]
        kind = data[position + 4:position + 8]
        end = position + 8 + length
        if end + 4 > len(data):
            raise ValueError("Truncated PNG payload")
        body = data[position + 8:end]
        crc = struct.unpack(">I", data[end:end + 4])[0]
        if zlib.crc32(kind + body) != crc:
            raise ValueError("PNG CRC mismatch")
        if kind == b"IHDR":
            if size is not None or position != 8 or length != 13:
                raise ValueError("Invalid PNG header")
            width, height, depth, colour, compression, filtering, interlace = struct.unpack(">IIBBBBB", body)
            if not (0 < width <= maximum and 0 < height <= maximum) or (depth, colour, compression, filtering, interlace) != (8, 6, 0, 0, 0):
                raise ValueError("Pilot requires bounded non-interlaced RGBA8 PNG")
            size = width, height
        elif kind == b"IDAT":
            if size is None:
                raise ValueError("PNG image before header")
            compressed.extend(body)
        elif kind == b"IEND":
            if length or end + 4 != len(data):
                raise ValueError("Invalid PNG end")
            ended = True
            break
        elif kind[:1].isupper() and kind != b"PLTE":
            raise ValueError("Unsupported PNG critical chunk")
        position = end + 4
    if size is None or not ended or not compressed:
        raise ValueError("Incomplete PNG")
    width, height = size
    stride = width * 4
    expected = (stride + 1) * height
    decoder = zlib.decompressobj()
    try:
        raw = decoder.decompress(compressed, expected + 1)
    except zlib.error as error:
        raise ValueError("Invalid PNG IDAT stream") from error
    if len(raw) != expected or not decoder.eof or decoder.unused_data or decoder.unconsumed_tail:
        raise ValueError("Invalid or unbounded PNG IDAT stream")
    pixels = bytearray(stride * height)
    previous = bytearray(stride)
    for y in range(height):
        start = y * (stride + 1)
        filtering = raw[start]
        row = bytearray(raw[start + 1:start + stride + 1])
        if filtering not in range(5):
            raise ValueError("Unknown PNG row filter")
        if filtering:
            for x in range(stride):
                left = row[x - 4] if x >= 4 else 0
                up = previous[x]
                corner = previous[x - 4] if x >= 4 else 0
                if filtering == 1:
                    prediction = left
                elif filtering == 2:
                    prediction = up
                elif filtering == 3:
                    prediction = (left + up) // 2
                else:
                    p = left + up - corner
                    distances = abs(p - left), abs(p - up), abs(p - corner)
                    prediction = (left, up, corner)[distances.index(min(distances))]
                row[x] = (row[x] + prediction) & 255
        pixels[y * stride:(y + 1) * stride] = row
        previous = row
    return width, height, pixels


def write(path, width, height, pixels):
    if len(pixels) != width * height * 4:
        raise ValueError("RGBA length mismatch")
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    stride = width * 4
    raw = b"".join(b"\x00" + pixels[y * stride:(y + 1) * stride] for y in range(height))
    Path(path).write_bytes(SIGNATURE + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                          + chunk(b"sRGB", b"\x00") + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def alpha_bounds(width, height, pixels, rect=None):
    x0, y0, w, h = rect or (0, 0, width, height)
    xs, ys = [], []
    for y in range(y0, y0 + h):
        row = pixels[(y * width + x0) * 4:(y * width + x0 + w) * 4]
        hits = [x for x, alpha in enumerate(row[3::4]) if alpha]
        if hits:
            xs.extend((hits[0], hits[-1]))
            ys.append(y - y0)
    return [min(xs), min(ys), max(xs) + 1, max(ys) + 1] if xs else None


def bleed(width, height, pixels, steps):
    result = bytearray(pixels)
    for _ in range(steps):
        previous = result
        result = bytearray(previous)
        for y in range(height):
            for x in range(width):
                index = (y * width + x) * 4
                if previous[index + 3] or any(previous[index:index + 3]):
                    continue
                for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                    if 0 <= nx < width and 0 <= ny < height:
                        neighbour = (ny * width + nx) * 4
                        if previous[neighbour + 3] or any(previous[neighbour:neighbour + 3]):
                            result[index:index + 3] = previous[neighbour:neighbour + 3]
                            break
    return result
