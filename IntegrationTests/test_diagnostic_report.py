#!/usr/bin/env python3
"""Unit tests for IntegrationTests/diagnostic_report.py outcome marker parsing."""

import argparse
import io
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

INTEGRATION_TESTS_DIR = Path(__file__).resolve().parent
if str(INTEGRATION_TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(INTEGRATION_TESTS_DIR))

import diagnostic_report  # noqa: E402


class ReadAppOutcomesTest(unittest.TestCase):
    def test_read_app_outcomes_keeps_only_allowlisted_pair(self) -> None:
        raw_error = 'Failed to retrieve Audience: Error Domain=NSURLErrorDomain Code=-1001 "The request timed out."'
        with tempfile.TemporaryDirectory() as tmpdir:
            outcomes_file = Path(tmpdir) / "integration-outcomes.log"
            outcomes_file.write_text(
                "\n".join(
                    [
                        "INTEGRATION_OUTCOME audience_attempt_1=no_response_0",
                        "INTEGRATION_OUTCOME unknown_key=success",
                        "INTEGRATION_OUTCOME audience=unknown_value",
                        raw_error,
                    ]
                )
                + "\n",
                encoding="utf-8",
            )

            result = diagnostic_report.read_app_outcomes(str(outcomes_file))

        self.assertEqual(
            result,
            {
                "available": True,
                "reason": None,
                "markers": {"audience_attempt_1": "no_response_0"},
            },
        )

    def test_build_report_and_summary_keep_only_allowlisted_pair(self) -> None:
        raw_error = "Error Domain=mParticle Audiences Code=0 UserInfo={detail=raw}"
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            mappings_dir = tmp / "mappings"
            mappings_dir.mkdir()
            outcomes_file = tmp / "integration-outcomes.log"
            outcomes_file.write_text(
                "\n".join(
                    [
                        "INTEGRATION_OUTCOME audience_attempt_1=no_response_0",
                        "INTEGRATION_OUTCOME unknown_key=success",
                        "INTEGRATION_OUTCOME audience=unknown_value",
                        raw_error,
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            args = argparse.Namespace(
                admin_url="http://localhost:8080",
                mappings_dir=str(mappings_dir),
                out=str(tmp / "report.json"),
                stage="verify",
                device_name="iPhone",
                device_id="sim-1",
                app_output=str(outcomes_file),
            )
            fake_env = {
                "runner": {"os": "Darwin", "os_version": "14", "image": "macos", "image_version": "14"},
                "xcode": "Xcode 16",
                "java": "openjdk 21",
                "wiremock": "3.0",
                "simulator": {"name": "iPhone", "runtime_version": "18", "runtime_build": "22A"},
            }
            with mock.patch.object(diagnostic_report, "read_journal", return_value=(None, "stubbed")):
                with mock.patch.object(diagnostic_report, "environment", return_value=fake_env):
                    report = diagnostic_report.build_report(args, {})

        self.assertEqual(
            report["app_outcomes"],
            {
                "available": True,
                "reason": None,
                "markers": {"audience_attempt_1": "no_response_0"},
            },
        )
        summary_out = io.StringIO()
        with redirect_stdout(summary_out):
            diagnostic_report.print_summary(report, "report.json")
        rendered = summary_out.getvalue()
        self.assertIn("App outcomes: audience_attempt_1=no_response_0", rendered)
        self.assertNotIn("unknown_key", rendered)
        self.assertNotIn("unknown_value", rendered)
        self.assertNotIn("UserInfo", rendered)

    def test_read_app_outcomes_handles_empty_and_missing_paths(self) -> None:
        empty_result = diagnostic_report.read_app_outcomes("")
        self.assertFalse(empty_result["available"])
        self.assertEqual(empty_result["markers"], {})

        with tempfile.TemporaryDirectory() as tmpdir:
            missing = Path(tmpdir) / "does-not-exist.log"
            missing_result = diagnostic_report.read_app_outcomes(str(missing))
        self.assertFalse(missing_result["available"])
        self.assertIn("FileNotFoundError", missing_result["reason"])
        self.assertEqual(missing_result["markers"], {})


if __name__ == "__main__":
    unittest.main()
