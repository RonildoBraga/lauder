#!/usr/bin/env python3
"""Verify saved house-lighting source, outputs and numeric controls without Blender."""
import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from contract import verify

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", type=Path)
    args = parser.parse_args()
    verify(directory=args.directory)
    print("House lighting: source, complete geometry, candle GI and zero-bounce control verified")
