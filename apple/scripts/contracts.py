#!/usr/bin/env python3
"""Check the active declarations shared by Swift and Python.

This reads source declarations only; it does not import app code, execute scripts or need
Blender/Xcode. Asset payloads and export fingerprints have their own existing checks.
"""

import ast
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
#: The production atlas folder. Debug and Release package the same checked families.
SPRITE_ATLAS = "sprites/atlas"
#: The app target's folder-synchronised groups, relative to the project's apple/ folder.
APP_FOLDERS = ["sources", "../" + SPRITE_ATLAS]
#: Each generated family has one manifest and globally unique Bundle resource basenames.
SPRITE_MANIFESTS = (
    "sprites/atlas/mannequin-atlas.json",
    "sprites/atlas/enemies/sentry/sentry-atlas.json",
    "sprites/atlas/environment/house/house-sprites.json",
)


def assignment(root, path, name):
    """A named top-level Python assignment, without executing its module."""
    declarations = []
    for node in ast.parse((root / path).read_text(), filename=path).body:
        if isinstance(node, ast.Assign) and any(
                isinstance(target, ast.Name) and target.id == name for target in node.targets):
            declarations.append(node.value)
    if len(declarations) != 1:
        raise ValueError(f"{path}: expected one {name} declaration; update its contract reader.")
    return declarations[0]


def literal(root, path, name):
    return ast.literal_eval(assignment(root, path, name))


def swift_cases(root, path, name):
    """Raw strings of the top-level cases in a toolchain-formatted enum."""
    source = (root / path).read_text()
    match = re.search(rf"^enum {name}\b[^{{]*\{{(.*?)^\}}", source, re.DOTALL | re.MULTILINE)
    if not match:
        raise ValueError(f"{path}: expected enum {name}; update its contract reader.")
    values = []
    for line in re.findall(r"^  case ([^\n]+)", match[1], re.MULTILINE):
        for item in line.split(","):
            case = re.fullmatch(r'\s*(\w+)(?:\s*=\s*"([^"]+)")?\s*', item)
            if not case:
                raise ValueError(f"{path}: unsupported {name} case; update its contract reader.")
            values.append(case[2] or case[1])
    if not values:
        raise ValueError(f"{path}: no {name} cases found; update its contract reader.")
    return values


def synchronised_folders(project, target):
    """The folder paths a target synchronises, read from the hand-maintained project file."""
    body = re.search(
        rf"^\t\t[0-9A-F]{{24}} /\* {target} \*/ = \{{\n\t\t\tisa = PBXNativeTarget;\n(.*?)^\t\t\}};",
        project, re.MULTILINE | re.DOTALL)
    groups = body and re.search(r"^\t\t\tfileSystemSynchronizedGroups = \(([^)]*)\);$", body[1], re.MULTILINE)
    if not groups:
        raise ValueError(f"project.pbxproj: expected {target}'s synchronised groups; update its contract reader.")
    folders = []
    for identifier in re.findall(r"\b[0-9A-F]{24}\b", groups[1]):
        group = re.search(
            rf"^\t\t{identifier} /\* [^*]+ \*/ = \{{\n\t\t\tisa = PBXFileSystemSynchronizedRootGroup;\n(.*?)^\t\t\}};",
            project, re.MULTILINE | re.DOTALL)
        path = group and re.search(r"^\t\t\tpath = ([^;\n]+);$", group[1], re.MULTILINE)
        if not path:
            raise ValueError(f"project.pbxproj: unreadable synchronised group {identifier}; update its contract reader.")
        folders.append(path[1].strip('"'))
    return folders


def swift_scenarios(root):
    path = "apple/sources/world/Playtest.swift"
    source = (root / path).read_text()
    match = re.search(r"static let scenarios:[^=]+?=\s*\[(.*?)\n\s*\]", source, re.DOTALL)
    entries = re.sub(r"//[^\n]*", "", match[1]) if match else ""
    pattern = r'\(\s*"([^"]+)"\s*,\s*\w+\s*\)'
    names = re.findall(pattern, entries)
    remaining = re.sub(pattern, "", entries).strip(" \n\t,")
    if not names or remaining:
        raise ValueError(f"{path}: expected named scenarios; update its contract reader.")
    return names


def problems(root=ROOT):
    failures = []

    def same(label, actual, expected, ordered=False):
        if len(actual) != len(set(actual)):
            failures.append(f"{label}: duplicate entries.")
        different = list(actual) != list(expected) if ordered else set(actual) != set(expected)
        if different:
            found, wanted = (list(actual), list(expected)) if ordered else (sorted(actual), sorted(expected))
            failures.append(f"{label}: found {found}; expected {wanted}.")

    python_scenarios = literal(root, "apple/scripts/playtest", "SCENARIOS")
    same("Python playtest scenarios/order versus Swift", python_scenarios, swift_scenarios(root),
         ordered=True)

    project = (root / "apple/Lauder.xcodeproj/project.pbxproj").read_text()
    configurations = re.findall(
        r"^\t\t[A-F0-9]+ /\* (Debug|Release) \*/ = \{\n"
        r"\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = \{(.*?)\n\t\t\t\};",
        project, re.MULTILINE | re.DOTALL)
    app = [(name, settings) for name, settings in configurations
           if "PRODUCT_BUNDLE_IDENTIFIER = com.ronildo.lauder;" in settings]
    same("App PNG-preservation configurations", [name for name, _ in app], ["Debug", "Release"])
    for name, settings in app:
        for flag in ("COMPRESS_PNG_FILES", "STRIP_PNG_TEXT"):
            if not re.search(rf"^\s*{flag} = NO;\s*$", settings, re.MULTILINE):
                failures.append(f"App {name}: {flag} must remain NO to preserve validated atlas bytes.")
        if re.search(r"^\s*EXCLUDED_SOURCE_FILE_NAMES\s*=", settings, re.MULTILINE):
            failures.append(f"App {name}: production resource exclusions are not permitted.")
    same("App synchronised folders", synchronised_folders(project, "Lauder"), APP_FOLDERS)

    content = root / "apple/sources/content"
    packaged = [str(path.relative_to(root)) for path in (root / "apple/sources").rglob("*")
                if path.is_file() and (path.suffix in (".usdz", ".wav", ".png", ".rgba16f")
                    or (path.suffix == ".json" and path.is_relative_to(content)))]
    # Both configurations package exactly the registered production payloads.
    packaged += [str(path.relative_to(root)) for path in (root / SPRITE_ATLAS).rglob("*") if path.is_file()]
    same("Preflight assets versus packaged resources",
         literal(root, "apple/scripts/preflight.py", "ASSETS"), packaged)

    sprite_files = []
    for name in SPRITE_MANIFESTS:
        atlas = root / name
        sprite_files.append(name)
        if not atlas.is_file():
            failures.append(f"Sprite manifest is missing: {name}.")
            continue
        try:
            data = json.loads(atlas.read_text())
            pages = data.get("pages") if isinstance(data, dict) else None
        except (OSError, ValueError) as error:
            failures.append(f"Sprite manifest is unreadable: {name}: {error}.")
            continue
        if not isinstance(pages, list) or not pages:
            failures.append(f"Sprite manifest pages must be a nonempty list: {name}.")
            continue
        filenames = []
        for index, page in enumerate(pages):
            filename = page.get("file") if isinstance(page, dict) else None
            expected = f"{atlas.stem}-{index}.png"
            if not isinstance(filename, str) or filename != expected:
                failures.append(f"Sprite manifest page identity: {name}: expected {expected}.")
            if isinstance(filename, str) and Path(filename).name == filename and "\\" not in filename:
                filenames.append(filename)
                sprite_files.append(str((atlas.parent / filename).relative_to(root)))
        same(f"Sprite manifest pages versus PNG resources ({name})", filenames,
             [path.name for path in atlas.parent.glob("*.png")])
    same("Sprite atlas generated files", sprite_files,
         [str(path.relative_to(root)) for path in (root / SPRITE_ATLAS).rglob("*") if path.is_file()])

    basenames = {}
    for name in packaged:
        basenames.setdefault(Path(name).name.casefold(), []).append(name)
    for name, paths in sorted(basenames.items()):
        if len(paths) > 1:
            failures.append(f"Packaged Bundle basename collision ({name}): {sorted(paths)}.")

    wavs = [path.stem for path in (content / "sounds").glob("*.wav")]
    same("CombatSound raw names versus WAV resources",
         swift_cases(root, "apple/sources/world/DuelStage.swift", "CombatSound"), wavs)
    sounds = assignment(root, "apple/scripts/make-sounds.py", "SOUNDS")
    if not isinstance(sounds, ast.Dict):
        raise ValueError("make-sounds.py: expected the SOUNDS dictionary; update its contract reader.")
    same("Generated sounds versus WAV resources", [ast.literal_eval(key) for key in sounds.keys],
         wavs)

    return failures


def main():
    try:
        failures = problems()
    except (OSError, ValueError, SyntaxError, TypeError) as error:
        print(f"Source contract check could not read a declaration: {error}", file=sys.stderr)
        return 1
    if failures:
        print("Source contracts drifted; update the related declarations together:", file=sys.stderr)
        print("\n".join(f"- {failure}" for failure in failures), file=sys.stderr)
        return 1
    print("Duel scenarios, active resources and sound declarations agree.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
