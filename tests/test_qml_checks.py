"""Regression tests for the same QML checks used by scripts/verify.py."""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts import qml_checks


class LintTests(unittest.TestCase):
    def test_real_qt_rejects_a_missing_binding(self):
        if not qml_checks.find_qmllint():
            if os.environ.get("CI"):
                self.fail("Install Qt 6 qmllint for CI")
            self.skipTest("qmllint is unavailable")
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "Example.qml"
            path.write_text("import QtQuick\nItem { width: 100 }\n", encoding="utf-8")
            self.assertEqual(qml_checks.lint_qml([path]), [])
            path.write_text("import QtQuick\nItem { width: }\n", encoding="utf-8")
            self.assertIn("Example.qml:2:", "\n".join(qml_checks.lint_qml([path])))

    @patch.dict(os.environ, CI="true")
    @patch.object(qml_checks, "find_qmllint", return_value=None)
    def test_ci_requires_linter(self, _):
        self.assertTrue(qml_checks.lint_qml([Path("Example.qml")]))

    @patch.object(qml_checks, "find_qmllint", return_value="qmllint")
    @patch("subprocess.run")
    def test_tool_failures_and_diagnostic_severity(self, run, _):
        path = Path("Example.qml")
        issue = {"type": "warning", "id": "import", "message": "Missing Plasma module"}
        file = {"filename": str(path), "success": False, "warnings": [issue]}
        proc = subprocess.CompletedProcess([], 0, json.dumps({"files": [file]}), "")
        run.return_value = proc
        self.assertEqual(qml_checks.lint_qml([path]), [])
        proc.returncode = 255
        self.assertTrue(qml_checks.lint_qml([path]))
        proc.returncode = 0
        issue.update(id="syntax", message="Expected token")
        proc.stdout = json.dumps({"files": [file]})
        self.assertTrue(qml_checks.lint_qml([path]))
        proc.stdout = "invalid"
        self.assertTrue(qml_checks.lint_qml([path]))
        run.side_effect = subprocess.TimeoutExpired("qmllint", 60)
        self.assertTrue(qml_checks.lint_qml([path]))


class CommandTests(unittest.TestCase):
    def check(self, snippet):
        return qml_checks.check_commands(snippet, Path("Example.qml"))

    def test_ignore_comments_and_quoted_examples(self):
        self.assertEqual(self.check('''
            /* first
               src.connectSource(cmd) */
            const url = "https://example.org//path"
            const sample = "src.connectSource(cmd)"
            // src.connectSource(other)
            if (src.connectedSources.indexOf(cmd) === -1) {
                src.connectSource(cmd)
            }
        '''), [])

    def test_guard_must_cover_the_right_source_and_command(self):
        call = "src.connectSource(cmd)"
        self.assertEqual(self.check("if (src.connectedSources.length > 0) return;\n" + call), [])
        for guard in ("", "if (other.connectedSources.length > 0) return;",
                      "if (src.connectedSources.indexOf(other) === -1)",
                      "if (src.connectedSources.indexOf(cmd) !== -1)"):
            with self.subTest(guard=guard):
                self.assertTrue(self.check(guard + "\n" + call))

    def test_reject_unbounded_probe_and_named_sequence_command(self):
        guard = "\nif (src.connectedSources.indexOf(cmd) === -1) src.connectSource(cmd)"
        self.assertEqual(self.check('const cmd = "timeout -k 2 10 python3 probe.py"' + guard), [])
        for cmd in ('"python3 probe.py"', '"timeout 0 python3 probe.py"', '"date #seq=" + i',
                    '"echo " + Qt.btoa(note)', '"date " + Date.now()', '"echo " + JSON.stringify(item)'):
            with self.subTest(cmd=cmd):
                self.assertTrue(self.check('const cmd = ' + cmd + guard))

    def test_guards_are_local_to_a_function(self):
        snippet = """
            function valid() {
                if (src.connectedSources.length > 0) return;
                const cmd = makeCommand();
                src.connectSource(cmd);
            }
            function invalid() {
                src.connectSource(cmd);
            }
        """
        self.assertEqual(len(self.check(snippet)), 1)
