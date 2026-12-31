"""Offline regression tests for the search for file lists, in a repository of their own."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

LIST = '// Sources.\n\nsource "a.blood"\n'


class Lists(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / "tools").mkdir()
        shutil.copy(Path(__file__).with_name("lists.sh"), self.root / "tools")
        self.git("init", "-q")
        self.write("src/a.files", LIST)

    def git(self, *args):
        environment = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        subprocess.run(["git", *args], cwd=self.root, env=environment, check=True)

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        self.git("add", "--", name)

    def run_tool(self):
        # A relative path, for which `cd` consults CDPATH and prints where it went.
        kept = {"GIT_LITERAL_PATHSPECS"}
        environment = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") or k in kept}
        return subprocess.run(
            ["tools/lists.sh"],
            cwd=self.root,
            env={**environment, "CDPATH": "."},
            capture_output=True,
            text=True,
            timeout=20,
        )

    def assert_refused(self, message):
        result = self.run_tool()
        self.assertEqual(result.returncode, 1, result)
        self.assertIn(message, result.stderr)

    def test_only_tracked_lists_are_printed(self):
        self.write("b.files", 'test"b_tests.blood"')
        self.write("c.files", 'source\n"c.blood"\n')
        (self.root / "data.files").write_text("nobody added this")
        result = self.run_tool()
        self.assertEqual((result.returncode, result.stdout), (0, "b.files\0c.files\0src/a.files\0"))
        with mock.patch.dict(os.environ, GIT_LITERAL_PATHSPECS="1"):
            self.assertEqual(self.run_tool().stdout, result.stdout)

    def test_names_that_a_tool_could_misread_are_refused(self):
        for name in ("-draft.files", "two\nlines.files", "a b.files"):
            with self.subTest(name=name):
                self.write(name, LIST)
                self.assert_refused("rename the list")
                self.git("rm", "-qf", "--", name)

    def test_a_manifest_is_no_list(self):
        for text in ('target a {\n    inputs [\n    test "a.blood",\n]\n}\n', "// empty\n", "sources"):
            with self.subTest(text=text):
                self.write("src/b.files", text)
                self.assert_refused("src/b.files is no list")

    def test_links_and_special_files_are_refused(self):
        real = self.root / "src"
        listed = real / "a.files"
        listed.rename(real / "real")
        for make in (lambda: listed.symlink_to("real"), lambda: os.mkfifo(listed), lambda: None):
            make()
            self.assert_refused("src/a.files must be a regular file")
            listed.unlink(missing_ok=True)
        (real / "real").rename(listed)
        real.rename(self.root / "other")
        real.symlink_to("other")
        self.assert_refused("src/a.files must be a regular file")


if __name__ == "__main__":
    unittest.main()
