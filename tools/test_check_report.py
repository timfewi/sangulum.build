"""Offline regression tests for the check of plans and verifications."""

import copy
import unittest

import check_report

TESTS = {"a_tests": 2, "b_tests": 3}


def build(target):
    return {
        "id": f"{target}:build",
        "target": target,
        "kind": "build",
        "command": ["blood", "--frozen", "build", target],
        "decision": "executed",
        "exit_code": 0,
    }


def test(target, file):
    count = TESTS[file]
    return {
        "id": f"{target}:test",
        "target": target,
        "kind": "test",
        "command": ["blood", "--frozen", "test", file],
        "decision": "executed",
        "exit_code": 0,
        "tests": {"executed": count, "passed": count, "failed": 0, "cached": 0},
    }


REPORT = {
    "ok": True,
    "actions": [build("a"), test("a", "a_tests"), build("b"), test("b", "b_tests")],
}


class Report(unittest.TestCase):
    def assert_refused(self, message, edit, check=check_report.verify_faults):
        report = copy.deepcopy(REPORT)
        edit(report["actions"])
        found = check(report, TESTS, ["a", "b"])
        self.assertTrue(any(message in fault for fault in found), found)

    def test_a_complete_report_has_no_fault(self):
        for check in (check_report.plan_faults, check_report.verify_faults):
            self.assertEqual(check(REPORT, TESTS, ["a", "b"]), [])

    def test_a_failed_request_is_refused(self):
        report = {"ok": False, "error": {"code": "cycle"}}
        self.assertEqual(len(check_report.verify_faults(report, TESTS, ["a", "b"])), 1)

    def test_a_missing_action_or_file_is_refused(self):
        plan = check_report.plan_faults
        self.assert_refused("expected the actions", lambda a: a.pop(), plan)
        self.assert_refused("expected the actions", lambda a: a.append(a[0]), plan)
        self.assert_refused(
            "no target runs the tests of b_tests", lambda a: a[3]["command"].pop(), plan
        )
        self.assert_refused(
            "a_tests is tested more than once",
            lambda a: a[3]["command"].append("a_tests"),
            plan,
        )
        self.assert_refused(
            "other has no test", lambda a: a[3]["command"].append("other"), plan
        )

    def test_another_command_is_refused(self):
        for index, value in ((0, "true"), (2, "check")):
            with self.subTest(value=value):
                self.assert_refused(
                    "a:test does not run",
                    lambda a, i=index, v=value: a[1]["command"].__setitem__(i, v),
                )

    def test_a_reused_or_partial_result_is_refused(self):
        for change in ({"decision": "reused"}, {"exit_code": None}, {"exit_code": 0.0}):
            with self.subTest(change=change):
                self.assert_refused(
                    "a:build was not executed", lambda a, c=change: a[0].update(c)
                )
        for field, value in (
            ("failed", 1),
            ("cached", False),
            ("passed", 1),
        ):
            with self.subTest(field=field):
                self.assert_refused(
                    "a:test: expected",
                    lambda a, f=field, v=value: a[1]["tests"].update({f: v}),
                )

    def test_one_target_cannot_make_up_for_another(self):
        def shift(actions):
            actions[1]["tests"].update(executed=5, passed=5)
            actions[3]["tests"].update(executed=0, passed=0)

        self.assert_refused("a:test: expected", shift)
        self.assert_refused("b:test: expected", shift)

    def test_an_entry_of_a_list_is_no_test(self):
        text = 'test "says \\"hi\\"" {\n}\n    test "a_tests.blood",\ntest "b_tests.blood"\n'
        self.assertEqual(len(check_report.TITLE.findall(text)), 1)


if __name__ == "__main__":
    unittest.main()
