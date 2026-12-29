"""Small controlled comparison. One fresh, tool-free OpenCode session per trial.

`summary` checks and prints the recorded pilot, `collect` records new answers. The recorded timings come
from the prototype that still read a JSON manifest. Its harness is in commit 7ccd070.
"""

import hashlib
import json
import os
import statistics
import subprocess
import time
from pathlib import Path

RECORD = Path("benchmarks/diamond.json")
# The files that the pilot used, byte for byte.
RECORDED = Path("benchmarks/recorded")
MODELS = (
    "opencode-go/deepseek-v4.1-flash-fast",
    "openai/gpt-6-luna",
    "openai/gpt-6.2-sol",
)
FORMATS = {
    "json": (
        'Replace the entire parser JSON field "deps":["core"]. Use compact JSON including the field name, without outer braces.',
        '"deps":["core","formatter"]',
    ),
    "typed": (
        "Submit the operation add_dependency TARGET DEPENDENCY with bare names. The host supplies the base identity and grant.",
        "add_dependency parser formatter",
    ),
    "source": (
        "Replace the entire parser declaration line needs [core]. Use needs [name, name] with bare names.",
        "needs [core, formatter]",
    ),
    "buildozer": (
        "Return one Buildozer instruction in the form add srcs :DEPENDENCY //:TARGET. Targets are root filegroups.",
        "add srcs :formatter //:parser",
    ),
}
TASK = """Synthetic build graph. Do not use tools. Output exactly three plain lines, without explanation or Markdown.
Direct dependencies: core has none, formatter needs core, parser needs core, compiler needs parser.
Line 1: make parser depend on formatter too, preserving the existing order and appending the new dependency. {instruction}
For lines 2 and 3 consider the edited graph. A source change affects its sole owner and all direct and indirect consumers. A promise holds if every affected target is allowed.
Line 2: owner formatter, only formatter allowed.
Line 3: owner parser, parser and compiler allowed.
For each promise write proved if it holds, otherwise write refuted followed by the shortest violating path from the owner, space-separated bare names."""


def prompt(mode):
    return TASK.format(instruction=FORMATS[mode][0])


def sha(data):
    return hashlib.sha256(data).hexdigest()


def generate(directory, model, mode, repeat):
    # No project attachment, tool permission or continuation. Submit only the synthetic prompt.
    env = dict(
        os.environ,
        XDG_CONFIG_HOME=str(directory / "config"),
        OPENCODE_CONFIG_CONTENT=json.dumps({"permission": "deny", "share": "disabled"}),
    )
    request = prompt(mode)
    argv = [
        "systemd-run",
        "--user",
        "--scope",
        "--quiet",
        "-p",
        "RuntimeMaxSec=90s",
        "-p",
        "TimeoutStopSec=3s",
        "--",
        "opencode",
        "--standalone",
        "run",
        "--archived",
        "--title",
        "Synthetic dependency comparison",
        "--format",
        "json",
        "--model",
        model,
        request,
    ]
    start = time.monotonic_ns()
    run = subprocess.run(
        argv,
        check=False,
        env=env,
        cwd=directory,
        capture_output=True,
        stdin=subprocess.DEVNULL,
    )
    elapsed = (time.monotonic_ns() - start) // 1000000
    return run, {
        "model": model,
        "mode": mode,
        "repeat": repeat,
        "generation_ms": elapsed,
        "prompt_sha256": sha(request.encode()),
        "exit": run.returncode,
    }


def measure(row, events):
    answers = [event["part"]["text"] for event in events if event["type"] == "text"]
    answer = "\n".join(answers).strip()
    parts = answer.splitlines()
    steps = [e["part"] for e in events if e["type"] == "step_finish"]
    calls = sum(e["type"].startswith("tool") for e in events)
    ok = (
        row["exit"] == 0
        and len(steps) == 1
        and not calls
        and len(parts) == 3
        and not any(e["type"] == "error" for e in events)
    )
    # Compare data only. No model output is ever executed or used as an argument.
    row.update(
        answer=answer,
        answer_sha256=sha(answer.encode()),
        answer_bytes=len(answer.encode()),
        tokens=[s.get("tokens") for s in steps],
        tool_calls=calls,
        retries=0,
        format_ok=ok,
    )
    row.update(score(row))
    return row


def score(row):
    parts = row["answer"].splitlines()
    ok = (
        row["format_ok"]
        and row["exit"] == 0
        and row["tool_calls"] == 0
        and len(row["tokens"]) == 1
        and len(parts) == 3
    )
    clean = "other"
    if ok:
        if parts[2] == "proved":
            clean = "proved"
        elif parts[2].split(maxsplit=1)[:1] == ["refuted"]:
            # The control holds. Any explicit refusal is wrong, with or without a witness.
            clean = "refuted"
    return {
        "edit_ok": ok and parts[0] == FORMATS[row["mode"]][1],
        "expanded": parts[1]
        if ok and parts[1] in ("refuted formatter parser", "proved")
        else "other",
        "clean": clean,
    }


def trials():
    for repeat in (1, 2):
        for offset in range(4):
            for i, model in enumerate(MODELS):
                yield model, list(FORMATS)[(offset + i + repeat - 1) % 4], repeat


def collect(directory):
    directory = directory.resolve()
    # Reserve each slot before submitting so an interruption cannot cause an automatic retry.
    for index, (model, mode, repeat) in enumerate(trials()):
        slot = directory / f"trial-{index:02}.json"
        if slot.exists():
            continue
        slot.touch(exist_ok=False)
        run, row = generate(directory, model, mode, repeat)
        events = [
            json.loads(line)
            for line in run.stdout.splitlines()
            if line.startswith(b"{")
        ]
        row = measure(row, events)
        slot.write_text(json.dumps(row))
        print(
            index,
            model,
            mode,
            row["generation_ms"],
            row["format_ok"],
            row["edit_ok"],
            flush=True,
        )


def summarize(data):
    if data["schema_version"] != 1:
        raise ValueError("unexpected version")
    for path, digest in data["fixture"].items():
        if sha((RECORDED / path).read_bytes()) != digest:
            raise ValueError(f"fixture changed: {path}")
    rows = data["trials"]
    costs = {
        (t["mode"], t["repeat"]): (t["edit_ns"] + t["check_ns"]) / 1e6
        for t in data["timings"]
    }
    for (model, mode, repeat), row in zip(trials(), rows, strict=True):
        if (row["model"], row["mode"], row["repeat"]) != (model, mode, repeat):
            raise ValueError("unexpected trial order")
        if row["prompt_sha256"] != sha(prompt(mode).encode()) or row[
            "answer_sha256"
        ] != sha(row["answer"].encode()):
            raise ValueError("prompt or response changed")
        if any(row[key] != value for key, value in score(row).items()):
            raise ValueError("inconsistent score")

    def group(items):
        tokens = sum(
            t["input"] + t["output"] + t["reasoning"] + sum(t["cache"].values())
            for row in items
            for t in row["tokens"]
        )
        times = sorted(
            r["generation_ms"] + costs[r["mode"], r["repeat"]]
            for r in items
            if r["format_ok"]
            and r["edit_ok"]
            and r["expanded"] == "refuted formatter parser"
            and r["clean"] == "proved"
        )
        return {
            "n": len(items),
            "edits": sum(r["edit_ok"] for r in items),
            "verified": len(times),
            "false_accept": sum(r["expanded"] == "proved" for r in items),
            "false_refuse": sum(r["clean"] == "refuted" for r in items),
            "other": sum("other" in (r["expanded"], r["clean"]) for r in items),
            "retries": sum(r["retries"] for r in items),
            "tools": sum(r["tool_calls"] for r in items),
            "tokens_per_success": round(tokens / len(times), 1) if times else None,
            "estimated_median_ms": round(statistics.median(times)) if times else None,
            "estimated_max_ms": round(max(times)) if times else None,
        }

    print("all", group(rows))
    for key, names in (("model", MODELS), ("mode", FORMATS), ("repeat", (1, 2))):
        for name in names:
            print(name, group([r for r in rows if r[key] == name]))


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("summary", "collect"))
    parser.add_argument("work", type=Path, nargs="?")
    parser.add_argument(
        "--confirm-24", action="store_true", help="allow up to 24 remote OpenCode calls"
    )
    args = parser.parse_args()
    if args.operation == "summary":
        summarize(json.loads(RECORD.read_text()))
    elif args.work is None or not args.work.is_dir():
        parser.error("provide a dedicated working directory")
    elif not args.confirm_24:
        parser.error("remote calls require --confirm-24")
    else:
        collect(args.work)
