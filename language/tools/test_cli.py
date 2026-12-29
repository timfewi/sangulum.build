"""Exercise the built CLI from the language package using only public fixtures."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path

EXAMPLE = Path("examples/build")
MANIFEST = EXAMPLE / "sangulum-build.json"
GRANT = EXAMPLE / "grant.json"


class CommandLine(unittest.TestCase):
    def invoke(self, *args, data=b"", status=0):
        proc = subprocess.run(
            ["build/sangulum-lang", *args], input=data, capture_output=True, timeout=10
        )
        self.assertEqual(proc.returncode, status, (args, proc.stdout, proc.stderr))
        return proc.stdout

    def test_certificate_replay_and_forgery(self):
        record = self.invoke("certificate")
        result = json.loads(self.invoke("verify", data=record, status=1))
        self.assertEqual(result["verdict"], "refuted")
        self.assertEqual(result["path"], ["formatter", "parser"])
        forged = record.replace(b'"refuted"', b'"proved"')
        self.assertNotEqual(record, forged)
        for invalid in [forged, record.rstrip(), record + b"\n", b"x" * 1048577]:
            self.invoke("verify", data=invalid, status=2)

    def test_edit_invalidates_promise_after_merge(self):
        policy = (EXAMPLE / "policy.json").read_bytes()
        before = json.loads(self.invoke("impact", MANIFEST, data=policy))
        self.assertEqual(before["verdict"], "proved")
        base = MANIFEST.read_bytes()
        identity = self.invoke("id", data=base).decode().strip()
        edit = ("add_dependency", identity, "parser", "formatter", GRANT)
        updated = self.invoke(*edit, data=base)
        self.assertEqual(self.invoke(*edit, data=updated, status=2), b"")
        with tempfile.TemporaryDirectory() as work:
            right = Path(work) / "right.json"
            right.write_bytes(updated)
            verdict = self.invoke(
                "merge",
                MANIFEST,
                MANIFEST,
                right,
                right,
                data=(EXAMPLE / "obligations.json").read_bytes(),
                status=1,
            )
        report = json.loads(verdict)
        self.assertEqual(report["verdict"], "refuted")
        left = report["checks"][0]
        self.assertEqual(left["branch"]["verdict"], "proved")
        self.assertEqual(left["merged"]["path"], ["formatter", "parser"])

    def test_wrong_grant_emits_no_candidate(self):
        base = MANIFEST.read_bytes()
        identity = self.invoke("id", data=base).decode().strip()
        output = self.invoke(
            "add_dependency",
            identity,
            "compiler",
            "formatter",
            GRANT,
            data=base,
            status=2,
        )
        self.assertEqual(output, b"")

    def test_source_round_trip(self):
        source = (EXAMPLE / "BUILD.sangulum").read_bytes()
        formatted = self.invoke("fmt", data=b"  " + source)
        self.assertEqual(self.invoke("fmt", data=formatted), formatted)
        lowered = self.invoke("lower", data=formatted)
        self.assertEqual(json.loads(lowered), json.loads(MANIFEST.read_bytes()))
        self.assertEqual(self.invoke("to-source", data=lowered), formatted)

    def test_invalid_input_emits_no_source(self):
        for command, data in [
            ("lower", b"target parser {"),
            ("fmt", b"\xff"),
            ("to-source", b"{}"),
            ("unknown", b""),
        ]:
            with self.subTest(command=command):
                self.assertEqual(self.invoke(command, data=data, status=2), b"")


if __name__ == "__main__":
    unittest.main()
