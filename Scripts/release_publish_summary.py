#!/usr/bin/env python3
"""Render a consolidated Release - Publish run summary across all kit mirrors.

Queries the GitHub Actions Jobs API for the current workflow run, matches each
kit in Kits/matrix.json to its 'Mirror & Release <kit>' job, and writes a clear
run summary to GITHUB_STEP_SUMMARY so a half-published release is obvious.
"""

from __future__ import annotations

import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

DEFAULT_DEST_ORG = "mparticle-integrations"
DEFAULT_API_URL = "https://api.github.com"
TRANSIENT_HTTP_CODES = {429, 500, 502, 503, 504}
MAX_HTTP_ATTEMPTS = 3
RETRY_BACKOFF_SECONDS = 2.0
MAX_RETRY_AFTER_SECONDS = 60.0
MIRROR_JOB_PREFIX = "Mirror & Release "


class _SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    """Strip Authorization when redirected to a different origin."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new_req = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new_req is None:
            return None
        old_origin = urllib.parse.urlsplit(req.full_url)[:2]
        new_origin = urllib.parse.urlsplit(new_req.full_url)[:2]
        if old_origin != new_origin:
            new_req.headers.pop("Authorization", None)
            new_req.unredirected_hdrs.pop("Authorization", None)
        return new_req


_SAFE_OPENER = urllib.request.build_opener(_SafeRedirectHandler())


def _safe_urlopen(req, timeout=30):
    return _SAFE_OPENER.open(req, timeout=timeout)


def _retry_delay_seconds(attempt: int, backoff_seconds: float, headers: Any = None) -> float:
    if headers is not None:
        raw = headers.get("Retry-After") or headers.get("retry-after")
        if raw is not None:
            try:
                val = float(str(raw).strip())
                if val > 0:
                    return min(val, MAX_RETRY_AFTER_SECONDS)
            except ValueError:
                pass
    return backoff_seconds * attempt


@dataclass
class KitSummaryRow:
    kit_name: str
    dest_org: str
    dest_repo: str
    result: str
    failed_step: str
    job_url: str


def _is_transient_http(code: int, message: str, headers: Any = None) -> bool:
    if code in TRANSIENT_HTTP_CODES:
        return True
    if code == 403:
        if "rate limit" in message.lower():
            return True
        if headers is not None:
            if headers.get("Retry-After") or headers.get("retry-after"):
                return True
            remaining = headers.get("X-RateLimit-Remaining") or headers.get("x-ratelimit-remaining")
            if remaining is not None and str(remaining).strip() == "0":
                return True
    return False


def _read_http_error_message(exc: urllib.error.HTTPError) -> str:
    if exc.fp is None:
        return ""
    try:
        raw = exc.read().decode("utf-8", errors="replace")
    except (TimeoutError, OSError):
        return ""
    msg = raw.strip()
    try:
        err_obj = json.loads(raw) if raw.strip() else None
        if isinstance(err_obj, dict) and err_obj.get("message"):
            msg = str(err_obj["message"])
    except json.JSONDecodeError:
        pass
    return msg


def fetch_run_jobs(
    api_url: str,
    repository: str,
    run_id: str,
    token: str,
    *,
    max_attempts: int = MAX_HTTP_ATTEMPTS,
    backoff_seconds: float = RETRY_BACKOFF_SECONDS,
    urlopen_fn=_safe_urlopen,
) -> list[dict[str, Any]]:
    """Fetch all jobs for a workflow run across all attempts and pages."""
    jobs: list[dict[str, Any]] = []
    page = 1
    while True:
        url = (
            f"{api_url}/repos/{repository}/actions/runs/{urllib.parse.quote(str(run_id), safe='')}"
            f"/jobs?filter=all&per_page=100&page={page}"
        )
        headers = {
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {token}",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "mparticle-apple-sdk-release-summary",
        }
        parsed: dict[str, Any] | None = None
        last_err = ""
        for attempt in range(1, max_attempts + 1):
            req = urllib.request.Request(url, headers=headers, method="GET")
            try:
                with urlopen_fn(req, timeout=30) as resp:
                    raw = resp.read().decode("utf-8", errors="replace")
                    parsed = json.loads(raw)
                    break
            except urllib.error.HTTPError as exc:
                msg = _read_http_error_message(exc)
                last_err = f"HTTP {exc.code}: {msg}"
                if _is_transient_http(exc.code, msg, exc.headers) and attempt < max_attempts:
                    time.sleep(_retry_delay_seconds(attempt, backoff_seconds, exc.headers))
                    continue
                raise RuntimeError(f"Failed to fetch workflow run jobs (page {page}): {last_err}") from exc
            except (urllib.error.URLError, TimeoutError, OSError) as exc:
                last_err = str(exc)
                if attempt < max_attempts:
                    time.sleep(backoff_seconds * attempt)
                    continue
                raise RuntimeError(f"Failed to fetch workflow run jobs (page {page}): {last_err}") from exc

        if not isinstance(parsed, dict) or not isinstance(parsed.get("jobs"), list):
            raise RuntimeError(f"Unexpected Actions Jobs API payload on page {page}")

        page_jobs = parsed["jobs"]
        jobs.extend(page_jobs)
        total_count = int(parsed.get("total_count", len(jobs)))
        if len(jobs) >= total_count:
            break
        if not page_jobs:
            raise RuntimeError(
                f"Incomplete Actions Jobs API pagination: read {len(jobs)} of {total_count} jobs."
            )
        page += 1
    return jobs


def _first_failed_step(job: dict[str, Any]) -> str:
    steps = job.get("steps")
    if not isinstance(steps, list):
        return ""
    for step in steps:
        if isinstance(step, dict) and step.get("conclusion") in ("failure", "timed_out"):
            return str(step.get("name", ""))
    return ""


def build_kit_rows(
    matrix: list[dict[str, Any]],
    jobs: list[dict[str, Any]],
    *,
    mirror_stage_result: str = "",
) -> list[KitSummaryRow]:
    """Match each kit in matrix.json to its latest Mirror & Release job."""
    if mirror_stage_result == "skipped":
        return [
            KitSummaryRow(
                kit_name=str(kit["name"]),
                dest_org=str(kit.get("dest_org") or DEFAULT_DEST_ORG),
                dest_repo=str(kit["dest_repo"]),
                result="skipped",
                failed_step="",
                job_url="",
            )
            for kit in matrix
        ]

    by_name: dict[str, dict[str, Any]] = {}
    for job in jobs:
        name = str(job.get("name", ""))
        if not name.startswith(MIRROR_JOB_PREFIX):
            continue
        kit_name = name[len(MIRROR_JOB_PREFIX) :]
        prev = by_name.get(kit_name)
        if prev is None or int(job.get("id", 0)) >= int(prev.get("id", 0)):
            by_name[kit_name] = job

    rows: list[KitSummaryRow] = []
    for kit in matrix:
        kit_name = str(kit["name"])
        dest_org = str(kit.get("dest_org") or DEFAULT_DEST_ORG)
        dest_repo = str(kit["dest_repo"])
        job = by_name.get(kit_name)
        if job is None:
            rows.append(
                KitSummaryRow(
                    kit_name=kit_name,
                    dest_org=dest_org,
                    dest_repo=dest_repo,
                    result="not run",
                    failed_step="",
                    job_url="",
                )
            )
            continue

        conclusion = job.get("conclusion")
        status = job.get("status")
        result = str(conclusion) if conclusion else str(status or "unknown")
        rows.append(
            KitSummaryRow(
                kit_name=kit_name,
                dest_org=dest_org,
                dest_repo=dest_repo,
                result=result,
                failed_step=_first_failed_step(job) if result in ("failure", "timed_out") else "",
                job_url=str(job.get("html_url") or ""),
            )
        )
    return rows


def render_summary(
    rows: list[KitSummaryRow],
    *,
    release_tag: str,
    dry_run: bool,
    stage_results: list[tuple[str, str]],
    preflight_only: bool = False,
) -> str:
    total = len(rows)
    succeeded = [r for r in rows if r.result == "success"]
    failed = [r for r in rows if r.result in ("failure", "timed_out")]
    other = [r for r in rows if r.result not in ("success", "failure", "timed_out")]

    lines = [f"## Release – Publish Summary (`{release_tag}`)", ""]

    if preflight_only:
        preflight_stage = next((res for label, res in stage_results if label == "Preflight kit mirrors"), "")
        if preflight_stage == "success":
            lines.append(
                "> **Preflight-only run**: core build, kit builds, and mirror pushes were skipped; "
                "see the Kit Mirror Preflight timing summary above."
            )
            lines.append("")
            lines.append(f"**Preflight-only run passed** ({total} kits skipped by request).")
        else:
            lines.append(
                "> **Preflight-only run**: core build, kit builds, and mirror pushes were skipped."
            )
            lines.append("")
            lines.append(
                f"> **Preflight-only run did not pass** (preflight: `{preflight_stage or 'unknown'}`)."
            )
    elif dry_run:
        lines.append("> **Dry run**: no mirror pushes or GitHub releases were created.")
        lines.append("")

    if preflight_only:
        pass
    elif succeeded and (failed or other):
        if dry_run:
            lines.append(
                f"> **WARNING: Partial dry-run failure** — {len(succeeded)}/{total} kits succeeded, "
                f"{len(failed)} failed, {len(other)} skipped/cancelled/not run."
            )
        else:
            lines.append(
                f"> **WARNING: Half-published release** — {len(succeeded)}/{total} kits succeeded, "
                f"{len(failed)} failed, {len(other)} skipped/cancelled/not run."
            )
    elif failed or other:
        heading = "Dry run incomplete" if dry_run else "Release incomplete"
        lines.append(
            f"> **{heading}** — 0/{total} kits succeeded, "
            f"{len(failed)} failed, {len(other)} skipped/cancelled/not run."
        )
    else:
        verb = "passed dry run" if dry_run else "mirrored and released"
        lines.append(f"**All {total}/{total} kits {verb}.**")
    lines.append("")

    if stage_results:
        lines.append("### Workflow Stages")
        lines.append("")
        lines.append("| Stage | Result |")
        lines.append("|-------|--------|")
        for label, res in stage_results:
            lines.append(f"| {label} | `{res or 'unknown'}` |")
        lines.append("")

    lines.append("### Kit Mirror & Release Results")
    lines.append("")
    lines.append(
        f"Total: **{total}** · Succeeded: **{len(succeeded)}** · Failed: **{len(failed)}** · "
        f"Skipped/Other: **{len(other)}**"
    )
    lines.append("")

    ordered = failed + other + succeeded
    lines.append("| Kit | Destination | Result | Failed Step | Job |")
    lines.append("|-----|-------------|--------|-------------|-----|")
    for r in ordered:
        escaped_step = r.failed_step.replace("|", "\\|")
        step_cell = f"`{escaped_step}`" if r.failed_step else "-"
        job_cell = f"[logs]({r.job_url})" if r.job_url else "-"
        result_cell = f"**{r.result}**" if r.result != "success" else r.result
        lines.append(f"| `{r.kit_name}` | `{r.dest_org}/{r.dest_repo}` | {result_cell} | {step_cell} | {job_cell} |")
    lines.append("")
    return "\n".join(lines)


def _read_release_tag(version_path: Path) -> str:
    env_tag = os.environ.get("RELEASE_TAG", "").strip()
    if env_tag:
        return env_tag
    if version_path.is_file():
        lines = version_path.read_text(encoding="utf-8").splitlines()
        if lines:
            ver = lines[0].strip()
            if ver:
                return f"v{ver}"
    return "unknown"


def main() -> int:
    matrix_path = Path(os.environ.get("MATRIX_PATH", "Kits/matrix.json"))
    version_path = Path(os.environ.get("VERSION_PATH", "VERSION"))
    api_url = os.environ.get("GITHUB_API_URL", DEFAULT_API_URL).rstrip("/")
    repository = os.environ.get("GITHUB_REPOSITORY", "").strip()
    run_id = os.environ.get("GITHUB_RUN_ID", "").strip()
    token = os.environ.get("GITHUB_TOKEN", "").strip()
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY", "").strip()
    dry_run = os.environ.get("DRY_RUN", "false").strip().lower() == "true"
    preflight_only = os.environ.get("PREFLIGHT_ONLY", "false").strip().lower() == "true"

    if not repository or not run_id or not token:
        msg = "Missing GITHUB_REPOSITORY, GITHUB_RUN_ID, or GITHUB_TOKEN for release summary."
        print(f"::error::{msg}", file=sys.stderr)
        if summary_path:
            with open(summary_path, "a", encoding="utf-8") as fh:
                fh.write(f"## Release – Publish Summary\n\n> **ERROR**: {msg}\n")
        return 1

    matrix = json.loads(matrix_path.read_text(encoding="utf-8"))
    if not isinstance(matrix, list) or not matrix:
        print(f"::error::Kit matrix at {matrix_path} is empty or invalid.", file=sys.stderr)
        return 1

    stage_results = [
        ("Preflight kit mirrors", os.environ.get("PREFLIGHT_RESULT", "")),
        ("Build & Release Core SDK", os.environ.get("CORE_SDK_RESULT", "")),
        ("Build kits", os.environ.get("BUILD_KITS_RESULT", "")),
        ("Verify kit xcframework imports", os.environ.get("VERIFY_IMPORT_RESULT", "")),
        ("Mirror & Release kits", os.environ.get("MIRROR_KITS_RESULT", "")),
    ]
    release_tag = _read_release_tag(version_path)

    mirror_stage_result = os.environ.get("MIRROR_KITS_RESULT", "")
    if mirror_stage_result == "skipped":
        jobs: list[dict[str, Any]] = []
    else:
        try:
            jobs = fetch_run_jobs(api_url, repository, run_id, token)
        except Exception as exc:
            err_md = f"## Release – Publish Summary (`{release_tag}`)\n\n> **ERROR**: Could not read Mirror & Release job results: {exc}\n"
            print(f"::error::{exc}", file=sys.stderr)
            if summary_path:
                with open(summary_path, "a", encoding="utf-8") as fh:
                    fh.write(err_md)
            return 1

    rows = build_kit_rows(matrix, jobs, mirror_stage_result=mirror_stage_result)
    summary_md = render_summary(
        rows,
        release_tag=release_tag,
        dry_run=dry_run,
        stage_results=stage_results,
        preflight_only=preflight_only,
    )
    print(summary_md)
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as fh:
            fh.write(summary_md)
    return 0


if __name__ == "__main__":
    sys.exit(main())
