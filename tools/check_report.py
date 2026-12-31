"""Check that no test of this repository is missing from a plan or a verification.

usage: check_report.py plan TARGET...    < PLAN_JSON    prints the test files in order
       check_report.py verify TARGET...  < VERIFY_JSON

The tests are found in src/ and not taken from BUILD.sangulum, whose reader is under test. Only the
files `*_engine_tests.blood` may be absent, because their tests start an Engine themselves.
"""

import json
import re
import sys
from pathlib import Path

TEST = ["blood", "--frozen", "test"]
# The brace tells a test from an entry of a file list in the text of one.
TITLE = re.compile(r'^\s*test\s*"(?:[^"\\\n]|\\.)*"\s*\{', re.MULTILINE)


def inventory():
    """The number of tests in each file that must run without an Engine."""
    counts = {
        str(path): len(TITLE.findall(path.read_text()))
        for path in sorted(Path("src").rglob("*.blood"))
        if not path.name.endswith("_engine_tests.blood")
    }
    return {path: count for path, count in counts.items() if count}


def encode(value):
    """The JSON of a value. Python itself takes `false` and `0.0` for 0."""
    return json.dumps(value, sort_keys=True)


def test_files(action):
    return action["command"][len(TEST) :]


def plan_faults(report, tests, targets):
    if report.get("ok") is not True:
        return [f"the request failed: {report.get('error')}"]
    found = []
    actions = [f"{action['target']}:{action['kind']}" for action in report["actions"]]
    expected = [f"{target}:{kind}" for target in targets for kind in ("build", "test")]
    if sorted(actions) != sorted(expected):
        found.append(f"expected the actions {expected}, found {actions}")
    for action in report["actions"]:
        if action["kind"] == "test" and action["command"][: len(TEST)] != TEST:
            found.append(f"{action['id']} does not run `{' '.join(TEST)}`")
    files = [
        file
        for action in report["actions"]
        if action["kind"] == "test"
        for file in test_files(action)
    ]
    for file in sorted(set(tests) - set(files)):
        found.append(f"no target runs the tests of {file}")
    for file in sorted(set(files)):
        if file not in tests:
            found.append(f"{file} has no test or needs the Engine")
        if files.count(file) > 1:
            found.append(f"{file} is tested more than once")
    return found


def verify_faults(report, tests, targets):
    """Every action must have run afresh, with exactly the tests that its files contain."""
    found = plan_faults(report, tests, targets)
    if found:
        return found
    for action in report["actions"]:
        name = action["id"]
        if action["decision"] != "executed" or encode(action["exit_code"]) != "0":
            found.append(f"{name} was not executed: {action['decision']}")
        elif action["kind"] == "test":
            count = sum(tests[file] for file in test_files(action))
            fresh = {"executed": count, "passed": count, "failed": 0, "cached": 0}
            if encode(action["tests"]) != encode(fresh):
                found.append(f"{name}: expected {fresh}, found {action['tests']}")
    return found


def main():
    operation, *targets = sys.argv[1:]
    report = json.load(sys.stdin)
    check = {"plan": plan_faults, "verify": verify_faults}[operation]
    found = check(report, inventory(), targets)
    for fault in found:
        print(f"error: {fault}", file=sys.stderr)
    if operation == "plan" and not found:
        for action in report["actions"]:
            if action["kind"] == "test":
                print("\n".join(test_files(action)))
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
