"""Exercise privacy scrubbing without Blender or writes to authored sources."""

import os
from pathlib import Path
from types import SimpleNamespace
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import privacy


class FixedBuffers:
    """Model a C string assignment that leaves bytes after its terminator untouched."""

    def __init__(self, **fields):
        self._raw = {}
        self._bytes = {name for name, value in fields.items() if isinstance(value, bytes)}
        for name, value in fields.items():
            setattr(self, name, value)

    def __setattr__(self, name, value):
        if name.startswith("_"):
            object.__setattr__(self, name, value)
            return
        raw = self._raw.setdefault(name, bytearray(1024))
        encoded = value if isinstance(value, bytes) else value.encode()
        size = min(len(encoded), len(raw) - 1)
        raw[:size] = encoded[:size]
        raw[size] = 0

    def __getattr__(self, name):
        if name not in self._raw:
            raise AttributeError(name)
        value = bytes(self._raw[name]).split(b"\0", 1)[0]
        return value if name in self._bytes else value.decode()


class Collections(list):
    """Stand in for Blender's iterable datablock collections."""


class PrivacyTests(unittest.TestCase):
    def test_shortening_clears_private_tail_bytes_for_text_and_byte_fields(self):
        for original in ("/private/authoring/long-source-folder", b"/private/authoring/long-source-folder"):
            with self.subTest(kind=type(original).__name__):
                buffer = FixedBuffers(path=original)
                buffer.path = "//" if isinstance(original, str) else b"//"
                self.assertIn(b"authoring", buffer._raw["path"], "fixture must retain stale bytes")
                buffer.path = original
                privacy._overwrite(buffer, "path", "//")
                self.assertEqual(buffer.path, "//" if isinstance(original, str) else b"//")
                self.assertNotIn(b"private", buffer._raw["path"])
                self.assertNotIn(b"authoring", buffer._raw["path"])

    def test_scrub_covers_browsers_relative_sources_and_local_append_history(self):
        for explicit in (True, False):
            with self.subTest(explicit_output_path=explicit):
                browser = FixedBuffers(directory=b"/private/authoring/", filename=b"private-model.blend")
                library = FixedBuffers(filepath="/private/authoring/original.blend")
                object.__setattr__(library, "parent", None)
                nested = SimpleNamespace(filepath="//nested.blend", parent=library)
                image = SimpleNamespace(
                    filepath="/private/authoring/texture.png", filepath_raw="unchanged",
                    library=None, source="FILE", packed_file=None)
                packed = SimpleNamespace(
                    filepath="//packed.png", filepath_raw="packed", library=None,
                    source="FILE", packed_file=object())
                linked = SimpleNamespace(
                    filepath="//linked.png", filepath_raw="linked", library=library,
                    source="FILE", packed_file=None)
                generated = SimpleNamespace(
                    filepath="", filepath_raw="generated", library=None,
                    source="GENERATED", packed_file=None)
                local_history = FixedBuffers(
                    filepath="/private/authoring/appended.blend", id_name="private-object")
                linked_history = FixedBuffers(filepath="//linked.blend", id_name="linked-object")
                local = SimpleNamespace(library=None, library_weak_reference=local_history)
                linked_object = SimpleNamespace(library=library, library_weak_reference=linked_history)
                unset = []

                def unregistered_property(_):
                    raise TypeError("property is not registered")

                data = SimpleNamespace(
                    filepath="/private/authoring/mannequin.blend",
                    screens=Collections([SimpleNamespace(areas=[SimpleNamespace(spaces=[
                        SimpleNamespace(params=browser), SimpleNamespace(params=None)])])]),
                    scenes=Collections([
                        SimpleNamespace(property_unset=unset.append),
                        SimpleNamespace(property_unset=unregistered_property)]),
                    libraries=Collections([library, nested]),
                    images=Collections([image, packed, linked, generated]),
                    objects=Collections([local, linked_object]))
                api = SimpleNamespace(
                    data=data, types=SimpleNamespace(bpy_prop_collection=Collections),
                    path=SimpleNamespace(
                        abspath=lambda path: path,
                        relpath=lambda path, start: "//" + os.path.relpath(path, start)))
                with patch.object(privacy, "bpy", api):
                    privacy.forget_local_paths(data.filepath if explicit else None)

                self.assertEqual((browser.directory, browser.filename), (b"//", b""))
                self.assertEqual(unset, ["lauder_repository"])
                self.assertEqual(library.filepath, "//original.blend")
                self.assertEqual(nested.filepath, "//nested.blend")
                self.assertEqual(image.filepath_raw, "//texture.png")
                self.assertEqual((packed.filepath_raw, linked.filepath_raw, generated.filepath_raw),
                                 ("packed", "linked", "generated"))
                self.assertEqual((local_history.filepath, local_history.id_name), ("", ""))
                self.assertEqual((linked_history.filepath, linked_history.id_name),
                                 ("//linked.blend", "linked-object"))
                for buffer in (browser, library, local_history):
                    for raw in buffer._raw.values():
                        self.assertNotIn(b"private", raw)
                        self.assertNotIn(b"authoring", raw)


if __name__ == "__main__":
    unittest.main()
