"""Protocol checks for the built Lean executable and comparison harness."""

import json
import subprocess
import unittest
from unittest.mock import patch

from impact_cases import branches, diamond, request, target
from impact_compare import BLOOD, CODES, LEAN, encode, mismatch, reduce_case


class Checker(unittest.TestCase):
    def single(self, data, expected):
        p = subprocess.run(LEAN[:1], input=data, check=False, capture_output=True)
        self.assertEqual(p.returncode, CODES[expected["verdict"]], p.stderr)
        self.assertEqual(json.loads(p.stdout), expected)

    def test_fixture(self):
        for case, oracle in diamond():
            self.single(json.dumps(case, indent=2).encode(), oracle)

    def test_refusals(self):
        empty = {"affected": [], "path": []}
        invalid = dict(verdict="invalid", **empty)
        for data in [b"", b"{", b"{}", b'{"graph":null}', b"{}{}"]:
            self.single(data, invalid)
        self.single(encode([request([], ["missing"])]), dict(verdict="unknown", **empty))

    def test_merge(self):
        cases = list(branches())
        p = subprocess.run(LEAN, input=encode(cases), check=False, capture_output=True)
        self.assertEqual(p.returncode, 1)
        results = [json.loads(line) for line in p.stdout.splitlines()]
        self.assertEqual([r["verdict"] for r in results], ["proved"] * 3 + ["refuted"])
        self.assertEqual(results[-1]["path"], ["formatter", "parser", "compiler"])

    def test_order_and_status(self):
        rows = [
            target("a", ["x", "y"]),
            target("b", ["y"]),
            target("c", [], ["b"]),
            target("z", [], ["b", "a"]),
        ]
        case = request(rows, ["y", "x"], ["b", "a"])
        good = {"verdict": "refuted", "affected": ["a", "b", "c", "z"], "path": ["a", "z"]}
        self.single(encode([case]), good)
        self.assertEqual(mismatch(case, dict(good, path=["b", "c"]), good, {}), "path")
        bogus = dict(good, path=["a", "c"])
        self.assertEqual(mismatch(case, bogus, bogus, {}), "path.edge")
        p = subprocess.run(
            LEAN, input=encode([case, request([]), request([], ["x"])]), check=False, capture_output=True
        )
        self.assertEqual(p.returncode, 2)
        self.assertEqual(len(p.stdout.splitlines()), 3)
        self.assertEqual(subprocess.run(LEAN, input=b"", check=False, capture_output=True).returncode, 2)

    def test_reduction(self):
        case = request([target("a"), target("b")], [], ["b"])

        def injected(command, data, count):
            fail = command == BLOOD and b'"name":"a"' in data
            return [{"verdict": "unknown" if fail else "proved", "affected": [], "path": []}]

        with patch("impact_compare.run", side_effect=injected):
            self.assertEqual(reduce_case(case, "verdict"), request([target("a")]))


if __name__ == "__main__":
    unittest.main()
