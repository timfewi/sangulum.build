"""Review and execute a Sangulum Build v1 plan in a trusted, quiescent checkout."""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path


def digest(data):
    return hashlib.sha256(data).hexdigest()


def identity(value):
    return digest(json.dumps(value, sort_keys=True, separators=(",", ":")).encode())


def file_id(path):
    with open(path, "rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def toolchain(toolsets):
    """The files that `verify` can use for each toolset, a language with the entries of `native`.

    A run need not use all of them, for example setpriv if another tool can change. They are recorded
    anyway, so that a change to one of them always needs a new approval.
    """
    tools = {key: os.environ[key] for key in ("SANGULUM_BUILD", "SANGULUM_ENGINE")}
    for language, native in sorted(toolsets):
        path = os.environ[f"SANGULUM_{language.upper()}_V1_PATH"]
        if "c" in native:
            path = os.pathsep.join((path, os.environ["SANGULUM_C_V1_PATH"]))
            if guard := shutil.which("setpriv", path=path):
                tools[f"{language}_setpriv"] = guard
        if language == "blood":
            tools["BLOOD_CC"] = os.environ["BLOOD_CC"]
            for name in ("blood", "bash", "env", "git"):
                tools[name] = shutil.which(name, path=path)
        else:
            tools["go"] = shutil.which("go", path=path)
            tools["go_env"] = shutil.which("env", path=path)
            if "c" in native:
                tools["SANGULUM_CC"] = os.environ["SANGULUM_CC"]
                if driver := shutil.which("sangulum-cc", path=path):
                    tools["cached_compiler"] = driver
        if "sqlite3" in native:
            tools["sqlite3_header"] = os.path.join(os.environ["SANGULUM_SQLITE3_INCLUDE"], "sqlite3.h")
            tools["sqlite3_library"] = os.path.join(os.environ["SANGULUM_SQLITE3_LIB"], "libsqlite3.so")
    if any(not tool or not Path(tool).is_absolute() for tool in tools.values()):
        raise ValueError("use absolute tool paths")
    return {key: {"path": tool, "sha256": file_id(tool)} for key, tool in tools.items()}


def invoke(project, target, operation):
    process = subprocess.run(
        [
            os.environ["SANGULUM_BUILD"],
            "--project",
            str(project),
            "--json",
            operation,
            target,
        ],
        check=False,
        stdout=subprocess.PIPE,
        stdin=subprocess.DEVNULL,
    )
    if operation == "verify" and not process.stdout.strip():
        return None
    reply = json.loads(process.stdout)
    if (
        type(reply.get("schema_version")) is not int
        or reply["schema_version"] != 1
        or reply.get("operation") != operation
        or reply.get("ok") is not (process.returncode == 0)
        or reply.get("target") != target
        or not reply.get("actions")
    ):
        raise ValueError("inconsistent Build response")
    return reply


def review(project, target):
    if not Path(os.environ["SANGULUM_BUILD_HOME"]).is_absolute():
        raise ValueError("use an absolute Build home")
    plan = invoke(project, target, "plan")
    if not plan["ok"]:
        raise ValueError("planning failed")
    inputs = set(plan["manifests"])
    for action in plan["actions"]:
        inputs.update(action["inputs"])
    for name in inputs:
        if Path(name).is_absolute() or ".." in Path(name).parts:
            raise ValueError("invalid input path")
    toolsets = set()
    for action in plan["actions"]:
        command = action["command"]
        if command[0] not in ("blood", "go"):
            raise ValueError("unsupported toolchain in plan")
        toolsets.add((command[0], tuple(action.get("native", []))))
    programs = {name for language, native in toolsets for name in (language, *native)}
    keys = ["SANGULUM_BUILD_HOME"]
    if "blood" in programs:
        keys.extend(["SANGULUM_BLOOD_V1_PATH", "BLOOD_STD_STORE", "BLOOD_TOOLCHAIN_AUTO", "BLOOD_CPU"])
    if "go" in programs:
        keys.append("SANGULUM_GO_V1_PATH")
    if "c" in programs:
        keys.append("SANGULUM_C_V1_PATH")
    if "sqlite3" in programs:
        keys.extend(["SANGULUM_SQLITE3_INCLUDE", "SANGULUM_SQLITE3_LIB"])
    environment = {key: os.environ.get(key) for key in keys}
    return {
        "version": 1,
        "plan": plan,
        "toolchain": toolchain(toolsets),
        "environment": environment,
        "inputs": {name: file_id(project / name) for name in sorted(inputs)},
    }


def classify(snapshot, report):
    if report is None:
        return "missing_execution"
    plan = snapshot["plan"]
    if (
        type(report.get("schema_version")) is not int
        or report["schema_version"] != 1
        or report.get("operation") != "verify"
        or report.get("target") != plan["target"]
    ):
        return "invalid_execution"
    actual = report.get("actions", [])
    if not isinstance(actual, list) or len(actual) != len(plan["actions"]):
        return "invalid_execution"
    outputs = []
    for expected, action in zip(plan["actions"], actual):
        if not isinstance(action, dict) or any(
            action.get(k) != v for k, v in expected.items()
        ):
            return "plan_changed"
        outputs.extend(expected["outputs"])
    if report.get("ok") is False:
        if any(a["kind"] == "test" and a.get("decision") == "failed" for a in actual):
            return "test_failed"
        return "execution_failed"
    if report.get("ok") is not True:
        return "invalid_execution"
    reused = False
    fresh = True
    tested = False
    for action in actual:
        if action.get("exit_code") is not None and type(action["exit_code"]) is not int:
            return "invalid_execution"
        if action["kind"] == "build":
            decision = action.get("decision")
            if decision in ("reused", "joined") and action.get("exit_code") is None:
                reused = True
            elif decision != "executed" or action.get("exit_code") != 0:
                return "invalid_execution"
        elif action["kind"] == "test":
            tested = True
            tests = action.get("tests") or {}
            fresh &= (
                action.get("decision") == "executed"
                and action.get("exit_code") == 0
                and action.get("reason") == "tests_always_run"
                and isinstance(tests, dict)
                and all(
                    type(tests.get(k)) is int
                    for k in ("executed", "passed", "failed", "cached")
                )
                and tests["executed"] > 0
                and tests.get("passed") == tests["executed"]
                and tests.get("failed") == 0
                and tests.get("cached") == 0
            )
        else:
            return "invalid_execution"
    artifacts = report.get("artifacts", [])
    if (
        not isinstance(artifacts, list)
        or any(
            not isinstance(a, dict)
            or not isinstance(a.get("path"), str)
            or not isinstance(a.get("sha256"), str)
            for a in artifacts
        )
        or sorted(a["path"] for a in artifacts) != sorted(outputs)
        or any(not re.fullmatch("[0-9a-f]{64}", a["sha256"]) for a in artifacts)
    ):
        return "invalid_artifacts"
    # Build v1 is trusted to associate output paths with digests. Check the
    # bytes independently while they are available in its local object store.
    home = snapshot["environment"]["SANGULUM_BUILD_HOME"]
    if not home or not Path(home).is_absolute():
        return "artifacts_unavailable"
    for artifact in artifacts:
        expected_id = artifact["sha256"]
        path = Path(home) / "objects" / expected_id
        try:
            if path.is_symlink() or not path.is_file():
                return "artifacts_unavailable"
            if file_id(path) != expected_id:
                return "invalid_artifacts"
        except OSError:
            return "artifacts_unavailable"
    if not tested or not fresh:
        return "cached_without_fresh_tests" if reused else "tests_unproved"
    return "verified"


def execute(project, target, approved):
    current = review(project, target)
    if approved.get("version") != 1 or approved.get("id") != identity(
        approved["snapshot"]
    ):
        raise ValueError("invalid approval record")
    if identity(current) != approved["id"]:
        status = (
            "toolchain_changed"
            if current["toolchain"] != approved["snapshot"]["toolchain"]
            else "review_stale"
        )
        return {"version": 1, "status": status, "snapshot": current, "execution": None}
    report = invoke(project, target, "verify")
    status = classify(current, report)
    if identity(review(project, target)) != approved["id"]:
        status = "review_changed_during_execution"
    return {
        "version": 1,
        "id": approved["id"],
        "status": status,
        "snapshot": current,
        "execution": report,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("review", "execute"))
    parser.add_argument("project", type=Path)
    parser.add_argument("target")
    args = parser.parse_args()
    if args.operation == "review":
        snapshot = review(args.project, args.target)
        print(
            json.dumps(
                {"version": 1, "id": identity(snapshot), "snapshot": snapshot}, indent=2
            )
        )
        return 0
    record = execute(args.project, args.target, json.load(sys.stdin))
    print(json.dumps(record, sort_keys=True))
    return 0 if record["status"] == "verified" else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, KeyError, ValueError, TypeError, AttributeError) as error:
        print(f"execution evidence unavailable: {error}", file=sys.stderr)
        sys.exit(2)
