"""Integration checks for the bundled fixture.

They need the Sangulum Engine, the environment of `verify` and the programs of `just build`.
SANGULUM_PROGRAMS names another directory with the programs.
"""

import copy
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import evidence

PROGRAMS = Path(os.environ.get("SANGULUM_PROGRAMS", "build")).resolve()

class Plans(unittest.TestCase):
    """The only checks here that need no Engine. `tools/check.sh` runs them."""

    def test_every_target_has_a_plan(self):
        with patch.dict(os.environ, SANGULUM_BUILD=str(PROGRAMS / "sangulum")):
            for target in ("core", "parser", "formatter", "compiler"):
                with self.subTest(target=target):
                    plan = evidence.invoke("fixtures/diamond", target, "plan")
                    self.assertTrue(plan["ok"], plan)
                    self.assertTrue(plan["actions"])

    def test_native_review_covers_compiler_sqlite_and_embedded_inputs(self):
        with tempfile.TemporaryDirectory() as state, patch.dict(
            os.environ, SANGULUM_BUILD=str(PROGRAMS / "sangulum"),
            SANGULUM_ENGINE=str(PROGRAMS / "sangulum"), SANGULUM_BUILD_HOME=state,
        ):
            review = evidence.review(Path("examples/hello-sqlite"), "hello")
        tools = review["toolchain"]
        self.assertIn("SANGULUM_CC", tools)
        self.assertIn("go_setpriv", tools)
        path = os.pathsep.join(os.environ[f"SANGULUM_{name}_V1_PATH"] for name in ("GO", "C"))
        if driver := shutil.which("sangulum-cc", path=path):
            self.assertEqual(tools["cached_compiler"]["path"], driver)
        self.assertIn("sqlite3_header", tools)
        self.assertIn("sqlite3_library", tools)
        self.assertIn("go", tools)
        self.assertNotIn("blood", tools)
        self.assertIn("include/name.h", review["inputs"])
        self.assertIn("message.txt", review["inputs"])

    def test_a_plan_with_c_alone_names_its_tools_in_every_language(self):
        languages = {
            "blood": ('entry "app.main"', ["package.blood", "package.lock"], "app.blood"),
            "go": ('entry "."', ["go.mod", "main.go"], "main_test.go"),
        }
        for language, (entry, files, test) in languages.items():
            with self.subTest(language=language), tempfile.TemporaryDirectory() as folder:
                project = Path(folder) / "project"
                project.mkdir()
                for name in [*files, test, "value.h"]:
                    (project / name).touch()
                (project / "BUILD.sangulum").write_text(
                    f'target app {{ rule "{language}-program" native ["c"] {entry} '
                    f'inputs [{", ".join(json.dumps(name) for name in files)}, test "{test}", "value.h"] '
                    'outputs ["build/app"] needs [] }'
                )
                settings = {
                    "SANGULUM_BUILD": str(PROGRAMS / "sangulum"),
                    "SANGULUM_ENGINE": str(PROGRAMS / "sangulum"),
                    "SANGULUM_BUILD_HOME": str(Path(folder) / "home"),
                }
                with patch.dict(os.environ, settings):
                    review = evidence.review(project, "app")
                self.assertEqual([a["native"] for a in review["plan"]["actions"]], [["c"], ["c"]])
                tools = review["toolchain"]
                self.assertIn(f"{language}_setpriv", tools)
                self.assertEqual("SANGULUM_CC" in tools, language == "go")
                self.assertFalse({"sqlite3_header", "sqlite3_library"} & tools.keys())
                self.assertIn("SANGULUM_C_V1_PATH", review["environment"])
                self.assertIn("value.h", review["inputs"])

    def test_native_tools_belong_to_the_language_that_uses_them(self):
        with tempfile.TemporaryDirectory() as folder:
            paths = {name: Path(folder) / name for name in ("blood", "go", "c")}
            for name, tools in {
                "blood": ("blood", "bash", "env", "git"),
                "go": ("go", "env", "setpriv", "sangulum-cc"),
                "c": ("setpriv", "sangulum-cc"),
            }.items():
                paths[name].mkdir()
                for tool in tools:
                    (paths[name] / tool).touch(0o755)
            compiler = str(paths["blood"] / "blood")
            settings = {
                "SANGULUM_BUILD": compiler, "SANGULUM_ENGINE": compiler, "BLOOD_CC": compiler,
                **{f"SANGULUM_{name.upper()}_V1_PATH": str(path) for name, path in paths.items()},
            }
            with patch.dict(os.environ, settings):
                os.environ.pop("SANGULUM_CC", None)
                mixed = evidence.toolchain({("blood", ("c",)), ("go", ())})
                os.environ["SANGULUM_CC"] = compiler
                native = evidence.toolchain({("go", ()), ("go", ("c",))})
        self.assertEqual(mixed["blood_setpriv"]["path"], str(paths["c"] / "setpriv"))
        self.assertFalse({"SANGULUM_CC", "cached_compiler", "go_setpriv"} & mixed.keys())
        # Like `verify`, look into the directories of the language first.
        self.assertEqual(native["go_setpriv"]["path"], str(paths["go"] / "setpriv"))
        self.assertEqual(native["cached_compiler"]["path"], str(paths["go"] / "sangulum-cc"))


class Workflow(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(dir="build")
        self.addCleanup(folder.cleanup)
        self.project = Path(folder.name) / "diamond"
        shutil.copytree("fixtures/diamond", self.project)
        self.manifest = self.project / "BUILD.sangulum"
        self.lang = PROGRAMS / "sangulum-lang"
        # A state directory for each test, so that none can reuse a build of another one.
        state = tempfile.TemporaryDirectory()
        self.addCleanup(state.cleanup)
        environment = {
            "SANGULUM_BUILD": str(PROGRAMS / "sangulum"),
            "SANGULUM_BUILD_HOME": str(Path(state.name).resolve() / "home"),
        }
        overlay = patch.dict(os.environ, environment)
        overlay.start()
        self.addCleanup(overlay.stop)

    def run_lang(self, *args, data=b"", status=0):
        proc = subprocess.run(
            [self.lang, *args], check=False, input=data, capture_output=True
        )
        self.assertEqual(proc.returncode, status, proc.stderr)
        return proc.stdout

    def approve(self):
        snapshot = evidence.review(self.project, "core")
        return {"version": 1, "id": evidence.identity(snapshot), "snapshot": snapshot}

    def test_success_and_stale_records(self):
        approval = self.approve()
        report = evidence.execute(self.project, "core", approval)
        self.assertEqual(report["status"], "verified", report)
        snapshot = report["snapshot"]
        self.assertEqual(evidence.classify(snapshot, None), "missing_execution")
        with patch.object(
            evidence.subprocess,
            "run",
            return_value=subprocess.CompletedProcess([], 1, b""),
        ):
            self.assertIsNone(evidence.invoke(self.project, "core", "verify"))
        malformed = copy.deepcopy(report["execution"])
        malformed["actions"][1]["tests"]["failed"] = False
        self.assertEqual(evidence.classify(snapshot, malformed), "tests_unproved")
        malformed["artifacts"][0].pop("sha256")
        self.assertEqual(evidence.classify(snapshot, malformed), "invalid_artifacts")
        wrong = copy.deepcopy(report["execution"])
        wrong["artifacts"][0]["sha256"] = "0" * 64
        isolated = copy.deepcopy(snapshot)
        isolated["environment"]["SANGULUM_BUILD_HOME"] = str(self.project.resolve())
        objects = self.project / "objects"
        objects.mkdir()
        self.assertEqual(evidence.classify(isolated, wrong), "artifacts_unavailable")
        (objects / ("0" * 64)).write_bytes(b"unexpected bytes")
        self.assertEqual(evidence.classify(isolated, wrong), "invalid_artifacts")
        cached = copy.deepcopy(report["execution"])
        cached["actions"][0].update(
            decision="reused", reason="cache_hit", exit_code=None
        )
        cached["actions"][1]["tests"] = None
        self.assertEqual(
            evidence.classify(snapshot, cached), "cached_without_fresh_tests"
        )
        cached["actions"][1]["inputs"] = []
        self.assertEqual(evidence.classify(snapshot, cached), "plan_changed")
        changed = copy.deepcopy(snapshot["toolchain"])
        changed["blood"]["sha256"] = "0" * 64
        with patch.object(evidence, "toolchain", return_value=changed):
            result = evidence.execute(self.project, "core", approval)
            self.assertEqual(result["status"], "toolchain_changed")
            self.assertIsNone(result["execution"])
        self.manifest.write_bytes(self.manifest.read_bytes() + b"\n")
        self.assertEqual(
            evidence.execute(self.project, "core", approval)["status"], "review_stale"
        )

    def test_static_pass_then_real_failure(self):
        path = self.project / "src/core.blood"
        source = path.read_text()
        broken = source.replace(
            'assert tokens("")?.is_empty()', 'assert !tokens("")?.is_empty()'
        )
        self.assertNotEqual(source, broken)
        path.write_text(broken)
        policy = {
            "changed": ["src/core.blood"],
            "allowed_targets": ["core", "formatter", "parser", "compiler"],
        }
        result = self.run_lang(
            "impact", self.manifest, data=json.dumps(policy).encode()
        )
        self.assertEqual(json.loads(result)["verdict"], "proved")
        record = evidence.execute(self.project, "core", self.approve())
        self.assertEqual(record["status"], "test_failed", record)


if __name__ == "__main__":
    unittest.main()
