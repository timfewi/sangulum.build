"""Compares the reference with the programs in SANGULUM_PROGRAMS, so that no page falls behind them."""

import json
import os
import re
import shlex
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REFERENCE = [ROOT / "docs" / name for name in ("cli.md", "manifest.md", "reuse.md")]
# These need the Engine. The tests of `verify` cover them.
UNTESTED = {"engine", "verify"}
# Build sets these for the commands that it runs, so nobody else has to know them.
INTERNAL = {"SANGULUM_CRATES", "SANGULUM_CRATES_KEY", "SANGULUM_GUARD", "SANGULUM_HELPERS", "SANGULUM_HELPERS_KEY", "SANGULUM_JOBS", "SANGULUM_OUTPUT_DIR"}
# Other programs read these too. Build takes some of them from tables, so the pattern below may not find them.
SHARED = {"BLOOD_CC", "HOME", "NO_COLOR", "PATH", "TERM", "XDG_STATE_HOME"}


def pages():
    names = subprocess.run(
        ["git", "ls-files", "-z", "--", "*.md"],
        cwd=ROOT, check=True, capture_output=True, text=True,
    ).stdout.split("\0")
    return [ROOT / name for name in names if name and (ROOT / name).exists()]


def split(page):
    """The prose of a page and its code blocks as pairs of language and text."""
    prose, blocks, block = [], [], None
    for line in page.read_text(encoding="utf-8").splitlines():
        fence = re.match(r"\s*```(\w*)", line)
        if fence and block is None:
            block = (fence[1], [])
        elif fence:
            blocks.append((block[0], "\n".join(block[1])))
            block = None
        else:
            (prose if block is None else block[1]).append(line)
    return prose, blocks


def anchors(page):
    """The names under which GitHub links to the headings of a page."""
    headings = [line.lstrip("#").strip().lower() for line in split(page)[0] if re.match(r"#+ ", line)]
    return [re.sub(r"[^\w\- ]", "", heading).replace(" ", "-") for heading in headings]


def run(*arguments, text=None):
    program = Path(os.environ["SANGULUM_PROGRAMS"]) / "sangulum"
    done = subprocess.run([program, *arguments], cwd=ROOT, input=text, capture_output=True, text=True, timeout=60)
    return (done.stdout + done.stderr).rstrip("\n")


def commands(overview):
    found = re.findall(r"^  ([a-z_]+)  ", overview, flags=re.M)
    assert found, overview
    return found


def command_of(arguments):
    """The command behind the options that come before it."""
    rest = list(arguments)
    while rest and rest[0].startswith("-"):
        del rest[: 2 if rest[0] in ("--changed", "--keep-outputs", "--project") else 1]
    return rest[0] if rest else ""


def shows(example, answer):
    """Whether `example` is `answer`, except that its lists may leave out objects."""
    if type(example) is not type(answer):
        return False
    if isinstance(example, dict):
        return example.keys() == answer.keys() and all(shows(example[key], answer[key]) for key in example)
    if isinstance(example, list) and example and isinstance(example[0], dict):
        rest = iter(answer)
        return all(any(shows(item, other) for other in rest) for item in example)
    if isinstance(example, list):
        return len(example) == len(answer) and all(map(shows, example, answer))
    return example == answer


class Reference(unittest.TestCase):
    def test_links_lead_to_a_file_and_a_heading(self):
        for page in pages():
            for target in re.findall(r"\]\(([^)\s]+)\)", "\n".join(split(page)[0])):
                if re.match(r"[a-z]+:", target):
                    continue
                name, _, anchor = target.partition("#")
                with self.subTest(page=str(page.relative_to(ROOT)), link=target):
                    file = (page.parent / name).resolve() if name else page
                    self.assertTrue(file.exists())
                    if anchor:
                        self.assertIn(anchor, anchors(file))

    def test_examples_show_the_real_output(self):
        compared = 0
        for page in REFERENCE:
            blocks = split(page)[1]
            for at, (language, text) in enumerate(blocks):
                if language != "console":
                    continue
                for example in re.split(r"^\$ ", text, flags=re.M)[1:]:
                    command, _, expected = example.partition("\n")
                    program, *arguments = shlex.split(command)
                    if program != "sangulum" or command_of(arguments) in UNTESTED:
                        continue
                    with self.subTest(page=page.name, command=command):
                        found = run(*arguments)
                        if expected:
                            self.assertEqual(found, expected.rstrip("\n"))
                        else:
                            language, answer = blocks[at + 1]
                            self.assertEqual(language, "json")
                            self.assertTrue(shows(json.loads(answer), json.loads(found)), found)
                        compared += 1
        self.assertGreater(compared, 10)

    def test_manifests_are_valid_and_formatted(self):
        for page in REFERENCE:
            for language, text in split(page)[1]:
                words = re.findall(r"\w+", re.sub(r"//.*", "", text))
                if language == "sangulum" or words[:1] in (["target"], ["excluded"], ["source"], ["test"]):
                    with self.subTest(page=page.name, manifest=text):
                        self.assertEqual(run("lang", "fmt", text=text + "\n"), text)

    def test_headings_are_unique(self):
        for page in pages():
            # Every version in the changelog has the same headings, and nothing links to them.
            if page.name != "CHANGELOG.md":
                with self.subTest(page=str(page.relative_to(ROOT))):
                    self.assertEqual(sorted(set(anchors(page))), sorted(anchors(page)))

    def test_every_command_error_code_and_variable_is_explained(self):
        reference = "\n".join(page.read_text(encoding="utf-8") for page in REFERENCE)
        language = "\n".join((ROOT / "docs/language" / name).read_text(encoding="utf-8") for name in ("README.md", "WORKFLOW.md"))
        sources = {
            str(file.relative_to(ROOT / "src")): file.read_text(encoding="utf-8")
            for file in (ROOT / "src").rglob("*.blood") if not file.stem.endswith("_tests")
        }
        for command in commands(run("--help")):
            with self.subTest(command=command):
                self.assertIn(command, anchors(REFERENCE[0]))
        for command in commands(run("lang", "--help")):
            with self.subTest(command=f"lang {command}"):
                self.assertRegex(language, rf"(`|sangulum lang ){command}\b")
        for name, text in sources.items():
            for code in re.findall(r'(?:\bproblem\(|\bcode:)\s*"([a-z0-9_]+)"', text):
                with self.subTest(file=name, code=code):
                    self.assertTrue(f"`{code}`" in reference + language)
        reads = r'"(SANGULUM_[A-Z0-9_]+)"|\b(?:var(?:_strict|_bytes)?|read_variable|read_path)\(\s*"([A-Z0-9_]+)"'
        named = {one or other for one, other in re.findall(reads, "\n".join(sources.values()))}
        for variable in (named | SHARED) - INTERNAL:
            with self.subTest(variable=variable):
                self.assertTrue(f"`{variable}`" in reference)


if __name__ == "__main__":
    unittest.main()
