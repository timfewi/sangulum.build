"""Time Sangulum verification of a trusted local Ichnora commit, offline."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time


def git(repo, *args):
    """Keep hook variables and host Git settings out of temporary repositories."""
    env = dict(PATH=os.environ["PATH"], GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null",
               GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
    return subprocess.check_output(
        ["git", "--no-optional-locks", "-C", repo, *args], env=env,
    )


def snapshot(checkout, project):
    """Read tracked sources at HEAD without copying Git state or runtime data."""
    revision = git(checkout, "rev-parse", "HEAD").decode().strip()
    tree = git(checkout, "ls-tree", "-rz", revision, "--",
               "cmd/ichnora", "internal", "go.mod", "go.sum")
    tests = []
    for entry in tree.split(b"\0")[:-1]:
        meta, name = entry.decode().split("\t", 1)
        path = Path(name)
        if name.endswith("_test.go"):
            if path.parent != Path("internal/store"):
                continue
            tests.append(name)
        elif path.suffix not in (".go", ".sql", ".json", ".base64", ".mod", ".sum"):
            continue
        mode, kind, obj = meta.split()
        if kind != "blob" or mode != "100644" or path.is_absolute() or ".." in path.parts:
            raise ValueError(f"unexpected source entry {name!r}")
        dest = project / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(git(checkout, "cat-file", "blob", obj))
    if not tests or not (project / "cmd/ichnora/main.go").is_file():
        raise ValueError("expected Ichnora sources with internal/store tests")
    return revision, sorted(tests)


def prepare(project, tests):
    env = dict(os.environ, GOPROXY="off", GONOPROXY="none", GOVCS="*:off", GOSUMDB="off",
               GOENV="off", GOWORK="off", GOTOOLCHAIN="local", GOFLAGS="")
    modules = {path: path.read_bytes() for path in [project / "go.mod", project / "go.sum"]}
    for command in ("verify", "vendor"):
        subprocess.run(["go", "mod", command], cwd=project, env=env, check=True, stdout=subprocess.DEVNULL)
    if any(path.read_bytes() != expected for path, expected in modules.items()):
        raise RuntimeError("offline vendoring changed the committed Go module files")
    inputs = sorted(p.relative_to(project).as_posix() for p in project.rglob("*") if p.is_file())
    entries = [("test " if name in tests else "") + json.dumps(name) for name in inputs]
    (project / "BUILD.sangulum").write_text(
        'target ichnora {\n    rule "go-program"\n    native ["c", "sqlite3"]\n    entry "./cmd/ichnora"\n'
        f"    inputs [{', '.join(entries)}]\n"
        '    outputs ["build/ichnora"]\n    needs []\n}\n'
    )
    # The Engine needs HEAD. Only the staged files, including uncommitted inputs,
    # should reach each action. Never commit the checkout or vendor tree.
    git(project, "init", "-q")
    git(project, "-c", "user.name=Benchmark", "-c", "user.email=benchmark@example.org",
        "-c", "core.hooksPath=/dev/null", "-c", "maintenance.auto=false",
        "commit", "-q", "--allow-empty", "-m", "Empty benchmark base")


def measure(binary, project, state, case, reason):
    before = time.monotonic()
    reply = subprocess.run(
        [binary, "verify", "ichnora", "--project", project, "--json", "--stats", "--keep-outputs", case],
        env=dict(os.environ, SANGULUM_BUILD_HOME=str(state)), stdout=subprocess.PIPE,
    )
    elapsed = time.monotonic() - before
    if not reply.stdout:
        raise RuntimeError(f"{case} returned no report (exit {reply.returncode})")
    report = json.loads(reply.stdout)
    if reply.returncode or report.get("ok") is not True:
        raise RuntimeError(f"{case} failed with {report.get('error')}")
    build, test = report["actions"]
    expected = "reused" if reason == "cache_hit" else "executed"
    if build["decision"] != expected or build["reason"] != reason:
        raise RuntimeError(f"{case} expected {reason}, got {build['decision']} ({build['reason']})")
    stats = report["stats"]
    invalidated = {
        "cold": [build["id"], test["id"]],
        "test-edit": [test["id"]],
        "sql-edit": [build["id"], test["id"]],
    }.get(case, [])
    if not stats["stored"] or stats["changes"]["invalidated"] != invalidated:
        raise RuntimeError(f"{case} has unexpected invalidation {stats}")
    if case != "cold" and not (stats["sources_reused"] and stats["order_reused"]
                               and stats["changes"]["reverse_reused"]):
        raise RuntimeError(f"{case} discarded the previous plan")
    counts = test["tests"]
    if (test["decision"] != "executed" or test["reason"] != "tests_always_run"
            or counts["cached"] or counts["failed"] or not counts["executed"]
            or counts["passed"] != counts["executed"]):
        raise RuntimeError(f"expected fresh passing tests, got {counts}")
    path = state / "outputs" / case / "build/ichnora"
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if report["artifacts"] != [{"path": "build/ichnora", "sha256": digest}]:
        raise RuntimeError("published executable and verification report disagree")
    print(json.dumps(dict(case=case, seconds=round(elapsed, 3), reason=reason,
                          tests=counts["executed"], sha256=digest, stats=stats)), flush=True)
    return digest


def object_hits(state):
    """Count only objects served by the private preprocessor cache."""
    cache = state / "ccache"
    if not cache.is_dir():
        raise RuntimeError("expected the development shell's private ccache directory")
    result = subprocess.check_output(
        ["ccache", "--print-stats"], text=True,
        env=dict(PATH=os.environ["PATH"], LC_ALL="C", CCACHE_CONFIGPATH="/dev/null",
                 CCACHE_DIR=str(cache)),
    )
    stats = dict(line.split() for line in result.splitlines())
    return int(stats["preprocessed_cache_hit"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout", type=Path, help="trusted local Ichnora repository")
    parser.add_argument("--binary", type=Path, default=Path("build/sangulum"))
    parser.add_argument("--check-ccache", action="store_true",
                        help="also rebuild with only the native object cache warm")
    args = parser.parse_args()
    binary = args.binary.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="sangulum-ichnora-") as directory:
        root = Path(directory).resolve()
        project, state = root / "project", root / "state"
        project.mkdir()
        revision, tests = snapshot(args.checkout, project)
        prepare(project, tests)
        print(json.dumps(dict(revision=revision, test_packages=["internal/store"])), flush=True)

        def verify(case, reason):
            return measure(binary, project, state, case, reason)

        original = verify("cold", "not_indexed")
        if verify("warm", "cache_hit") != original:
            raise RuntimeError("warm build changed the executable")
        with (project / tests[0]).open("a") as stream:
            stream.write("\n// Test-only benchmark edit.\n")
        if verify("test-edit", "cache_hit") != original:
            raise RuntimeError("test edit changed the executable")
        with max((project / "internal/store/migrations").glob("*.sql")).open("a") as stream:
            stream.write("\n-- Embedded benchmark edit.\n")
        edited = verify("sql-edit", "inputs_changed")
        if edited == original:
            raise RuntimeError("the changed migration was not embedded")
        # Force a relink with a warm compiler cache, in this temporary state only.
        (state / "objects" / edited).unlink()
        if verify("relink", "object_unavailable") != edited:
            raise RuntimeError("rebuilding the same inputs changed the executable")
        if args.check_ccache:
            (state / "cgo-cache").rename(root / "previous-go-cache")
            (state / "objects" / edited).unlink()
            before = object_hits(state)
            if verify("go-cold", "object_unavailable") != edited:
                raise RuntimeError("rebuilding with an empty Go cache changed the executable")
            hits = object_hits(state) - before
            if hits <= 0:
                raise RuntimeError("the C compiler reused no objects with an empty Go cache")
            print(json.dumps(dict(c_object_hits=hits)), flush=True)


if __name__ == "__main__":
    main()
