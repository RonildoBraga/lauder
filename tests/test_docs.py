"""Check current Markdown links, and ensure the active tree contains no retired runtime."""
from pathlib import Path
import re
import sys
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
errors = []
files = [ROOT / name for name in ("README.md", "CONTRIBUTING.md", "AGENTS.md")]
files += list((ROOT / "docs").rglob("*.md"))
files += list((ROOT / "blender").rglob("*.md"))
for path in files:
    for match in re.finditer(r"\]\(([^)]+)\)", path.read_text()):
        link = match.group(1).strip("<>")
        if link.startswith(("https://", "http://", "#", "mailto:")):
            continue
        target = (path.parent / unquote(link.split("#")[0])).resolve()
        if not target.exists():
            errors.append(f"{path.relative_to(ROOT)}: missing {link}")
for retired in ("apple", "sprites", "sounds"):
    if (ROOT / retired).exists():
        errors.append(f"Retired active directory remains: {retired}")
if errors:
    print("\n".join(errors), file=sys.stderr)
    sys.exit(1)
print(f"Documentation checks passed ({len(files)} files).")
