"""Reuse the proven room bake's numeric and Cycles helpers without changing its contract."""
import importlib.util
from pathlib import Path
import sys


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, file)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


ROOM = Path(__file__).resolve().parent.parent / "room-comparison"
numeric = load("_house_room_numeric", ROOM / "validate.py")


def cycles_helpers():
    # The older script imports its local validate module. Supply that exact module
    # only during loading; its functions retain the correct module reference.
    paths, previous = list(sys.path), sys.modules.get("validate")
    try:
        sys.modules["validate"] = numeric
        return load("_house_room_cycles", ROOM / "bake.py")
    finally:
        sys.path[:] = paths
        if previous is None:
            sys.modules.pop("validate", None)
        else:
            sys.modules["validate"] = previous
