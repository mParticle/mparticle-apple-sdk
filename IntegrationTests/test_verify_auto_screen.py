#!/usr/bin/env python3
"""Unit tests for IntegrationTests/verify_auto_screen.py."""

import base64
import gzip
import json
import sys
import unittest
from pathlib import Path

INTEGRATION_TESTS_DIR = Path(__file__).resolve().parent
if str(INTEGRATION_TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(INTEGRATION_TESTS_DIR))

import verify_auto_screen  # noqa: E402

TEST_API_KEY = "test-key-0001"


def _config_entry(api_key: str, status: int = 200) -> dict:
    return {
        "request": {"method": "GET", "url": f"/v4/{api_key}/config?av=1.0&sv=0.0.0"},
        "response": {"status": status},
    }


def _events_entry(api_key: str, msgs: list, compressed: bool = False, status: int = 202) -> dict:
    payload = json.dumps({"dt": "h", "msgs": msgs})
    req = {"method": "POST", "url": f"/v2/{api_key}/events"}
    if compressed:
        req["bodyAsBase64"] = base64.b64encode(gzip.compress(payload.encode("utf-8"))).decode("ascii")
    else:
        req["body"] = payload
    return {"request": req, "responseDefinition": {"status": status}}


def _control_msg() -> dict:
    return {"dt": "e", "n": "AutoScreenCheckDone"}


class VerifyAutoScreenTest(unittest.TestCase):
    def test_true_scenario_passes_with_auto_screen_event_and_screen_view_id(self) -> None:
        served = [
            _config_entry(TEST_API_KEY),
            _events_entry(
                TEST_API_KEY,
                [
                    {
                        "dt": "v",
                        "n": "AutoScreenDetailViewController",
                        "attrs": {
                            "is_auto_page_view": "true",
                            "screen_view_id": "11111111-2222-3333-4444-555555555555",
                        },
                    },
                    _control_msg(),
                ],
                compressed=True,
            ),
        ]
        ok, errors, summary = verify_auto_screen.verify_requests(served, "true", TEST_API_KEY)
        self.assertTrue(ok, errors)
        self.assertEqual(summary["auto_screen_events"], 1)
        self.assertEqual(summary["control_events"], 1)

    def test_true_scenario_fails_when_screen_view_id_missing(self) -> None:
        served = [
            _config_entry(TEST_API_KEY),
            _events_entry(
                TEST_API_KEY,
                [
                    {
                        "dt": "v",
                        "n": "AutoScreenDetailViewController",
                        "attrs": {"is_auto_page_view": "true"},
                    },
                    _control_msg(),
                ],
            ),
        ]
        ok, errors, _ = verify_auto_screen.verify_requests(served, "true", TEST_API_KEY)
        self.assertFalse(ok)
        self.assertTrue(any("screen_view_id" in err for err in errors), errors)

    def test_true_scenario_fails_when_screen_view_id_blank(self) -> None:
        served = [
            _config_entry(TEST_API_KEY),
            _events_entry(
                TEST_API_KEY,
                [
                    {
                        "dt": "v",
                        "n": "AutoScreenDetailViewController",
                        "attrs": {"is_auto_page_view": "true", "screen_view_id": "   "},
                    },
                    _control_msg(),
                ],
            ),
        ]
        ok, errors, _ = verify_auto_screen.verify_requests(served, "true", TEST_API_KEY)
        self.assertFalse(ok)
        self.assertTrue(any("screen_view_id" in err for err in errors), errors)

    def test_rejects_non_202_events_and_malformed_msgs(self) -> None:
        non_202 = [
            _config_entry(TEST_API_KEY),
            _events_entry(TEST_API_KEY, [_control_msg()], status=500),
        ]
        ok, errors, _ = verify_auto_screen.verify_requests(non_202, "false", TEST_API_KEY)
        self.assertFalse(ok)
        self.assertTrue(any("non-202" in err for err in errors), errors)

        malformed = [
            _config_entry(TEST_API_KEY),
            _events_entry(TEST_API_KEY, [_control_msg()]),
            {
                "request": {"method": "POST", "url": f"/v2/{TEST_API_KEY}/events", "body": json.dumps({"msgs": "bad"})},
                "responseDefinition": {"status": 202},
            },
        ]
        ok, errors, _ = verify_auto_screen.verify_requests(malformed, "false", TEST_API_KEY)
        self.assertFalse(ok)
        self.assertTrue(any("Failed to parse" in err for err in errors), errors)

        bad_item = [
            _config_entry(TEST_API_KEY),
            _events_entry(TEST_API_KEY, [_control_msg(), "not-a-dict"]),
        ]
        ok, errors, _ = verify_auto_screen.verify_requests(bad_item, "false", TEST_API_KEY)
        self.assertFalse(ok)
        self.assertTrue(any("Failed to parse" in err for err in errors), errors)

    def test_true_scenario_fails_when_is_auto_page_view_wrong_value(self) -> None:
        served = [
            _config_entry(TEST_API_KEY),
            _events_entry(
                TEST_API_KEY,
                [
                    {
                        "dt": "v",
                        "n": "AutoScreenDetailViewController",
                        "attrs": {
                            "is_auto_page_view": "false",
                            "screen_view_id": "11111111-2222-3333-4444-555555555555",
                        },
                    },
                    _control_msg(),
                ],
            ),
        ]
        ok, errors, _ = verify_auto_screen.verify_requests(served, "true", TEST_API_KEY)
        self.assertFalse(ok)
        self.assertTrue(any("is_auto_page_view='true'" in err for err in errors), errors)

    def test_false_and_missing_scenarios_pass_with_only_control_event(self) -> None:
        served = [
            _config_entry(TEST_API_KEY),
            _events_entry(TEST_API_KEY, [_control_msg()]),
        ]
        for scenario in ("false", "missing"):
            with self.subTest(scenario=scenario):
                ok, errors, summary = verify_auto_screen.verify_requests(served, scenario, TEST_API_KEY)
                self.assertTrue(ok, errors)
                self.assertEqual(summary["screen_events"], 0)
                self.assertEqual(summary["auto_screen_events"], 0)

    def test_false_and_missing_scenarios_fail_if_any_auto_screen_event_uploaded(self) -> None:
        served = [
            _config_entry(TEST_API_KEY),
            _events_entry(
                TEST_API_KEY,
                [
                    {
                        "dt": "v",
                        "n": "AutoScreenDetailViewController",
                        "attrs": {"is_auto_page_view": "true"},
                    },
                    _control_msg(),
                ],
            ),
        ]
        for scenario in ("false", "missing"):
            with self.subTest(scenario=scenario):
                ok, errors, _ = verify_auto_screen.verify_requests(served, scenario, TEST_API_KEY)
                self.assertFalse(ok)
                self.assertTrue(any("Expected 0 screen view events" in err for err in errors), errors)

    def test_fails_when_config_or_control_event_missing(self) -> None:
        served = [_events_entry(TEST_API_KEY, [])]
        ok, errors, _ = verify_auto_screen.verify_requests(served, "false", TEST_API_KEY)
        self.assertFalse(ok)
        self.assertTrue(any("config" in err for err in errors), errors)
        self.assertTrue(any("AutoScreenCheckDone" in err for err in errors), errors)


if __name__ == "__main__":
    unittest.main()
