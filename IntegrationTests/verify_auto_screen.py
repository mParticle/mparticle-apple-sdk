#!/usr/bin/env python3
"""Verify WireMock request journal entries for the AutoLogPageView integration scenarios."""

import argparse
import json
import sys
from typing import Any, Dict, List, Tuple

import diagnostic_report

CONTROL_EVENT_NAME = "AutoScreenCheckDone"
EXPECTED_SCREEN_NAME = "AutoScreenDetailViewController"
VALID_SCENARIOS = frozenset({"true", "false", "missing"})


def _response_status(entry: Dict[str, Any]) -> Any:
    response = entry.get("response")
    if isinstance(response, dict) and response.get("status") is not None:
        return response.get("status")
    response_def = entry.get("responseDefinition")
    if isinstance(response_def, dict) and response_def.get("status") is not None:
        return response_def.get("status")
    return None


def verify_requests(
    served: List[Dict[str, Any]],
    scenario: str,
    api_key: str,
) -> Tuple[bool, List[str], Dict[str, Any]]:
    """Checks config fetch, control event upload, and AutoLogPageView screen events."""
    if scenario not in VALID_SCENARIOS:
        return False, [f"Invalid scenario: {scenario!r}"], {}

    config_path = f"/v4/{api_key}/config"
    events_path = f"/v2/{api_key}/events"

    config_requests = 0
    config_ok = 0
    event_requests = 0
    events_non_202 = 0
    event_parse_failures = 0
    control_events = 0
    auto_screen_events: List[Dict[str, Any]] = []
    screen_events: List[Dict[str, Any]] = []
    detail_screen_events: List[Dict[str, Any]] = []

    for entry in served:
        req = entry.get("request")
        if not isinstance(req, dict):
            continue
        method = req.get("method")
        url = req.get("url")
        if not isinstance(url, str):
            continue
        path = url.split("?", 1)[0]
        status = _response_status(entry)

        if method == "GET" and path == config_path:
            config_requests += 1
            if status == 200:
                config_ok += 1
            continue

        if method == "POST" and path == events_path:
            event_requests += 1
            if status != 202:
                events_non_202 += 1
                continue
            payload = diagnostic_report.request_body(req)
            if not isinstance(payload, dict):
                event_parse_failures += 1
                continue
            msgs = payload.get("msgs")
            if not isinstance(msgs, list):
                event_parse_failures += 1
                continue
            for msg in msgs:
                if not isinstance(msg, dict):
                    event_parse_failures += 1
                    continue
                dt = msg.get("dt")
                name = msg.get("n")
                attrs = msg.get("attrs") if isinstance(msg.get("attrs"), dict) else {}
                if dt == "e" and name == CONTROL_EVENT_NAME:
                    control_events += 1
                if dt == "v":
                    screen_events.append(msg)
                    if name == EXPECTED_SCREEN_NAME:
                        detail_screen_events.append(msg)
                if "is_auto_page_view" in attrs:
                    auto_screen_events.append(msg)

    errors: List[str] = []
    if config_ok == 0:
        errors.append(
            f"Expected at least one HTTP 200 GET {config_path} request (saw {config_requests} total, {config_ok} HTTP 200)"
        )
    if event_requests == 0:
        errors.append(f"Expected at least one POST {events_path} request")
    if events_non_202 > 0:
        errors.append(f"Expected HTTP 202 for all POST {events_path} requests, saw {events_non_202} non-202")
    if event_parse_failures > 0:
        errors.append(f"Failed to parse {event_parse_failures} event upload request body/bodies or message(s)")
    if control_events == 0:
        errors.append(f"Expected control event {CONTROL_EVENT_NAME!r} in HTTP 202 uploaded events")

    if scenario == "true":
        matching_detail = [
            msg
            for msg in detail_screen_events
            if isinstance(msg.get("attrs"), dict)
            and msg["attrs"].get("is_auto_page_view") == "true"
            and isinstance(msg["attrs"].get("screen_view_id"), str)
            and msg["attrs"]["screen_view_id"].strip() != ""
        ]
        if not matching_detail:
            errors.append(
                f"Expected uploaded screen view {EXPECTED_SCREEN_NAME!r} with "
                "is_auto_page_view='true' and non-empty screen_view_id "
                f"(saw {len(screen_events)} screen views, {len(detail_screen_events)} matching name, "
                f"{len(auto_screen_events)} with is_auto_page_view)"
            )
    else:
        if screen_events:
            errors.append(
                f"Expected 0 screen view events when AutoLogPageView is {scenario!r}, "
                f"saw {len(screen_events)}"
            )
        if auto_screen_events:
            errors.append(
                f"Expected 0 events with is_auto_page_view when AutoLogPageView is {scenario!r}, "
                f"saw {len(auto_screen_events)}"
            )

    summary = {
        "scenario": scenario,
        "config_requests": config_requests,
        "config_ok": config_ok,
        "event_requests": event_requests,
        "events_non_202": events_non_202,
        "event_parse_failures": event_parse_failures,
        "control_events": control_events,
        "screen_events": len(screen_events),
        "detail_screen_events": len(detail_screen_events),
        "auto_screen_events": len(auto_screen_events),
    }
    return len(errors) == 0, errors, summary


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--admin-url", required=True)
    parser.add_argument("--scenario", required=True, choices=sorted(VALID_SCENARIOS))
    parser.add_argument("--api-key", required=True)
    args = parser.parse_args()

    served, read_error = diagnostic_report.read_journal(args.admin_url)
    if read_error or served is None:
        print(f"ERROR: {read_error}", file=sys.stderr)
        return 1

    ok, errors, summary = verify_requests(served, args.scenario, args.api_key)
    print(json.dumps(summary, sort_keys=True))
    if not ok:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
