#!/usr/bin/env python3
"""Check the imported sound library against its manifest, using Python's standard library only.

Every file in sounds/library is listed in sounds/library.json with its source, licence and hash.
Each file is a 16-bit mono 44.1 kHz PCM WAV holding only its format and audio, levelled to the
manifest's peak, so third-party metadata never reaches the repository.
"""

import hashlib
import json
import math
from pathlib import Path
import re
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]
LICENCES = {"CC0-1.0", "CC-BY-3.0", "CC-BY-4.0"}
ATTRIBUTION = {"CC-BY-3.0", "CC-BY-4.0"}
NAME = re.compile(r"^[a-z0-9][a-z0-9-]*\.wav$")
SHA256 = re.compile(r"^[0-9a-f]{64}$")
DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
LFS_POINTER = b"version https://git-lfs.github.com/spec/v1"
FORMAT = {"channels": 1, "rate": 44100, "bits": 16}
PEAK_TOLERANCE_DB = 0.2


def read_wav(data):
    """Return (format fields, PCM bytes, chunk ids) or raise ValueError for anything but plain PCM."""
    if len(data) < 12 or data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise ValueError("not a RIFF/WAVE file")
    if struct.unpack("<I", data[4:8])[0] != len(data) - 8:
        raise ValueError("RIFF size does not match the file")
    chunks, offset, fmt, pcm = [], 12, None, None
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("truncated chunk header")
        kind, size = data[offset:offset + 4], struct.unpack("<I", data[offset + 4:offset + 8])[0]
        body = data[offset + 8:offset + 8 + size]
        if len(body) != size:
            raise ValueError(f"truncated {kind!r} chunk")
        chunks.append(kind.decode("latin-1"))
        if kind == b"fmt ":
            if size != 16:
                raise ValueError("format chunk is not plain PCM (16 bytes)")
            tag, channels, rate, byte_rate, align, bits = struct.unpack("<HHIIHH", body)
            fmt = {"tag": tag, "channels": channels, "rate": rate, "bits": bits,
                   "byte_rate": byte_rate, "align": align}
        elif kind == b"data":
            pcm = body
        offset += 8 + size + (size & 1)
    if chunks != ["fmt ", "data"]:
        raise ValueError(f"chunks must be exactly fmt and data, found {', '.join(chunks)}")
    return fmt, pcm, chunks


def peak_dbfs(pcm):
    count = len(pcm) // 2
    if not count:
        return -math.inf
    peak = max(abs(value) for value in struct.unpack(f"<{count}h", pcm[:count * 2]))
    return 20 * math.log10(peak / 32767) if peak else -math.inf


def text(value):
    """A field's text, or "" when the field is missing, null or not a string."""
    return value.strip() if isinstance(value, str) else ""


def validate(root=ROOT):
    """Return a list of problems; empty when the library matches its manifest."""
    problems = []
    manifest_path = root / "sounds/library.json"
    library = root / "sounds/library"
    try:
        manifest = json.loads(manifest_path.read_text())
    except (OSError, ValueError) as error:
        return [f"sounds/library.json: cannot read it ({error})"]
    if manifest.get("schema") != 1:
        problems.append("sounds/library.json: schema must be 1")
    target = manifest.get("format", {})
    for key, value in FORMAT.items():
        if target.get(key) != value:
            problems.append(f"sounds/library.json: format.{key} must be {value}")
    peak_target = target.get("peak_dbfs")
    if not isinstance(peak_target, (int, float)) or not -6 <= peak_target <= -0.5:
        problems.append("sounds/library.json: format.peak_dbfs must be a number from -6 to -0.5")
        peak_target = None

    sources = manifest.get("sources", {})
    for source_id, source in sources.items():
        where = f"source {source_id}"
        if source.get("licence") not in LICENCES:
            problems.append(f"{where}: licence {source.get('licence')!r} is not one of {', '.join(sorted(LICENCES))}")
        for key in ("title", "author"):
            if not text(source.get(key)):
                problems.append(f"{where}: {key} is missing")
        for key in ("page", "download"):
            if not text(source.get(key)).startswith("https://"):
                problems.append(f"{where}: {key} must be an https:// address")
        if not SHA256.match(text(source.get("sha256"))):
            problems.append(f"{where}: sha256 of the download is missing or malformed")
        if not DATE.match(text(source.get("retrieved"))):
            problems.append(f"{where}: retrieved must be a YYYY-MM-DD date")
        if source.get("licence") in ATTRIBUTION and not text(source.get("credit")):
            problems.append(f"{where}: a CC BY source needs a credit line")

    sounds = manifest.get("sounds", [])
    names = [text(sound.get("file")) for sound in sounds]
    for name in sorted({name for name in names if names.count(name) > 1}):
        problems.append(f"sound {name or '(unnamed)'}: listed more than once")
    used = set()
    for sound, name in zip(sounds, names):
        where = f"sound {name or '(unnamed)'}"
        if not NAME.match(name):
            problems.append(f"{where}: file names are lowercase letters, digits and hyphens, ending .wav")
        if sound.get("source") not in sources:
            problems.append(f"{where}: unknown source {sound.get('source')!r}")
        used.add(sound.get("source"))
        if not text(sound.get("original")):
            problems.append(f"{where}: original (the file's path inside the download) is missing")
        if not text(sound.get("moment")):
            problems.append(f"{where}: moment (where the game uses it) is missing")
        for key in ("original_sha256", "sha256"):
            if not SHA256.match(text(sound.get(key))):
                problems.append(f"{where}: {key} is missing or malformed")
    for source_id in sorted(set(sources) - used):
        problems.append(f"source {source_id}: no sound uses it")

    present = sorted(path.name for path in library.iterdir()) if library.is_dir() else []
    for name in sorted(set(present) - set(names)):
        problems.append(f"sounds/library/{name}: not listed in sounds/library.json")
    for sound, name in zip(sounds, names):
        if not NAME.match(name):
            continue
        path = library / name
        if not path.is_file():
            problems.append(f"sounds/library/{name}: listed but missing")
            continue
        data = path.read_bytes()
        if data.startswith(LFS_POINTER):
            problems.append(f"sounds/library/{name}: a Git LFS pointer; run 'git lfs install' and 'git lfs pull'")
            continue
        if hashlib.sha256(data).hexdigest() != sound.get("sha256"):
            problems.append(f"sounds/library/{name}: sha256 does not match the manifest")
        try:
            fmt, pcm, _ = read_wav(data)
        except ValueError as error:
            problems.append(f"sounds/library/{name}: {error}")
            continue
        if fmt["tag"] != 1 or (fmt["channels"], fmt["rate"], fmt["bits"]) != (1, 44100, 16):
            problems.append(f"sounds/library/{name}: must be 16-bit mono PCM at 44100 Hz")
            continue
        if fmt["byte_rate"] != 88200 or fmt["align"] != 2 or len(pcm) % 2:
            problems.append(f"sounds/library/{name}: inconsistent PCM layout")
            continue
        peak = peak_dbfs(pcm)
        if peak_target is not None and abs(peak - peak_target) > PEAK_TOLERANCE_DB:
            problems.append(f"sounds/library/{name}: peak {peak:.2f} dBFS, expected {peak_target} dBFS")

    if any(source.get("licence") in ATTRIBUTION for source_id, source in sources.items() if source_id in used):
        credits = root / "sounds/CREDITS.md"
        listed = credits.read_text() if credits.is_file() else ""
        for source_id, source in sources.items():
            credit = text(source.get("credit"))
            if source.get("licence") in ATTRIBUTION and credit and credit not in listed:
                problems.append(f"source {source_id}: its credit line is missing from sounds/CREDITS.md")
    return problems


def main():
    problems = validate()
    for problem in problems:
        print(problem, file=sys.stderr)
    if problems:
        raise SystemExit(f"The sound library has {len(problems)} problem(s).")
    count = len(json.loads((ROOT / "sounds/library.json").read_text()).get("sounds", []))
    print(f"The sound library's {count} file(s) match sounds/library.json.")


if __name__ == "__main__":
    main()
