"""Integration checks for the reviewed, bundled fixture only."""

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


class Workflow(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(dir="build")
        self.addCleanup(folder.cleanup)
        self.project = Path(folder.name) / "diamond"
        shutil.copytree("examples/build", self.project)
        self.manifest = self.project / "sangulum-build.json"
        self.lang = Path(os.environ.get("LANG_BIN", "build/sangulum-lang")).resolve()

    def run_lang(self, *args, data=b"", status=0):
        proc = subprocess.run(
            [self.lang, *args], check=False, input=data, capture_output=True
        )
        self.assertEqual(proc.returncode, status, proc.stderr)
        return proc.stdout

    def test_plans_and_replay(self):
        before = self.manifest.read_bytes()
        source = (self.project / "BUILD.sangulum").read_bytes()
        targets = json.loads(before)["targets"]
        self.assertEqual(set(targets), {"core", "parser", "formatter", "compiler"})
        lowered = self.run_lang("lower", data=source)
        for target in targets:
            with self.subTest(target=target):
                plan = evidence.invoke(self.project, target, "plan")
                self.assertTrue(plan["ok"], plan)
                self.assertTrue(plan["actions"])
                self.manifest.write_bytes(lowered)
                try:
                    self.assertEqual(plan, evidence.invoke(self.project, target, "plan"))
                finally:
                    self.manifest.write_bytes(before)
        baseline = self.run_lang("id", data=before).decode().strip()
        args = [
            "add_dependency",
            baseline,
            "parser",
            "formatter",
            self.project / "grant.json",
        ]
        candidate = self.run_lang(*args, data=before)
        self.assertEqual(self.run_lang(*args, data=candidate, status=2), b"")
        right = self.project / "right.json"
        right.write_bytes(candidate)
        result = self.run_lang(
            "merge",
            self.manifest,
            self.manifest,
            right,
            right,
            data=(self.project / "obligations.json").read_bytes(),
            status=1,
        )
        self.assertEqual(
            json.loads(result)["checks"][0]["merged"]["path"], ["formatter", "parser"]
        )

    def test_overlapping_owners_cannot_prove_exact_impact(self):
        manifest = json.loads(self.manifest.read_bytes())
        manifest["targets"]["core"]["inputs"].append("src")
        self.manifest.write_text(json.dumps(manifest))
        for args, policy in [
            (["impact", self.manifest], "policy.json"),
            (["merge", *([self.manifest] * 4)], "obligations.json"),
        ]:
            self.assertEqual(
                self.run_lang(
                    *args, data=(self.project / policy).read_bytes(), status=2
                ),
                b"",
            )

    def test_merge_cycle(self):
        base = json.loads(self.manifest.read_bytes())
        left = self.project / "left.json"
        right = self.project / "right.json"
        merged = self.project / "merged.json"
        targets = base["targets"]
        targets["formatter"]["deps"].append("parser")
        left.write_text(json.dumps(base))
        targets["parser"]["deps"].append("formatter")
        merged.write_text(json.dumps(base))
        targets["formatter"]["deps"].pop()
        right.write_text(json.dumps(base))
        reply = json.loads(
            self.run_lang(
                "merge",
                self.manifest,
                left,
                right,
                merged,
                data=(self.project / "obligations.json").read_bytes(),
                status=2,
            )
        )
        self.assertEqual(reply["verdict"], "invalid")
        self.assertEqual(reply["checks"], [])
        for detail in (
            "merged graph",
            "both obligations",
            "added formatter -> parser",
            "added parser -> formatter",
        ):
            self.assertIn(detail, reply["reason"])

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
        path.write_text(
            path.read_text().replace("assert value() == 1", "assert value() == 0")
        )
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
