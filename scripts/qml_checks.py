"""Qt syntax checks and focused checks for executable DataSource conventions."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
from pathlib import Path


def find_qmllint() -> str | None:
    # CI selects a specific Qt 6 installation. Respect an explicit override
    # even when it is broken, so a missing tool cannot silently pass the job.
    return (
        os.environ.get("QMLLINT")
        or shutil.which("qmllint6")
        or shutil.which("/usr/lib/qt6/bin/qmllint")
        or shutil.which("qmllint")
        or shutil.which("pyside6-qmllint")
    )


def lint_qml(paths: list[Path]) -> list[str]:
    if not paths:
        return ["No QML files found to verify"]
    tool = find_qmllint()
    if not tool:
        if os.environ.get("CI"):
            return ["Qt 6 qmllint is required in CI"]
        print("  [skip] Qt 6 qmllint unavailable. Set QMLLINT to its executable to enable syntax checks.")
        return []

    try:
        proc = subprocess.run(
            [tool, "--ignore-settings", "--json", "-", *map(str, paths)],
            capture_output=True, text=True, timeout=60,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return [f"Cannot run qmllint: {exc}"]

    # A missing optional KDE import can make a file's 'success' false even
    # with exit code 0. Syntax errors can be reported as warnings on Qt 6.12.
    errors = []
    try:
        files = json.loads(proc.stdout)["files"]
        for file in files:
            for issue in file["warnings"]:
                if issue.get("id") == "syntax" or issue["type"] in ("error", "critical", "fatal"):
                    errors.append(
                        f"{file['filename']}:{issue.get('line', 0)}:{issue.get('column', 0)}: "
                        f"{issue['message']}"
                    )
        if len(files) != len(paths):
            errors.append(f"qmllint reported on {len(files)} of {len(paths)} input files")
    except (ValueError, KeyError, TypeError, AttributeError) as exc:
        errors.append(f"Invalid qmllint JSON report: {exc}")
    if proc.returncode and not errors:
        errors.append(f"qmllint failed with exit code {proc.returncode}")
    if not proc.stdout.strip() and proc.stderr.strip():
        errors.append(proc.stderr.strip()[:1000])
    if not errors:
        print(f"  [ok] qmllint checked {len(paths)} QML files")
    return errors


# Mask comments and quoted strings without shifting offsets or line numbers.
# These policy checks intentionally cover the project's QML idioms. Qt parses syntax.
_NON_CODE = re.compile(
    r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|'
    r"'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`",
    re.DOTALL,
)


def code_only(text: str) -> str:
    return _NON_CODE.sub(lambda m: re.sub(r"[^\n]", " ", m[0]), text)


def check_commands(text: str, path: Path) -> list[str]:
    code = code_only(text)
    if "connectSource" not in code:
        return []

    errors = []

    def report(offset: int, message: str) -> None:
        line = text.count("\n", 0, offset) + 1
        errors.append(f"{path}:{line}: {message}")

    for token in _NON_CODE.finditer(text):
        if token[0].startswith("/"):
            continue
        value = token[0][1:-1]
        if re.search(r"(?:^|\s)#\w+=", value):
            report(token.start(), "Remove unique #tag= suffixes from DataSource commands")
        if re.match(r"^\s*(?:timeout\s+[^;]*?|nohup\s+)?python3\s", value) and not re.match(
            r"^\s*(?:timeout\s+-k\s+[1-9]\d*\s+[1-9]\d*|nohup)\s+python3\s", value
        ):
            report(token.start(), "Bound the Python probe with timeout -k 2 <seconds>")

    for counter in re.finditer(r"\bproperty\s+int\s+_?(?:cmd)?seq\b", code, re.IGNORECASE):
        report(counter.start(), "Use stable DataSource names without a sequence counter")

    for call in re.finditer(r"\b(?:(\w+)\s*\.\s*)?connectSource\s*\(", code):
        # Only consider guards in this function, on the same source. A
        # positive indexOf guard must also name the same command argument.
        owner = call[1] or ""
        target = rf"{owner}\s*\.\s*" if owner else ""
        prefix = rf"\bif\s*\(\s*{target}connectedSources\s*\.\s*"
        before = code[:call.start()].rsplit("function", 1)[-1]
        guarded = re.search(prefix + r"length\s*>\s*0\s*\)\s*(?:\{\s*)?return\b", before)
        args = code[call.end():].split(";", 1)[0]
        name = re.match(r"\s*(\w+)\s*\)", args)
        if name:
            cmd = name[1]
            absent = rf"indexOf\s*\(\s*{cmd}\s*\)\s*===\s*-1\s*\)\s*\{{?\s*$"
            guarded = guarded or re.search(prefix + absent, before)
            # Inspect a named command as well as an inline expression.
            for assignment in re.finditer(rf"\b{cmd}\s*\+?=(?!=)([^;]+)", before):
                args += assignment[1]
        if not guarded:
            report(call.start(), "Guard connectSource() against overlapping calls on the same source")
        if re.search(r"\b(?:Qt\.btoa|JSON\.stringify|Date\.now|Math\.random)\s*\(", args):
            report(call.start(), "Keep changing payloads out of DataSource command strings")
    return errors
