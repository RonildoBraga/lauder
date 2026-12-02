#!/usr/bin/env python3
"""Verify the checked sprite tint field and source/producer receipts without Blender."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from contract import verify
import json

if __name__=='__main__':print(json.dumps(verify(),sort_keys=True))
