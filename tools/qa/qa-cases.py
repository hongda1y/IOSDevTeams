#!/usr/bin/env python3
"""QA test cases: check the Markdown, write the CSV, build the release regression list.

The Markdown files in Docs/QA/<feature>.md are the source; the CSV files are generated from
them, so never edit a CSV by hand. Format (written by the ios-qa-writer agent):

    # QA test cases — Favorites
    Plan: Docs/Plans/favorites.md · Updated: 2026-11-12

    ## Coverage
    | AC | Criterion | Cases |
    |---|---|---|
    | AC1 | Adding a favorite shows it at the top of the list | FAV-001 |

    ## Cases
    ### FAV-001 — Add a favorite from the list
    - **Priority:** P1
    - **Type:** Functional
    - **Area:** Favorites list
    - **Covers:** AC1
    - **Devices:** iPhone iOS 15 · iPhone latest · iPad latest
    - **Automated:** No
    - **Preconditions:** Signed in; at least one favorite
    - **Test data:** Title "Night market"

    **Steps**
    1. Open the Favorites tab.
    2. Tap Add, type the title, tap Save.

    **Expected**
    - The new favorite is first in the list.

Usage (from the project root):
    python3 tools/qa/qa-cases.py check [files…]      validate (default: every Docs/QA/*.md)
    python3 tools/qa/qa-cases.py csv [files…]        validate, then write <file>.csv next to each
    python3 tools/qa/qa-cases.py regression          write Docs/QA/Regression.md and .csv
    python3 tools/qa/qa-cases.py summary [files…]    counts per feature
    python3 tools/qa/qa-cases.py all                 check + csv + regression + summary
Exit code 1 when any file has errors.
"""

from __future__ import annotations

import csv
import datetime as _dt
import pathlib
import re
import sys
from dataclasses import dataclass, field

QA_DIR = pathlib.Path("Docs/QA")
GENERATED = {"Regression.md"}

PRIORITIES = ("P1", "P2", "P3")
TYPES = ("Functional", "Negative", "Edge", "Accessibility", "Localization", "Device",
         "Upgrade", "Performance", "Security")
REQUIRED = ("Priority", "Type", "Area", "Covers", "Devices", "Automated", "Preconditions")
OPTIONAL = ("Test data", "Regression")
NONE_MARKS = {"—", "-", "none", "None", "n/a", "N/A"}

TITLE_RE = re.compile(r"^# QA test cases — (.+?)\s*$")
CASE_RE = re.compile(r"^### ([A-Z]{2,5}-\d{3}) — (.+?)\s*$")
BAD_CASE_RE = re.compile(r"^### ")
FIELD_RE = re.compile(r"^- \*\*(.+?):\*\*\s*(.*?)\s*$")
STEP_RE = re.compile(r"^\d+\.\s+(.*?)\s*$")
BULLET_RE = re.compile(r"^- (.*?)\s*$")
AC_RE = re.compile(r"^AC\d+$")
TEST_ID_RE = re.compile(r"^[A-Za-z0-9_]+/[A-Za-z0-9_]+(\(\))?$")

CSV_COLUMNS = ["ID", "Feature", "Title", "Priority", "Type", "Area", "Covers", "Devices",
               "Automated", "Preconditions", "Test data", "Steps", "Expected",
               "Result", "Tested by", "Date", "Build", "Notes"]


@dataclass
class Case:
    id: str
    title: str
    line: int
    fields: dict[str, str] = field(default_factory=dict)
    steps: list[str] = field(default_factory=list)
    expected: list[str] = field(default_factory=list)

    @property
    def automated(self) -> bool:
        return self.fields.get("Automated", "No") not in ("No", "")

    @property
    def regression(self) -> bool:
        flag = self.fields.get("Regression", "").lower()
        if flag in ("yes", "no"):
            return flag == "yes"
        return self.fields.get("Priority") == "P1"

    def covers(self) -> list[str]:
        raw = self.fields.get("Covers", "")
        return [] if raw in NONE_MARKS else [c.strip() for c in raw.split(",") if c.strip()]


@dataclass
class QAFile:
    path: pathlib.Path
    feature: str = ""
    coverage: dict[str, tuple[str, list[str], int]] = field(default_factory=dict)
    cases: list[Case] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)

    def error(self, line: int, message: str) -> None:
        self.errors.append(f"{self.path}:{line}: {message}")


def parse(path: pathlib.Path) -> QAFile:
    qa = QAFile(path)
    lines = path.read_text(encoding="utf-8").splitlines()
    section = ""
    case: Case | None = None
    block = ""  # "", "steps" or "expected" inside a case

    for number, raw in enumerate(lines, start=1):
        line = raw.rstrip()
        if not qa.feature and (m := TITLE_RE.match(line)):
            qa.feature = m.group(1)
            continue
        if line.startswith("## "):
            section, case, block = line[3:].strip().lower(), None, ""
            continue
        if section == "coverage" and line.startswith("|"):
            cells = [c.strip() for c in line.strip("|").split("|")]
            if len(cells) < 3 or set(cells[0]) <= {"-", ":", " "} or cells[0] == "AC":
                continue
            ac, criterion, cases = cells[0], cells[1], cells[2]
            if not AC_RE.match(ac):
                qa.error(number, f"coverage row '{ac}': AC IDs look like AC1, AC2…")
            if ac in qa.coverage:
                qa.error(number, f"{ac} is listed twice in Coverage")
            ids = [] if cases in NONE_MARKS else [c.strip() for c in cases.split(",") if c.strip()]
            qa.coverage[ac] = (criterion, ids, number)
            continue
        if section != "cases":
            continue
        if m := CASE_RE.match(line):
            case = Case(m.group(1), m.group(2), number)
            qa.cases.append(case)
            block = ""
            continue
        if BAD_CASE_RE.match(line):
            qa.error(number, "case heading must be '### ABC-001 — Title' (em dash)")
            case = None
            continue
        if case is None or not line.strip():
            continue
        if line.strip() == "**Steps**":
            block = "steps"
            continue
        if line.strip() == "**Expected**":
            block = "expected"
            continue
        if block == "" and (m := FIELD_RE.match(line)):
            name, value = m.group(1), m.group(2)
            if name not in REQUIRED + OPTIONAL:
                qa.error(number, f"{case.id}: unknown field '{name}'")
            case.fields[name] = value
            continue
        if block == "steps" and (m := STEP_RE.match(line.strip())):
            case.steps.append(m.group(1))
            continue
        if block == "expected" and (m := BULLET_RE.match(line.strip())):
            case.expected.append(m.group(1))
            continue
        if raw.startswith(("   ", "\t")) and block == "steps" and case.steps:
            case.steps[-1] += " " + line.strip()
            continue
        if raw.startswith(("  ", "\t")) and block == "expected" and case.expected:
            case.expected[-1] += " " + line.strip()
            continue
        qa.error(number, f"{case.id}: unexpected line: {line.strip()[:60]}")

    validate(qa)
    return qa


def validate(qa: QAFile) -> None:
    if not qa.feature:
        qa.error(1, "first heading must be '# QA test cases — <Feature>'")
    if not qa.coverage:
        qa.error(1, "missing '## Coverage' table (| AC | Criterion | Cases |)")
    if not qa.cases:
        qa.error(1, "no cases under '## Cases'")

    prefixes = {c.id.split("-")[0] for c in qa.cases}
    if len(prefixes) > 1:
        qa.error(1, f"one ID prefix per feature, found {', '.join(sorted(prefixes))}")

    seen: dict[str, int] = {}
    for case in qa.cases:
        if case.id in seen:
            qa.error(case.line, f"{case.id} also used on line {seen[case.id]}")
        seen[case.id] = case.line
        for name in REQUIRED:
            if not case.fields.get(name):
                qa.error(case.line, f"{case.id}: missing **{name}:**")
        if (p := case.fields.get("Priority")) and p not in PRIORITIES:
            qa.error(case.line, f"{case.id}: Priority '{p}' — use {', '.join(PRIORITIES)}")
        if (t := case.fields.get("Type")) and t not in TYPES:
            qa.error(case.line, f"{case.id}: Type '{t}' — use one of {', '.join(TYPES)}")
        if (r := case.fields.get("Regression")) and r.lower() not in ("yes", "no"):
            qa.error(case.line, f"{case.id}: Regression is yes or no")
        auto = case.fields.get("Automated", "")
        if auto and auto != "No":
            for test in (t.strip() for t in auto.split(",")):
                if not TEST_ID_RE.match(test):
                    qa.error(case.line, f"{case.id}: Automated '{test}' — use No or Target/testName")
        if not case.steps:
            qa.error(case.line, f"{case.id}: no numbered **Steps**")
        if not case.expected:
            qa.error(case.line, f"{case.id}: no **Expected** bullets")
        for ac in case.covers():
            if not AC_RE.match(ac):
                qa.error(case.line, f"{case.id}: Covers '{ac}' — use AC IDs or —")
            elif ac not in qa.coverage:
                qa.error(case.line, f"{case.id}: covers {ac}, which isn't in the Coverage table")

    for ac, (_, ids, line) in qa.coverage.items():
        if not ids:
            qa.error(line, f"{ac} has no cases")
        for case_id in ids:
            match = next((c for c in qa.cases if c.id == case_id), None)
            if match is None:
                qa.error(line, f"{ac} lists {case_id}, which doesn't exist")
            elif ac not in match.covers():
                qa.error(line, f"{ac} lists {case_id}, but {case_id} doesn't say Covers: {ac}")


def feature_files(args: list[str]) -> list[pathlib.Path]:
    if args:
        return [pathlib.Path(a) for a in args]
    return sorted(p for p in QA_DIR.glob("*.md") if p.name not in GENERATED)


def check(paths: list[pathlib.Path]) -> list[QAFile]:
    files = [parse(p) for p in paths]
    ids: dict[str, pathlib.Path] = {}
    for qa in files:
        for case in qa.cases:
            if case.id in ids and ids[case.id] != qa.path:
                qa.error(case.line, f"{case.id} is also used in {ids[case.id]}")
            ids.setdefault(case.id, qa.path)
    return files


def row(qa_feature: str, case: Case) -> dict[str, str]:
    return {
        "ID": case.id, "Feature": qa_feature, "Title": case.title,
        "Priority": case.fields.get("Priority", ""), "Type": case.fields.get("Type", ""),
        "Area": case.fields.get("Area", ""), "Covers": case.fields.get("Covers", ""),
        "Devices": case.fields.get("Devices", ""), "Automated": case.fields.get("Automated", ""),
        "Preconditions": case.fields.get("Preconditions", ""),
        "Test data": case.fields.get("Test data", ""),
        "Steps": "\n".join(f"{i}. {s}" for i, s in enumerate(case.steps, start=1)),
        "Expected": "\n".join(f"- {e}" for e in case.expected),
        "Result": "", "Tested by": "", "Date": "", "Build": "", "Notes": "",
    }


def write_csv(path: pathlib.Path, rows: list[dict[str, str]]) -> None:
    # UTF-8 with BOM so Excel shows Khmer and other non-Latin text correctly.
    with path.open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=CSV_COLUMNS, quoting=csv.QUOTE_MINIMAL)
        writer.writeheader()
        writer.writerows(rows)


def write_regression(files: list[QAFile]) -> pathlib.Path:
    picked = [(qa.feature, c) for qa in files for c in qa.cases if c.regression]
    today = _dt.date.today().isoformat()
    manual = [(f, c) for f, c in picked if not c.automated]
    out = [
        f"# Release regression — {today}",
        "",
        "Generated by `python3 tools/qa/qa-cases.py regression` from every P1 case (and every case",
        "marked `Regression: yes`) in `Docs/QA/`. Don't edit by hand — edit the feature files.",
        "",
        f"{len(picked)} cases · {len(manual)} manual · {len(picked) - len(manual)} automated",
        "",
        "| ID | Feature | Title | Type | Devices | Automated |",
        "|---|---|---|---|---|---|",
    ]
    for feature, c in picked:
        out.append(f"| {c.id} | {feature} | {c.title} | {c.fields.get('Type', '')} | "
                   f"{c.fields.get('Devices', '')} | {c.fields.get('Automated', '')} |")
    out += ["", "## Manual cases", ""]
    for feature, c in manual:
        out += [f"### {c.id} — {c.title}", f"*{feature}* · {c.fields.get('Type', '')} · "
                f"{c.fields.get('Devices', '')}", "",
                f"Preconditions: {c.fields.get('Preconditions', '')}"]
        if c.fields.get("Test data"):
            out.append(f"Test data: {c.fields['Test data']}")
        out += [""] + [f"{i}. {s}" for i, s in enumerate(c.steps, start=1)]
        out += ["", "Expected:"] + [f"- {e}" for e in c.expected] + [""]
    md = QA_DIR / "Regression.md"
    md.write_text("\n".join(out) + "\n", encoding="utf-8")
    write_csv(QA_DIR / "Regression.csv", [row(f, c) for f, c in picked])
    return md


def summary(files: list[QAFile]) -> None:
    print(f"{'Feature':<22} {'Cases':>5} {'P1':>4} {'P2':>4} {'P3':>4} {'Manual':>7} {'Auto':>5} {'ACs':>4}")
    for qa in files:
        count = lambda p: sum(1 for c in qa.cases if c.fields.get("Priority") == p)  # noqa: E731
        auto = sum(1 for c in qa.cases if c.automated)
        print(f"{qa.feature[:22]:<22} {len(qa.cases):>5} {count('P1'):>4} {count('P2'):>4} "
              f"{count('P3'):>4} {len(qa.cases) - auto:>7} {auto:>5} {len(qa.coverage):>4}")


def main(argv: list[str]) -> int:
    if not argv or argv[0] not in ("check", "csv", "regression", "summary", "all"):
        print(__doc__)
        return 2
    command, args = argv[0], argv[1:]
    paths = feature_files(args if command != "regression" else [])
    if not paths:
        print(f"No QA files in {QA_DIR}/")
        return 1
    files = check(paths)
    errors = [e for qa in files for e in qa.errors]
    for e in errors:
        print(e)
    if errors:
        print(f"{len(errors)} problem(s) — fix the Markdown; no CSV written.")
        return 1
    if command == "check":
        print(f"OK: {sum(len(q.cases) for q in files)} cases in {len(files)} file(s)")
    if command in ("csv", "all"):
        for qa in files:
            out = qa.path.with_suffix(".csv")
            write_csv(out, [row(qa.feature, c) for c in qa.cases])
            print(f"wrote {out}")
    if command in ("regression", "all"):
        print(f"wrote {write_regression(check(feature_files([])))} and Regression.csv")
    if command in ("summary", "all"):
        summary(files)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
