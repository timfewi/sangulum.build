"""Compare the two compiled implementations on identical line-delimited JSON."""

import itertools
import json
import os
import subprocess
import sys
import tempfile
import time
from collections import Counter
from copy import deepcopy

from impact_cases import SEED, cases, shaped

LEAN = ["proof/.lake/build/bin/impact-check", "--batch"]
BLOOD = ["build/impact-batch"]
CODES = {"proved": 0, "refuted": 1, "invalid": 2, "unknown": 2}


def encode(batch):
    return "".join(json.dumps(case, separators=(",", ":")) + "\n" for case in batch).encode()


def decode(command, code, output, count):
    results = [json.loads(line) for line in output.splitlines()]
    if len(results) != count:
        raise ValueError(f"{command} returned {len(results)} records for {count} requests")
    for i, record in enumerate(results):
        if not isinstance(record, dict) or record.get("verdict") not in tuple(CODES):
            raise ValueError(f"{command} returned an invalid verdict at batch offset {i}")
        for key in ("path", "affected"):
            if not isinstance(record.get(key), list) or not all(isinstance(v, str) for v in record[key]):
                raise ValueError(f"{command} returned an invalid {key} at batch offset {i}")
    expected = max(CODES[r["verdict"]] for r in results) if command == LEAN else 0
    if code != expected:
        raise ValueError(f"{command} exited {code}, expected {expected}")
    return results


def run(command, data, count):
    result = subprocess.run(command, input=data, check=False, capture_output=True)
    if result.stderr:
        raise ValueError(result.stderr[:1024].decode(errors="replace"))
    return decode(command, result.returncode, result.stdout, count)


def mismatch(case, blood, lean, expected):
    for field in ("verdict", "affected", "path"):
        if blood[field] != lean[field]:
            return field
        if field in expected and lean[field] != expected[field]:
            return "oracle." + field
    path = lean["path"]
    affected = lean["affected"]
    if sorted(set(affected)) != affected:
        return "affected.order"
    if lean["verdict"] in ("unknown", "invalid") and affected:
        return "refusal"
    if lean["verdict"] != "refuted":
        return "unexpected.path" if path else None
    # Exact equality above checks length and the full lexicographic choice against Lean.
    rows = {row["name"]: row for row in case["graph"]["targets"]}
    if not path or not set(path) <= set(affected) or not set(path) <= rows.keys():
        return "path.vertices"
    if not set(rows[path[0]]["inputs"]).intersection(case["changed"]):
        return "path.owner"
    if path[-1] in case["allowed_targets"]:
        return "path.endpoint"
    if any(v not in rows[u]["deps"] for v, u in itertools.pairwise(path)):
        return "path.edge"
    return None


def reduce_case(case, reason):
    """Greedily delete declarations and query items while preserving a disagreement."""
    if reason.startswith("oracle."):
        return case
    for field in ("targets", "changed", "allowed_targets"):
        current = case["graph"]["targets"] if field == "targets" else case[field]
        for i in reversed(range(min(len(current), 32))):
            candidate = deepcopy(case)
            if field == "targets":
                name = candidate["graph"]["targets"].pop(i)["name"]
                for row in candidate["graph"]["targets"]:
                    row["deps"] = [v for v in row["deps"] if v != name]
                candidate["allowed_targets"] = [v for v in candidate["allowed_targets"] if v != name]
            else:
                candidate[field].pop(i)
            data = encode([candidate])
            try:
                issue = mismatch(candidate, run(BLOOD, data, 1)[0], run(LEAN, data, 1)[0], {})
            except (OSError, ValueError):
                continue
            if issue == reason:
                case = candidate
    return case


def compare():
    counts = Counter()
    verdicts = Counter()
    start = time.perf_counter()
    for batch in itertools.batched(cases(), 1024):
        data = encode(case for _, case, _ in batch)
        try:
            actual = run(BLOOD, data, len(batch))
            reference = run(LEAN, data, len(batch))
        except (OSError, ValueError, KeyError) as err:
            print(json.dumps({"seed": SEED, "batch_start": counts.total(), "error": str(err)}))
            return 1
        for (group, case, expected), blood, lean in zip(batch, actual, reference, strict=True):
            counts[group] += 1
            verdicts[lean["verdict"]] += 1
            reason = mismatch(case, blood, lean, expected)
            if reason:
                print(
                    json.dumps(
                        {
                            "seed": SEED,
                            "index": counts.total() - 1,
                            "group": group,
                            "reason": reason,
                            "request": case,
                            "expected": expected,
                            "lean": lean,
                            "blood": blood,
                            "reduced": reduce_case(case, reason),
                        }
                    )
                )
                return 1
    elapsed = time.perf_counter() - start
    if counts["small"] != 16384:
        raise ValueError("incomplete small graph matrix")
    print(
        json.dumps(
            {
                "seed": SEED,
                "cases": counts.total(),
                "groups": counts,
                "verdicts": verdicts,
                "mismatches": 0,
                "seconds": elapsed,
                "cases_per_second": counts.total() / elapsed,
            }
        )
    )
    return 0


def measure(command, data):
    # wait4 gives one process's peak RSS on Linux, independent of prior samples.
    with tempfile.TemporaryFile() as src, tempfile.TemporaryFile() as dst:
        src.write(data)
        src.seek(0)
        start = time.perf_counter()
        with subprocess.Popen(command, stdin=src, stdout=dst) as proc:
            _, status, usage = os.wait4(proc.pid, 0)
            proc.returncode = os.waitstatus_to_exitcode(status)
        elapsed = time.perf_counter() - start
        dst.seek(0)
        (result,) = decode(command, proc.returncode, dst.read(), 1)
    return result, {"ms": round(elapsed * 1000, 3), "peak_kib": usage.ru_maxrss}


def benchmark():
    for shape in ["chain", "diamonds", "wide", "sparse", "components", "dense"]:
        sizes = [10, 100, 400] if shape == "dense" else [10, 100, 1000, 10000]
        for n in sizes:
            case = shaped(shape, n)
            data = encode([case])
            lean, lm = measure(LEAN, data)
            blood, bm = measure(BLOOD, data)
            reason = mismatch(case, blood, lean, {})
            edges = sum(len(t["deps"]) for t in case["graph"]["targets"])
            print(
                json.dumps(
                    {
                        "shape": shape,
                        "vertices": n,
                        "edges": edges,
                        "changed": len(case["changed"]),
                        "lean": lm,
                        "blood": bm,
                        "mismatch": reason,
                    }
                ),
                flush=True,
            )
            if reason:
                return 1
    return 0


if __name__ == "__main__":
    sys.exit(benchmark() if sys.argv[1:] == ["--benchmark"] else compare())
