"""What the Apple scripts share before they build: the app's downloaded assets, an iPhone
simulator to run on, and output with private device identifiers masked. scripts/check,
apple/scripts/playtest and apple/scripts/play use it."""

import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
#: Canonical app/image payloads that must exist before Apple tooling runs.
ASSETS = (
    "apple/sources/content/environment/house-pilot-atlas.json",
    "apple/sources/content/environment/house-pilot-atlas.png",
    "apple/sources/content/environment/house-pilot-geometry.json",
    "apple/sources/content/mannequin.json",
    "apple/sources/content/house-level.json",
    "apple/sources/content/candle-pilot.json",
    "apple/sources/content/lighting/room-comparison.json",
    "apple/sources/content/lighting/room-comparison-indirect.rgba16f",
    "apple/sources/content/lighting/house-lighting.json",
    "apple/sources/content/lighting/house-indirect.rgba16f",
    "apple/sources/app/Assets.xcassets/AppIcon.appiconset/AppIcon.png",
    "sprites/atlas/mannequin-atlas.json",
    "sprites/atlas/mannequin-atlas-0.png",
    "sprites/atlas/mannequin-atlas-1.png",
    "sprites/atlas/mannequin-atlas-2.png",
    "sprites/atlas/enemies/sentry/sentry-atlas.json",
    "sprites/atlas/enemies/sentry/sentry-atlas-0.png",
    "sprites/atlas/enemies/sentry/sentry-atlas-1.png",
    "sprites/atlas/enemies/sentry/sentry-atlas-2.png",
    "sprites/atlas/enemies/sentry/sentry-atlas-3.png",
    "sprites/atlas/environment/house/house-sprites.json",
    "sprites/atlas/environment/house/house-sprites-0.png",
    "sprites/atlas/pilots/candle/candle-pilot-atlas.json",
    "sprites/atlas/pilots/candle/candle-pilot-atlas-0.png",
    "apple/sources/content/sounds/strike-block.wav",
    "apple/sources/content/sounds/strike-body.wav",
    "apple/sources/content/sounds/sword-swing.wav",
)
PRIVATE_IDENTIFIER = re.compile(
    r"\b(?:[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}|[0-9a-f]{8}-[0-9a-f]{16})\b",
    re.IGNORECASE,
)
_RUNTIME = re.compile(r"com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+)-(\d+)(?:-(\d+))?")
_LFS_POINTER = b"version https://git-lfs.github.com/spec/v1"


def mask(text):
    """The text with device and session identifiers masked."""
    return PRIVATE_IDENTIFIER.sub("<device-id>", text)


def check_assets():
    """Stop unless every asset is downloaded: neither missing nor a Git LFS pointer."""
    problems = []
    for name in ASSETS:
        path = ROOT / name
        if not path.is_file():
            problems.append(f"{name} (missing)")
            continue
        with path.open("rb") as stream:
            header = stream.read(128)
            if header.startswith(_LFS_POINTER):
                problems.append(f"{name} (Git LFS pointer)")
            elif path.suffix == ".png" and not header.startswith(b"\x89PNG\r\n\x1a\n"):
                problems.append(f"{name} (invalid PNG signature)")
    if problems:
        raise SystemExit(
            "Required app assets are missing or invalid:\n"
            + "\n".join(f"- {problem}" for problem in problems)
            + "\nInstall Git LFS, then run 'git lfs install' and 'git lfs pull' from the "
            "repository root.")


def iphone_simulator():
    """The available iPhone simulator to use: a booted one first, then the newest iOS 27 or later
    runtime, then by name."""
    result = subprocess.run(["xcrun", "simctl", "list", "devices", "available", "--json"],
                            capture_output=True, text=True)
    if result.returncode:
        raise SystemExit(f"Unable to list available iPhone simulators.\n{mask(result.stderr)}")
    candidates = []
    for runtime, devices in json.loads(result.stdout)["devices"].items():
        match = _RUNTIME.fullmatch(runtime)
        if not match:
            continue
        version = tuple(int(value or 0) for value in match.groups())
        if version < (27, 0, 0):
            continue
        for device in devices:
            if device.get("isAvailable") and device["name"].startswith("iPhone"):
                rank = (device["state"] != "Booted", tuple(-value for value in version),
                        device["name"], device["udid"])
                candidates.append((rank, device))
    if not candidates:
        raise SystemExit("Install an iOS 27 or later iPhone simulator runtime in Xcode first.")
    return min(candidates, key=lambda candidate: candidate[0])[1]
