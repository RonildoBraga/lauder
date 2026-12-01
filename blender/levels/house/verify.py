#!/usr/bin/env python3
"""Check the saved level/export receipt and level semantics without Blender."""
import json
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
from level import verify

if __name__ == "__main__":
    print(json.dumps(verify(), sort_keys=True))
