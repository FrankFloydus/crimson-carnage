"""Lightweight guide and Git-index tests in a disposable copy. No network or Codex."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

import guides
import inventory

SOURCE = Path(__file__).resolve().parents[1]


class Guides(unittest.TestCase):
    def test_graph_fallback(self):
        self.assertTrue(any("regression.gd:" in row for row in inventory.lookup(SOURCE, "_init", 50)))
        self.assertTrue(any("TheTithe.tscn" in row for row in inventory.lookup(SOURCE, "butcher.tscn", 12)))
        self.assertIn("integration test", guides.read(SOURCE, "verification#combat"))
        with self.assertRaises(ValueError):
            guides.read(SOURCE, "../docs/current")

    def test_routes(self):
        routes = guides.affected(SOURCE, ["enemies/butcher.tscn", "gameplay/motion.gd"])
        self.assertTrue({"art", "enemies", "animation", "level"} <= set(routes))
        self.assertIn("unmapped", guides.affected(SOURCE, ["new-feature/example.gd"]))

    def test_index_and_receipts(self):
        with tempfile.TemporaryDirectory(prefix="cc-review-") as folder:
            root = Path(folder)
            env = {k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
            env["PYTHONDONTWRITEBYTECODE"] = "1"

            def run(*cmd, fail=None):
                out = subprocess.run(cmd, cwd=root, env=env, encoding="utf-8", errors="replace",
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                if fail:
                    self.assertNotEqual(out.returncode, 0)
                    self.assertIn(fail, out.stdout)
                else:
                    self.assertEqual(out.returncode, 0, out.stdout[-800:])
                return out.stdout

            def cc(*args, **kw):
                return run(sys.executable, "tools/cc.py", *args, **kw)

            # Copy only source-controlled paths, never local environments or receipts.
            tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=SOURCE)
            for name in tracked.decode("utf-8").split("\0"):
                if not name:
                    continue
                target = root / name
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(SOURCE/name, target)
            run("git", "init", "--quiet")
            run("git", "config", "core.hooksPath", ".disabled-test-hooks")
            run("git", "add", ".")
            run("git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                "-c", "commit.gpgsign=false", "commit", "-qm", "Fixture")
            note = root / "README.md"
            with note.open("a", encoding="utf-8") as out:
                out.write("\nLocal draft.\n")
            cc("begin")
            player = root / "player/controller.gd"
            with player.open("a", encoding="utf-8") as out:
                out.write("\n# Verify documentation coverage.\n")
            self.assertIn("combat", cc("impact"))
            cc("finish", fail="--review combat")
            run("git", "add", "player/controller.gd")
            guide = root / "docs/architecture.md"
            original = guide.read_bytes()
            with guide.open("a", encoding="utf-8") as out:
                out.write("\nReviewed the controller in this fixture.\n")
            cc("staged", fail="--review combat")
            run("git", "add", "docs/architecture.md")
            cc("staged")
            guide.write_bytes(original)
            run("git", "add", "docs/architecture.md")
            cc("finish", "--review", "combat", "Comment only. The controller contract did not change.")
            cc("staged")
            with player.open("a", encoding="utf-8") as out:
                out.write("# New revision.\n")
            run("git", "add", "player/controller.gd")
            cc("staged", fail="--review combat")
            self.assertTrue(note.read_text("utf-8").endswith("Local draft.\n"))
            fixture = root / "items/broken.tscn"
            fixture.write_text('[gd_scene format=3]\n[ext_resource type="Script" path="res://gone.gd" id="1"]\n')
            self.assertTrue(any("gone.gd" in e for e in inventory.issues(root)))
            with (root / "gameplay/Roles.tres").open("a", encoding="utf-8") as out:
                out.write("\npistol_body = 123.0\n")
            cc("check", fail="Stale docs/tuning.md")
            cc("sync")
            self.assertIn("123.0", (root / "docs/tuning.md").read_text("utf-8"))


if __name__ == "__main__":
    unittest.main()
