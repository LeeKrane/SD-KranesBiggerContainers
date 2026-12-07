import os
import re
import struct
import tempfile
import unittest
import zipfile
from unittest import mock

import build


class BuildTests(unittest.TestCase):
    def test_replace_types(self):
        self.assertEqual(build.apply_ops("x", bytes(16), [("f64", 0, 0.0, 10.0)])[:8], struct.pack("<d", 10.0))
        self.assertEqual(build.apply_ops("x", bytes(16), [("i32", 4, 0, 10)])[4:8], struct.pack("<i", 10))
        self.assertEqual(build.apply_ops("x", bytes(16), [("i64", 8, 0, 10)])[8:16], struct.pack("<q", 10))

    def test_insert(self):
        self.assertEqual(build.apply_ops("x", b"abcd", [("insert", 2, b"ZZ")]), b"abZZcd")

    def test_insert_past_end_aborts(self):
        with self.assertRaises(build.BuildError):
            build.apply_ops("x", b"abcd", [("insert", 5, b"Z")])

    def test_mixed_replace_and_insert(self):
        ops = [("i32", 0, 1, 2), ("insert", 4, b"ZZ")]
        self.assertEqual(build.apply_ops("x", struct.pack("<i", 1) + b"ab", ops), struct.pack("<i", 2) + b"ZZab")

    def test_replace_wrong_bytes_aborts(self):
        with self.assertRaises(build.BuildError) as cm:
            build.apply_ops("x", bytes(8), [("i32", 4, 6, 10)])
        message = str(cm.exception)
        self.assertIn("x", message)
        self.assertIn("4", message)
        self.assertIn("6", message)

    def test_hash_mismatch_aborts(self):
        name = next(iter(build.HASHES))
        with self.assertRaises(build.BuildError) as cm:
            build.check_hash(name, b"nope")
        self.assertIn(name, str(cm.exception))

    def test_patch_all_missing_file_aborts(self):
        with self.assertRaises(build.BuildError):
            build.patch_all({})

    def test_apply_ops_order(self):
        checked = 0
        for name, ops in build.PATCHES.items():
            inserts = [op for op in ops if op[0] == "insert"]
            if not inserts:
                continue
            checked += 1
            self.assertIs(ops[-1], inserts[0])
            self.assertEqual(len(inserts), 1)
            self.assertTrue(all(op[1] < inserts[0][1] for op in ops[:-1]))
        self.assertEqual(checked, 2)

    def test_table_grids(self):
        grids = {}
        for name, ops in build.PATCHES.items():
            if not name.endswith(".uexp"):
                continue
            base = name.rsplit("/", 1)[1][:-5]
            kind = base[:2]
            container = re.sub(r"^(DA|BP|SC)_|Pickup$", "", base).replace("MedicalBag", "MedBag")
            news = {op[3] for op in ops if op[0] in ("f64", "i32")}
            grids.setdefault(container, {})[kind] = news
        self.assertEqual(len(grids), 6)
        expected = {"MilitarySecureContainer": {10, 20}, "WeaponsCase": {20}}
        for container, kinds in grids.items():
            self.assertEqual(set(kinds), {"DA", "BP", "SC"}, container)
            for news in kinds.values():
                self.assertEqual({int(v) for v in news}, expected.get(container, {10}), container)

    def test_table_covers_hashes(self):
        self.assertEqual(len(build.HASHES), 36)
        self.assertTrue(set(build.PATCHES) <= set(build.HASHES))
        count = sum(1 for n, ops in build.PATCHES.items() if n.endswith(".uexp") for op in ops if op[0] in ("f64", "i32"))
        self.assertEqual(count, 31)


    def test_main_missing_game_pak(self):
        with tempfile.TemporaryDirectory() as game, tempfile.TemporaryDirectory() as out:
            self.assertEqual(build.main(["--game", game, "--out", out]), 1)
            self.assertEqual(os.listdir(out), [])

    def test_mod_files_skips_selftest(self):
        with tempfile.TemporaryDirectory() as mod:
            for rel in ("enabled.txt", "Scripts/main.lua", "Scripts/selftest.lua", "Scripts/probe.lua", "Scripts/probe_a.lua", "Scripts/probe-a.lua", "Scripts/dev.lua", "Scripts/dev_a.lua", "Scripts/dev-a.lua"):
                os.makedirs(os.path.dirname(os.path.join(mod, rel)), exist_ok=True)
                open(os.path.join(mod, rel), "w").close()
            self.assertEqual(sorted(build.mod_files(mod)), ["Scripts/main.lua", "enabled.txt"])

    def test_install_lua_skips_symlinked_mod_dir(self):
        with tempfile.TemporaryDirectory() as game:
            mods = os.path.join(game, "SurrounDead", "Binaries", "Win64", "ue4ss", "Mods")
            os.makedirs(mods)
            os.symlink(build.MOD_DIR, os.path.join(mods, build.MOD_NAME))
            build.install_lua(game)

    def test_make_zip(self):
        with tempfile.TemporaryDirectory() as tmp:
            mod = os.path.join(tmp, "mod")
            os.makedirs(os.path.join(mod, "Scripts"))
            for rel in ("enabled.txt", "Scripts/main.lua", "Scripts/selftest.lua"):
                open(os.path.join(mod, rel), "w").close()
            pak = os.path.join(tmp, build.PAK_NAME)
            open(pak, "wb").close()
            path = os.path.join(tmp, "x.zip")
            build.make_zip(pak, mod, path)
            with zipfile.ZipFile(path) as z:
                self.assertEqual(sorted(z.namelist()), [build.PAK_NAME, build.MOD_NAME + "/Scripts/main.lua", build.MOD_NAME + "/enabled.txt"])

    def test_main_repak_missing(self):
        with tempfile.TemporaryDirectory() as game, tempfile.TemporaryDirectory() as out:
            pak = os.path.join(game, "SurrounDead", "Content", "Paks", "SurrounDead-Windows.pak")
            os.makedirs(os.path.dirname(pak))
            open(pak, "wb").close()
            with mock.patch.dict(os.environ, {"REPAK": os.path.join(game, "nope")}):
                self.assertEqual(build.main(["--game", game, "--out", out]), 1)
            self.assertEqual(os.listdir(out), [])


if __name__ == "__main__":
    unittest.main()
