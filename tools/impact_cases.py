"""Deterministic inputs. Only the test harness reads the Diamond expectations."""

import itertools
import json
import random
from copy import deepcopy
from pathlib import Path

SEED = 0x5A09


def target(name, inputs=(), deps=()):
    return {"name": name, "inputs": list(inputs), "deps": list(deps)}


def request(rows, changed=(), allowed=()):
    return {"graph": {"targets": list(rows)}, "changed": list(changed), "allowed_targets": list(allowed)}


def diamond():
    data = json.loads(Path("examples/diamond.json").read_text())
    base = dict(graph=data["base"], **data["obligation"])
    candidate = deepcopy(base)
    edit = data["edit"]
    assert edit["op"] == "add_dependency"
    (row,) = [t for t in candidate["graph"]["targets"] if t["name"] == edit["target"]]
    row["deps"].append(edit["dependency"])
    for key, case in [("base", base), ("candidate", candidate)]:
        oracle = data["expected"][key]
        yield (
            case,
            {"verdict": oracle["verdict"], "affected": oracle["affected"], "path": oracle.get("path", [])},
        )


def regressions():
    a = target("a", ["x"])
    b = target("b", [], ["a"])
    for rows in [
        [target("owner", ["x"]), target("a", [], ["b"]), b],
        [target("a", ["x"], ["a"])],
        [target("a", ["x"], ["missing"])],
        [target("a"), a],
        [target("a", ["x", "x"])],
        [a, target("b", [], ["a", "a"])],
    ]:
        yield request(rows, ["x"]), "invalid"
    for path in ["src", "src/a/b", "src/x"]:
        yield request([target("a", ["src/a"])], ["src/a", path]), "unknown"
    for path in [
        "",
        "/",
        "/x",
        "./x",
        "a/../x",
        "x/",
        "a//x",
        "a\\x",
        "a\nx",
        "-x",
        "x\x00",
        "x\x7f",
        "x\x80",
        "x\x9f",
    ]:
        yield request([target("a", [path])]), "invalid"
        yield request([a], ["missing", path]), "invalid"
    for name in ["", ".hidden", "a/b", "a b", "a:b", "a@b", "1234567890" * 6 + "12345", "é"]:
        yield request([target(name)]), "invalid"
    valid = [target("A.b_9-0", ["x"])]
    yield request(valid, ["x"], ["missing"]), "invalid"
    yield request(valid), "proved"
    yield request([]), "proved"
    yield request([target("A" * 64, ["src/λ"])], ["src/λ"]), "refuted"
    yield (
        request(
            [
                target("parser", ["src/p", "shared"], ["formatter"]),
                target("formatter", ["shared"]),
                target("compiler", [], ["parser"]),
            ],
            ["shared", "shared"],
            ["formatter", "formatter"],
        ),
        "refuted",
    )
    yield request([target("b", [], ["z"]), target("a", ["y", "x"], ["w", "v"])]), "invalid"
    yield request([target("a", ["x", "y"], ["v", "w"]), target("b", [], ["z"])]), "invalid"
    tie = [target("a", ["x", "y"]), target("b", ["y"]), target("c", [], ["b"]), target("z", [], ["b", "a"])]
    for rows in itertools.permutations(tie):
        yield request(rows, ["y", "x"], ["b", "a"]), "refuted"
        reverse = [target(t["name"], reversed(t["inputs"]), reversed(t["deps"])) for t in rows]
        yield request(reverse, ["x", "y"], ["a", "b"]), "refuted"
    yield request([a, b, target("c", [], ["b"]), target("d")], ["x"], ["a", "c"]), "refuted"


def small():
    names = ["d", "a", "c", "b"]
    subsets = [[x for i, x in enumerate(names) if mask >> i & 1] for mask in range(16)]
    for edges in range(64):
        rows = [
            target(name, [name], [names[j] for j in range(i) if edges >> (i * (i - 1) // 2 + j) & 1])
            for i, name in enumerate(names)
        ]
        for changed, allowed in itertools.product(subsets, repeat=2):
            yield request(rows, changed, allowed)


def branches():
    for a, b in itertools.product([False, True], repeat=2):
        yield request(
            [
                target("formatter", ["src/formatter.blood"]),
                target("parser", [], ["formatter"] if a else []),
                target("compiler", [], ["parser"] if b else []),
            ],
            ["src/formatter.blood"],
            ["formatter", "parser"],
        )


def concurrent():
    """Disjoint batches of forward additions with one fixed universe and policy."""
    rng = random.Random(SEED + 1)
    for _ in range(64):
        names = [f"n{i}" for i in range(24)]
        rng.shuffle(names)
        pairs = rng.sample(list(itertools.combinations(names, 2)), 48)
        base, left, right = pairs[:24], pairs[24:36], pairs[36:]
        # Always permit the owners. Vary which consumers can escape.
        policy = names[:2] + rng.sample(names[2:], rng.randint(8, 22))
        for additions in ([], left, right, left + right):
            rows = [target(u, [u], [v for v, w in base + additions if w == u]) for u in names]
            yield request(rows, names[:2], policy)


def random_dags():
    rng = random.Random(SEED)
    for _ in range(256):
        n = rng.randint(2, 60)
        ids = [f"V{i}" for i in range(n)]
        rng.shuffle(ids)
        rows = []
        for i, name in enumerate(ids):
            deps = rng.sample(ids[:i], rng.randint(0, min(i, 7)))
            inputs = [name] + (["shared"] if rng.randrange(3) == 0 else [])
            rows.append(target(name, inputs, deps))
        changes = rng.sample(ids, rng.randint(1, min(n, 5)))
        if any("shared" in row["inputs"] for row in rows):
            changes.append("shared")
        allowed = rng.sample(ids, rng.randint(0, n))
        yield request(rows, changes, allowed)
        shuffled = deepcopy(rows)
        rng.shuffle(shuffled)
        for t in shuffled:
            rng.shuffle(t["deps"])
            rng.shuffle(t["inputs"])
        yield request(shuffled, reversed(changes), reversed(allowed))


def shaped(shape, n):
    rng = random.Random(SEED)
    names = [f"v{i:05}" for i in range(n)]
    rows = []
    for i, name in enumerate(names):
        if not i:
            deps = []
        elif shape == "chain":
            deps = [i - 1]
        elif shape == "wide":
            deps = [0]
        elif shape == "diamonds":
            deps = [[i - 2, i - 1], [i - 1], [i - 2]][i % 3]
        elif shape == "components":
            deps = [i - 1] if i % 10 else []
        elif shape == "sparse":
            deps = rng.sample(range(i), min(3, i))
        elif shape == "dense":
            deps = range(i)
        else:
            raise ValueError(shape)
        rows.append(target(name, [name], [names[d] for d in deps]))
    return request(rows, names[::20] if shape == "components" else names[:1], names[:-1])


def cases():
    for case, oracle in diamond():
        yield "diamond", case, oracle
    for case, verdict in regressions():
        yield "regression", case, {"verdict": verdict}
    for key, group in [
        ("small", small()),
        ("random", random_dags()),
        ("merge", branches()),
        ("concurrent", concurrent()),
    ]:
        for case in group:
            yield key, case, {}
    for shape in ["chain", "wide", "diamonds", "components", "sparse", "dense"]:
        yield shape, shaped(shape, 128 if shape == "dense" else 1000), {}
