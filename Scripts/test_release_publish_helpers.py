#!/usr/bin/env python3
"""Unit tests for preflight_kit_mirrors.py and release_publish_summary.py."""

from __future__ import annotations

import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
import urllib.error
from pathlib import Path
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import preflight_kit_mirrors as preflight  # noqa: E402
import release_publish_summary as summary  # noqa: E402


def _git(cwd: Path, *args: str) -> str:
    proc = subprocess.run(
        ["git", *args],
        cwd=str(cwd),
        capture_output=True,
        text=True,
        check=True,
    )
    return proc.stdout.strip()


class _FakeHTTPResponse:
    def __init__(self, payload: dict, status: int = 200) -> None:
        self._data = json.dumps(payload).encode("utf-8")
        self.status = status

    def read(self) -> bytes:
        return self._data

    def __enter__(self) -> "_FakeHTTPResponse":
        return self

    def __exit__(self, *_args) -> None:
        return None


class PreflightKitMirrorsTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        (self.root / "Kits" / "example" / "example-1").mkdir(parents=True)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _kit(self, **overrides):
        base = {
            "name": "example-1",
            "local_path": "Kits/example/example-1",
            "dest_org": "example-org",
            "dest_repo": "example-kit-1",
        }
        base.update(overrides)
        return base

    def _installed(self, full_name: str = "example-org/example-kit-1", push: bool = False):
        return {
            "example-org": {
                full_name.lower(): {"full_name": full_name, "permissions": {"pull": True, "push": push}},
            }
        }

    def _installation_req(self, contents: str | None = "write", status: int = 200):
        def fake_req(method, url, token, _body=None, **_kw):
            if method == "GET" and url.endswith("/repos/example-org/example-kit-1/installation"):
                self.assertEqual(token, "jwt_test")
                if status != 200:
                    return status, {"message": "error"}, "error"
                perms = {} if contents is None else {"contents": contents}
                return 200, {"id": 123, "permissions": perms}, ""
            raise AssertionError(f"unexpected call: {method} {url}")

        return fake_req

    def test_empty_destination_repo_passes_without_force_push(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos=self._installed(),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertTrue(res.ok)
        self.assertEqual(res.status, "empty-ready")

    def test_read_scoped_token_with_write_installation_passes(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_read_only"},
            org_installed_repos=self._installed(push=False),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(contents="write"),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertTrue(res.ok)
        self.assertEqual(res.status, "empty-ready")

    def test_installation_without_contents_write_fails_as_app_no_write(self) -> None:
        for contents in ("read", None):
            res = preflight.check_kit(
                self._kit(),
                api_url="https://api.github.com",
                org_tokens={"example-org": "ghs_read_only"},
                org_installed_repos=self._installed(push=False),
                github_token="ght",
                app_jwt="jwt_test",
                repo_root=self.root,
                request_fn=self._installation_req(contents=contents),
                ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
            )
            self.assertFalse(res.ok)
            self.assertEqual(res.status, "app-no-write")
            self.assertIn("contents:write", res.detail)

    def test_installation_lookup_error_fails_closed(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_read_only"},
            org_installed_repos=self._installed(push=False),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(status=500),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "api-error")

    def test_create_app_jwt_generates_valid_rs256_jwt(self) -> None:
        gen = subprocess.run(
            ["openssl", "genrsa", "2048"],
            capture_output=True,
            text=True,
            check=True,
        )
        jwt = preflight.create_app_jwt("Iv1.testclient", gen.stdout, now=1700000000)
        parts = jwt.split(".")
        self.assertEqual(len(parts), 3)
        import base64

        def _dec(part: str) -> dict:
            padded = part + "=" * (-len(part) % 4)
            return json.loads(base64.urlsafe_b64decode(padded).decode("utf-8"))

        self.assertEqual(_dec(parts[0]), {"alg": "RS256", "typ": "JWT"})
        self.assertEqual(
            _dec(parts[1]),
            {"iat": 1699999940, "exp": 1700000540, "iss": "Iv1.testclient"},
        )

    def test_missing_destination_repo_fails_clearly(self) -> None:
        def fake_req(method, url, _token, _body=None, **_kw):
            if url.endswith("/repos/example-org/example-kit-1"):
                return 404, {"message": "Not Found"}, "Not Found"
            raise AssertionError(f"unexpected call: {method} {url}")

        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos={"example-org": {}},
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=fake_req,
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "missing-repo")
        self.assertIn("missing", res.detail.lower())

    def test_repo_exists_without_rokt_releases_fails_clearly(self) -> None:
        def fake_req(method, url, _token, _body=None, **_kw):
            if url.endswith("/repos/example-org/example-kit-1"):
                return 200, {"id": 999}, ""
            raise AssertionError(f"unexpected call: {method} {url}")

        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos={"example-org": {}},
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=fake_req,
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "app-not-installed")
        self.assertIn("rokt-releases", res.detail)

    def test_non_empty_untagged_repo_without_main_fails_clearly(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos=self._installed(),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(),
            ls_remote_fn=lambda _o, _r, _t: (
                {"refs/heads/master": "abc123def456"},
                {},
                ["refs/heads/master"],
            ),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "not-empty")
        self.assertIn("refs/heads/main", res.detail)

    def test_repo_with_only_git_notes_is_not_treated_as_empty(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos=self._installed(),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, ["refs/notes/commits"]),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "not-empty")

    def test_existing_legacy_tagged_mirror_without_main_passes(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos=self._installed(),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(),
            ls_remote_fn=lambda _o, _r, _t: (
                {"refs/heads/master": "1111111111111111111111111111111111111111"},
                {"refs/tags/v9.8.0": "1111111111111111111111111111111111111111"},
                ["refs/heads/master", "refs/tags/v9.8.0"],
            ),
        )
        self.assertTrue(res.ok)
        self.assertEqual(res.status, "existing-legacy-branch")

    def test_diverged_existing_tagged_track_fails_preflight(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos=self._installed(),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(),
            ls_remote_fn=lambda _o, _r, _t: (
                {"refs/heads/main": "1111111111111111111111111111111111111111"},
                {"refs/tags/v9.8.0": "1111111111111111111111111111111111111111"},
                ["refs/heads/main", "refs/tags/v9.8.0"],
            ),
            ancestor_fn=lambda *_a, **_kw: False,
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "diverged-main")

    def test_unrelated_v_prefixed_tag_without_main_fails_preflight(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            org_tokens={"example-org": "ghs_org"},
            org_installed_repos=self._installed(),
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(),
            ls_remote_fn=lambda _o, _r, _t: (
                {"refs/heads/master": "1111111111111111111111111111111111111111"},
                {"refs/tags/vendor": "1111111111111111111111111111111111111111"},
                ["refs/heads/master", "refs/tags/vendor"],
            ),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "not-empty")

    def test_string_false_or_uppercase_true_force_push_does_not_bypass_check(self) -> None:
        for val in ("false", "TRUE"):
            res = preflight.check_kit(
                self._kit(mirror_force_push_main=val),
                api_url="https://api.github.com",
                org_tokens={"example-org": "ghs_org"},
                org_installed_repos=self._installed(),
                github_token="ght",
                app_jwt="jwt_test",
                repo_root=self.root,
                request_fn=self._installation_req(),
                ls_remote_fn=lambda _o, _r, _t: (
                    {"refs/heads/main": "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef"},
                    {},
                    ["refs/heads/main"],
                ),
                ancestor_fn=lambda *_a, **_kw: False,
            )
            self.assertFalse(res.ok)
            self.assertEqual(res.status, "not-empty")

    def test_parse_subtree_split_sha_extracts_final_sha_and_rejects_bad_output(self) -> None:
        valid_sha = "a" * 40
        self.assertEqual(
            preflight.parse_subtree_split_sha(f"1/2 (0) [0]\n{valid_sha}\n", "Kits/example/example-1"),
            valid_sha,
        )
        with self.assertRaises(RuntimeError):
            preflight.parse_subtree_split_sha("", "Kits/example/example-1")
        with self.assertRaises(RuntimeError):
            preflight.parse_subtree_split_sha("not-a-sha", "Kits/example/example-1")

    def test_real_git_repo_unrelated_readme_fails_and_empty_push_succeeds(self) -> None:
        mono = self.root / "mono"
        mono.mkdir()
        _git(mono, "init", "-b", "main")
        _git(mono, "config", "user.name", "Test")
        _git(mono, "config", "user.email", "test@example.com")
        kit_dir = mono / "Kits" / "example" / "example-1"
        kit_dir.mkdir(parents=True)
        (kit_dir / "Source.swift").write_text("public struct Example {}\n", encoding="utf-8")
        _git(mono, "add", ".")
        _git(mono, "commit", "-m", "Add example kit")
        mono_head = _git(mono, "rev-parse", "HEAD")

        seeded_bare = self.root / "seeded.git"
        _git(self.root, "init", "--bare", str(seeded_bare))
        seed_work = self.root / "seed-work"
        seed_work.mkdir()
        _git(seed_work, "init", "-b", "main")
        _git(seed_work, "config", "user.name", "Test")
        _git(seed_work, "config", "user.email", "test@example.com")
        (seed_work / "README.md").write_text("# Seeded\n", encoding="utf-8")
        _git(seed_work, "add", ".")
        _git(seed_work, "commit", "-m", "Initial README")
        seeded_sha = _git(seed_work, "rev-parse", "HEAD")
        _git(seed_work, "push", str(seeded_bare), "HEAD:refs/heads/main")

        self.assertFalse(
            preflight.is_remote_main_ancestor_of_subtree(
                "example-1",
                "Kits/example/example-1",
                "example-org",
                "example-kit-1",
                seeded_sha,
                "unused",
                repo_root=mono,
                remote_url=str(seeded_bare),
                split_sha_fn=lambda _p, repo_root=None: mono_head,
            )
        )

        # Empty destination: first push without --force succeeds using refs/heads/main
        empty_bare = self.root / "empty.git"
        _git(self.root, "init", "--bare", str(empty_bare))
        _git(mono, "checkout", "-b", "split/example-1")
        _git(mono, "push", str(empty_bare), "split/example-1:refs/heads/main")
        pushed_sha = _git(mono, "rev-parse", "split/example-1")

        # Retry before v* tag exists: remote main IS an ancestor of split branch
        self.assertTrue(
            preflight.is_remote_main_ancestor_of_subtree(
                "example-1",
                "Kits/example/example-1",
                "example-org",
                "example-kit-1",
                pushed_sha,
                "unused",
                repo_root=mono,
                remote_url=str(empty_bare),
                split_sha_fn=lambda _p, repo_root=None: pushed_sha,
            )
        )

    def test_fetch_installation_repos_paginates_and_detects_incomplete_listing(self) -> None:
        def fake_req(_method, url, _token, _body=None, **_kw):
            if "&page=1" in url:
                return 200, {"total_count": 2, "repositories": [{"full_name": "org/repo-1"}]}, ""
            if "&page=2" in url:
                return 200, {"total_count": 2, "repositories": [{"full_name": "org/repo-2"}]}, ""
            raise AssertionError(f"unexpected url: {url}")

        repos = preflight.fetch_installation_repos("https://api.github.com", "tok", request_fn=fake_req)
        self.assertEqual(set(repos.keys()), {"org/repo-1", "org/repo-2"})

        def incomplete_req(_method, _url, _token, _body=None, **_kw):
            return 200, {"total_count": 5, "repositories": []}, ""

        with self.assertRaises(RuntimeError):
            preflight.fetch_installation_repos("https://api.github.com", "tok", request_fn=incomplete_req)

    def test_github_request_retries_403_with_retry_after_header(self) -> None:
        calls = {"n": 0}

        def fake_urlopen(req, timeout=30):
            calls["n"] += 1
            if calls["n"] == 1:
                raise urllib.error.HTTPError(
                    req.full_url,
                    403,
                    "Forbidden",
                    {"Retry-After": "1"},
                    io.BytesIO(b'{"message":"secondary limit"}'),
                )
            return _FakeHTTPResponse({"ok": True})

        with mock.patch("time.sleep"):
            status, parsed, _ = preflight.github_request(
                "GET",
                "https://api.github.com/repos/example-org/example-kit-1",
                "tok",
                backoff_seconds=0.0,
                urlopen_fn=fake_urlopen,
            )
        self.assertEqual(status, 200)
        self.assertEqual(parsed, {"ok": True})
        self.assertEqual(calls["n"], 2)

    def test_main_pops_app_private_key_from_environ_before_jwt_and_checks(self) -> None:
        matrix_path = self.root / "matrix.json"
        matrix_path.write_text(json.dumps([self._kit()]), encoding="utf-8")
        summary_path = self.root / "summary.md"
        observed_env_in_jwt: list[bool] = []
        observed_env_in_check: list[bool] = []

        def fake_create_jwt(client_id: str, pem: str, now: int | None = None) -> str:
            observed_env_in_jwt.append("SDK_RELEASE_GITHUB_APP_PRIVATE_KEY" in os.environ)
            self.assertEqual(client_id, "Iv1.testclient")
            self.assertEqual(pem, "synthetic-test-key-value")
            return "jwt_test"

        def fake_check_kit(kit, **_kw):
            observed_env_in_check.append("SDK_RELEASE_GITHUB_APP_PRIVATE_KEY" in os.environ)
            return preflight.CheckResult(
                kit_name=kit["name"],
                dest_org=kit["dest_org"],
                dest_repo=kit["dest_repo"],
                ok=True,
                status="empty-ready",
                detail="ok",
            )

        env = {
            "MATRIX_PATH": str(matrix_path),
            "GITHUB_TOKEN": "ghs_test",
            "SDK_RELEASE_GITHUB_CLIENT_ID": "Iv1.testclient",
            "SDK_RELEASE_GITHUB_APP_PRIVATE_KEY": "synthetic-test-key-value",
            "GITHUB_STEP_SUMMARY": str(summary_path),
            "PREFLIGHT_TIMEOUT_MINUTES": "25",
        }
        with (
            mock.patch.dict(os.environ, env, clear=True),
            mock.patch.object(preflight, "create_app_jwt", side_effect=fake_create_jwt),
            mock.patch.object(preflight, "check_kit", side_effect=fake_check_kit),
        ):
            rc = preflight.main([])
            self.assertNotIn("SDK_RELEASE_GITHUB_APP_PRIVATE_KEY", os.environ)
        self.assertEqual(rc, 0)
        self.assertEqual(observed_env_in_jwt, [False])
        self.assertEqual(observed_env_in_check, [False])
        self.assertIn("25m", summary_path.read_text(encoding="utf-8"))

    def test_render_summary_reports_timing_headroom_and_timeout_warning(self) -> None:
        results = [
            preflight.CheckResult(
                "kit-a",
                "example-org",
                "example-kit-a",
                True,
                "existing-track",
                "ok",
                elapsed_s=620.0,
                split_elapsed_s=600.0,
            ),
            preflight.CheckResult(
                "kit-b",
                "example-org",
                "example-kit-b",
                True,
                "existing-track",
                "ok",
                elapsed_s=630.0,
                split_elapsed_s=610.0,
            ),
        ]
        md = preflight.render_summary(results, total_elapsed_s=1250.0, timeout_minutes=25)
        self.assertIn("Elapsed: **20m 50.0s**", md)
        self.assertIn("subtree splits: **20m 10.0s** across 2/2 kits", md)
        self.assertIn("script headroom, excluding checkout and token steps: **4m 10.0s**", md)
        self.assertIn("WARNING: Preflight runtime used 83% of the 25m timeout", md)
        self.assertIn("10m 20.0s (split 10m 00.0s)", md)

    def test_time_splits_mode_runs_serial_splits_without_tokens(self) -> None:
        (self.root / "Kits" / "example" / "example-2").mkdir(parents=True)
        matrix_path = self.root / "matrix.json"
        matrix_path.write_text(
            json.dumps(
                [
                    self._kit(),
                    self._kit(name="missing-kit", local_path="Kits/missing"),
                    self._kit(name="example-2", local_path="Kits/example/example-2"),
                ]
            ),
            encoding="utf-8",
        )
        summary_path = self.root / "summary.md"
        seen_paths: list[str] = []

        def fake_split(local_path: str, repo_root=None) -> str:
            self.assertNotIn("SDK_RELEASE_GITHUB_APP_PRIVATE_KEY", os.environ)
            seen_paths.append(local_path)
            return "a" * 40

        with (
            mock.patch.dict(
                os.environ,
                {
                    "MATRIX_PATH": str(matrix_path),
                    "GITHUB_STEP_SUMMARY": str(summary_path),
                    "SDK_RELEASE_GITHUB_APP_PRIVATE_KEY": "secret-should-be-popped",
                },
                clear=True,
            ),
            mock.patch.object(preflight, "compute_subtree_split_sha", side_effect=fake_split),
            mock.patch.object(preflight.Path, "cwd", return_value=self.root),
        ):
            rc = preflight.main(["--time-splits"])
        self.assertEqual(rc, 1)
        self.assertEqual(seen_paths, ["Kits/example/example-1", "Kits/example/example-2"])
        summary_md = summary_path.read_text(encoding="utf-8")
        self.assertIn("Subtree Split Timing", summary_md)
        self.assertIn("split-timed", summary_md)
        self.assertIn("missing-local-path", summary_md)
        self.assertIn(f"{preflight.DEFAULT_TIMEOUT_MINUTES}m", summary_md)

    def test_main_rejects_unknown_flags(self) -> None:
        self.assertEqual(preflight.main(["--time-split"]), 2)


RELEASE_PUBLISH_WORKFLOW = SCRIPTS_DIR.parent / ".github" / "workflows" / "release-publish.yml"


class PreflightTimeoutSyncTests(unittest.TestCase):
    def test_script_default_stays_under_token_lifetime(self) -> None:
        self.assertLess(preflight.DEFAULT_TIMEOUT_MINUTES, 60)

    @unittest.skipUnless(RELEASE_PUBLISH_WORKFLOW.parent.is_dir(), "workflows folder is not in this checkout")
    def test_workflow_timeout_matches_script_default(self) -> None:
        workflow = RELEASE_PUBLISH_WORKFLOW.read_text(encoding="utf-8")
        job = workflow.split("  preflight-kit-mirrors:\n", 1)[1].split("\n  build-kits:\n", 1)[0]
        minutes = preflight.DEFAULT_TIMEOUT_MINUTES
        self.assertIn(f"    timeout-minutes: {minutes}\n", job)
        self.assertIn(f'PREFLIGHT_TIMEOUT_MINUTES: "{minutes}"', job)


class ReleasePublishSummaryTests(unittest.TestCase):
    def test_half_published_release_banner_and_ordering(self) -> None:
        matrix = [
            {"name": "kit-a", "dest_repo": "repo-a"},
            {"name": "kit-b", "dest_repo": "repo-b", "dest_org": "custom-org"},
            {"name": "kit-c", "dest_repo": "repo-c"},
        ]
        jobs = [
            {
                "id": 101,
                "name": "Mirror & Release kit-a",
                "status": "completed",
                "conclusion": "success",
                "html_url": "https://github.com/org/repo/actions/runs/1/job/101",
                "steps": [],
            },
            {
                "id": 102,
                "name": "Mirror & Release kit-b",
                "status": "completed",
                "conclusion": "failure",
                "html_url": "https://github.com/org/repo/actions/runs/1/job/102",
                "steps": [
                    {"name": "Checkout monorepo", "conclusion": "success"},
                    {"name": "Push split to destination", "conclusion": "failure"},
                ],
            },
        ]
        rows = summary.build_kit_rows(matrix, jobs)
        md = summary.render_summary(
            rows,
            release_tag="v0.0.1",
            dry_run=False,
            stage_results=[("Preflight kit mirrors", "success"), ("Mirror & Release kits", "failure")],
        )
        self.assertIn("WARNING: Half-published release", md)
        self.assertIn("1/3 kits succeeded, 1 failed, 1 skipped/cancelled/not run", md)
        self.assertIn("`Push split to destination`", md)
        self.assertLess(md.index("`kit-b`"), md.index("`kit-a`"))
        self.assertLess(md.index("`kit-c`"), md.index("`kit-a`"))

    def test_dry_run_partial_failure_does_not_claim_half_published(self) -> None:
        rows = [
            summary.KitSummaryRow("kit-a", "org", "repo-a", "success", "", ""),
            summary.KitSummaryRow("kit-b", "org", "repo-b", "failure", "Split", ""),
        ]
        md = summary.render_summary(rows, release_tag="v0.0.1", dry_run=True, stage_results=[])
        self.assertIn("WARNING: Partial dry-run failure", md)
        self.assertNotIn("Half-published release", md)

    def test_empty_version_file_falls_back_to_unknown(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            vp = Path(tmpdir) / "VERSION"
            vp.write_text("", encoding="utf-8")
            with mock.patch.dict("os.environ", {"RELEASE_TAG": ""}, clear=False):
                self.assertEqual(summary._read_release_tag(vp), "unknown")

    def test_fetch_run_jobs_paginates_with_filter_all_and_retries_503(self) -> None:
        calls = {"n": 0}
        seen_urls: list[str] = []

        def fake_urlopen(req, timeout=30):
            calls["n"] += 1
            seen_urls.append(req.full_url)
            if calls["n"] == 1:
                raise urllib.error.HTTPError(
                    req.full_url, 503, "Service Unavailable", {}, io.BytesIO(b'{"message":"try again"}')
                )
            if "&page=1" in req.full_url:
                return _FakeHTTPResponse({"total_count": 101, "jobs": [{"id": i} for i in range(100)]})
            if "&page=2" in req.full_url:
                return _FakeHTTPResponse({"total_count": 101, "jobs": [{"id": 100}]})
            raise AssertionError(f"unexpected url: {req.full_url}")

        with mock.patch("time.sleep"):
            jobs = summary.fetch_run_jobs(
                "https://api.github.com",
                "example-org/example-sdk",
                "12345",
                "tok",
                backoff_seconds=0.0,
                urlopen_fn=fake_urlopen,
            )
        self.assertEqual(len(jobs), 101)
        self.assertEqual(calls["n"], 3)
        self.assertTrue(all("filter=all" in u for u in seen_urls))

    def test_skipped_mirror_stage_ignores_stale_prior_attempt_jobs(self) -> None:
        matrix = [{"name": "kit-a", "dest_repo": "repo-a"}]
        prior_jobs = [
            {
                "id": 101,
                "name": "Mirror & Release kit-a",
                "status": "completed",
                "conclusion": "success",
                "html_url": "https://github.com/org/repo/actions/runs/1/job/101",
                "steps": [],
            }
        ]
        rows = summary.build_kit_rows(matrix, prior_jobs, mirror_stage_result="skipped")
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0].result, "skipped")

    def test_fetch_run_jobs_raises_on_incomplete_pagination(self) -> None:
        def fake_urlopen(_req, timeout=30):
            return _FakeHTTPResponse({"total_count": 50, "jobs": []})

        with self.assertRaises(RuntimeError):
            summary.fetch_run_jobs(
                "https://api.github.com",
                "example-org/example-sdk",
                "12345",
                "tok",
                urlopen_fn=fake_urlopen,
            )

    def test_preflight_only_summary_reflects_preflight_stage_outcome(self) -> None:
        rows = [summary.KitSummaryRow("kit-a", "org", "repo-a", "skipped", "", "")]
        passed_md = summary.render_summary(
            rows,
            release_tag="v0.0.1",
            dry_run=True,
            stage_results=[("Preflight kit mirrors", "success"), ("Mirror & Release kits", "skipped")],
            preflight_only=True,
        )
        self.assertIn("Preflight-only run passed", passed_md)
        self.assertNotIn("Dry run incomplete", passed_md)

        failed_md = summary.render_summary(
            rows,
            release_tag="v0.0.1",
            dry_run=True,
            stage_results=[("Preflight kit mirrors", "failure"), ("Mirror & Release kits", "skipped")],
            preflight_only=True,
        )
        self.assertIn("Preflight-only run did not pass", failed_md)
        self.assertNotIn("Preflight-only run passed", failed_md)


if __name__ == "__main__":
    unittest.main()
