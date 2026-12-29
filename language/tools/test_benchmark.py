"""Offline regression tests for the one-turn Diamond scorer."""

import unittest

import benchmark


class Scoring(unittest.TestCase):
    def test_clean_verdict_with_and_without_witness(self):
        for line, expected in [
            ("refuted parser compiler", "refuted"),
            ("refuted parser", "refuted"),
            ("refuted", "refuted"),
            ("refutedly", "other"),
            ("proved", "proved"),
        ]:
            with self.subTest(line=line):
                text = (
                    f"add_dependency parser formatter\nrefuted formatter parser\n{line}"
                )
                row = benchmark.measure(
                    {"exit": 0, "mode": "typed"},
                    [
                        {"type": "text", "part": {"text": text}},
                        {"type": "step_finish", "part": {"tokens": {}}},
                    ],
                )
                self.assertEqual(row["clean"], expected)
                self.assertEqual(row["answer"], text)
                self.assertEqual(row["expanded"], "refuted formatter parser")
                self.assertTrue(row["edit_ok"])


if __name__ == "__main__":
    unittest.main()
