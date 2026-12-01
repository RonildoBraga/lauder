#!/usr/bin/env python3
"""Make the library's WAV files from downloaded originals, as sounds/library.json describes them.

Each sound is mixed to mono (an even average of its channels), trimmed of silence at both ends,
resampled to 44.1 kHz, levelled to the manifest's peak, faded over its last 5 ms and written as a
16-bit WAV holding only its format and audio. The script then records both hashes in the manifest.
It needs ffmpeg and ffprobe for decoding; the check that verifies the result needs neither.

    python3 -I -B sounds/scripts/ingest.py --originals .local/sounds/extracted
    python3 -I -B sounds/scripts/ingest.py --originals .local/sounds/extracted --only door-open.wav

--originals holds each download unpacked under its source id, so a sound is found at
<originals>/<source>/<original>.
"""

import argparse
import array
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]
RATE = 44100
PROCESSING = {"trim_start_db": -50, "trim_start_keep_s": 0.005, "trim_end_db": -60,
              "trim_end_keep_s": 0.03, "fade_out_s": 0.005}


def channels_of(path):
    result = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
                             "stream=channels", "-of", "csv=p=0", str(path)],
                            capture_output=True, text=True, check=True)
    return int(result.stdout.strip())


def mixed(path, settings):
    """Decode to trimmed mono float samples at 44.1 kHz."""
    count = channels_of(path)
    downmix = "anull" if count == 1 else "pan=mono|c0=" + "+".join(f"{1 / count:.6g}*c{i}" for i in range(count))
    chain = (f"{downmix},silenceremove=start_periods=1:start_threshold={settings['trim_start_db']}dB:"
             f"start_silence={settings['trim_start_keep_s']},areverse,silenceremove=start_periods=1:"
             f"start_threshold={settings['trim_end_db']}dB:start_silence={settings['trim_end_keep_s']},areverse")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-af", chain, "-ar", str(RATE),
                          "-ac", "1", "-f", "f32le", "-"], capture_output=True, check=True).stdout
    samples = array.array("f")
    samples.frombytes(raw[: len(raw) // 4 * 4])
    if not samples:
        raise SystemExit(f"{path}: nothing left after trimming silence")
    return samples


def write(path, samples, peak_dbfs, fade_s):
    """Fade the end first, then level the faded samples, so a peak inside the fade still lands on target."""
    fade = min(len(samples), max(1, int(RATE * fade_s)))
    faded = [value * ((len(samples) - index) / fade) if index >= len(samples) - fade else value
             for index, value in enumerate(samples)]
    peak = max(abs(value) for value in faded)
    if not peak:
        raise SystemExit(f"{path.name}: silent after the fade")
    gain = 10 ** (peak_dbfs / 20) / peak
    pcm = array.array("h")
    for value in faded:
        pcm.append(max(-32767, min(32767, round(value * gain * 32767))))
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(pcm.tobytes())


def ffmpeg_version():
    first = subprocess.run(["ffmpeg", "-version"], capture_output=True, text=True, check=True).stdout.split()
    return first[2] if len(first) > 2 and first[:2] == ["ffmpeg", "version"] else "unknown"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--originals", required=True, type=Path)
    parser.add_argument("--only", nargs="*", default=None, help="library file names to make; default all")
    args = parser.parse_args()

    manifest_path = ROOT / "sounds/library.json"
    manifest = json.loads(manifest_path.read_text())
    library = ROOT / "sounds/library"
    library.mkdir(exist_ok=True)
    peak_dbfs = manifest["format"]["peak_dbfs"]
    chosen = set(args.only) if args.only is not None else None
    for sound in manifest["sounds"]:
        if chosen is not None and sound["file"] not in chosen:
            continue
        original = args.originals / sound["source"] / sound["original"]
        if not original.is_file():
            raise SystemExit(f"{sound['file']}: original not found at {original}")
        digest = hashlib.sha256(original.read_bytes()).hexdigest()
        if sound.get("original_sha256") and sound["original_sha256"] != digest:
            raise SystemExit(f"{sound['file']}: the original's sha256 differs from the manifest")
        settings = {**PROCESSING, **sound.get("processing", {})}
        target = library / sound["file"]
        write(target, mixed(original, settings), peak_dbfs, settings["fade_out_s"])
        sound["original_sha256"] = digest
        sound["sha256"] = hashlib.sha256(target.read_bytes()).hexdigest()
        print(f"{sound['file']}: {target.stat().st_size} bytes from {sound['source']}/{sound['original']}")
    manifest["tools"] = {"ffmpeg": ffmpeg_version()}
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    sys.dont_write_bytecode = True
    main()
