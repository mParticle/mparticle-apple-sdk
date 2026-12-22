#!/usr/bin/env python3
"""Unit tests for preflight_kit_mirrors.py and release_publish_summary.py."""

from __future__ import annotations

import http.client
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
    def __init__(self, payload: dict | None, status: int = 200) -> None:
        self._data = b"" if payload is None else json.dumps(payload).encode("utf-8")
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
            "dest_org": "mparticle-integrations",
            "dest_repo": "example-kit-1",
        }
        base.update(overrides)
        return base

    def _installation_req(
        self,
        contents: str | None = "write",
        status: int = 200,
        inst_id: object = 123,
        token_status: int = 201,
        repo_token: str = "ghs_repo_read",
        dest_org: str = "mparticle-integrations",
        dest_repo: str = "example-kit-1",
        delete_status: int = 204,
        calls: list[tuple[str, str, str]] | None = None,
    ):
        def fake_req(method, url, token, body=None, **_kw):
            if calls is not None:
                calls.append((method, url, token))
            if method == "GET" and url.endswith(f"/repos/{dest_org}/{dest_repo}/installation"):
                self.assertEqual(token, "jwt_test")
                if status != 200:
                    return status, {"message": "error"}, "error"
                perms = {} if contents is None else {"contents": contents}
                return 200, {"id": inst_id, "permissions": perms}, ""
            if method == "POST" and url.endswith(f"/app/installations/{inst_id}/access_tokens"):
                self.assertEqual(token, "jwt_test")
                self.assertEqual(
                    body,
                    {"repositories": [dest_repo], "permissions": {"contents": "read"}},
                )
                if token_status != 201:
                    return token_status, {"message": "token error"}, "token error"
                return 201, {"token": repo_token}, ""
            if method == "DELETE" and url.endswith("/installation/token"):
                self.assertEqual(token, repo_token)
                if delete_status != 204:
                    return delete_status, {"message": f"revoke failed for {repo_token}"}, f"revoke failed for {repo_token}"
                return 204, None, ""
            raise AssertionError(f"unexpected call: {method} {url}")

        return fake_req

    def test_empty_destination_repo_passes_without_force_push(self) -> None:
        seen_tokens: list[str] = []
        calls: list[tuple[str, str, str]] = []

        def fake_ls(_o, _r, tok):
            seen_tokens.append(tok)
            return ({}, {}, [])

        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(calls=calls),
            ls_remote_fn=fake_ls,
        )
        self.assertTrue(res.ok)
        self.assertEqual(res.status, "empty-ready")
        self.assertEqual(seen_tokens, ["ghs_repo_read"])
        delete_calls = [c for c in calls if c[0] == "DELETE"]
        self.assertEqual(
            delete_calls,
            [("DELETE", "https://api.github.com/installation/token", "ghs_repo_read")],
        )

    def test_failed_git_read_still_revokes_issued_token(self) -> None:
        calls: list[tuple[str, str, str]] = []

        def failing_ls(_o, _r, _t):
            raise RuntimeError("ls-remote failed")

        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(calls=calls),
            ls_remote_fn=failing_ls,
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "git-error")
        delete_calls = [c for c in calls if c[0] == "DELETE"]
        self.assertEqual(
            delete_calls,
            [("DELETE", "https://api.github.com/installation/token", "ghs_repo_read")],
        )

        ancestor_calls: list[tuple[str, str, str]] = []

        def failing_ancestor(*_a, **_kw):
            raise RuntimeError("merge-base failed")

        res2 = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(calls=ancestor_calls),
            ls_remote_fn=lambda _o, _r, _t: (
                {"refs/heads/main": "1111111111111111111111111111111111111111"},
                {"refs/tags/v1.0.0": "1111111111111111111111111111111111111111"},
                ["refs/heads/main", "refs/tags/v1.0.0"],
            ),
            ancestor_fn=failing_ancestor,
        )
        self.assertFalse(res2.ok)
        self.assertEqual(res2.status, "git-error")
        delete_calls2 = [c for c in ancestor_calls if c[0] == "DELETE"]
        self.assertEqual(
            delete_calls2,
            [("DELETE", "https://api.github.com/installation/token", "ghs_repo_read")],
        )

    def test_disallowed_second_rokt_repo_rejected_before_installation_lookup_and_minting(self) -> None:
        calls: list[tuple[str, str, str]] = []
        res = preflight.check_kit(
            self._kit(dest_org="ROKT", dest_repo="other-rokt-repo"),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(
                dest_org="ROKT",
                dest_repo="other-rokt-repo",
                contents="write",
                calls=calls,
            ),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "disallowed-destination")
        self.assertEqual(calls, [])

        other_org_calls: list[tuple[str, str, str]] = []
        res_other_org = preflight.check_kit(
            self._kit(dest_org="other-org", dest_repo="example-kit-1"),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(
                dest_org="other-org",
                dest_repo="example-kit-1",
                contents="write",
                calls=other_org_calls,
            ),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertFalse(res_other_org.ok)
        self.assertEqual(res_other_org.status, "disallowed-destination")
        self.assertEqual(other_org_calls, [])

        allowed_calls: list[tuple[str, str, str]] = []
        res_allowed = preflight.check_kit(
            self._kit(dest_org="ROKT", dest_repo="rokt-sdk-plus-ios"),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(
                dest_org="ROKT",
                dest_repo="rokt-sdk-plus-ios",
                contents="write",
                calls=allowed_calls,
            ),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertTrue(res_allowed.ok)
        self.assertEqual(res_allowed.status, "empty-ready")
        self.assertEqual(len([c for c in allowed_calls if c[0] == "DELETE"]), 1)

    def test_token_revocation_failure_reports_kit_failure_without_leaking_token(self) -> None:
        secret_tok = "ghs_secret_do_not_log"
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(repo_token=secret_tok, delete_status=503),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "token-revoke-error")
        self.assertIn("503", res.detail)
        self.assertNotIn(secret_tok, res.detail)

    def test_token_revocation_retries_transient_503_and_succeeds(self) -> None:
        delete_attempts = {"n": 0}

        def fake_urlopen(req, timeout=30):
            if req.get_method() == "DELETE":
                delete_attempts["n"] += 1
                if delete_attempts["n"] == 1:
                    raise urllib.error.HTTPError(
                        req.full_url,
                        503,
                        "Service Unavailable",
                        {},
                        io.BytesIO(b'{"message":"temporary error"}'),
                    )
                return _FakeHTTPResponse({}, status=204)
            raise AssertionError(f"unexpected {req.get_method()} {req.full_url}")

        with mock.patch("time.sleep"):
            preflight.revoke_installation_token(
                "https://api.github.com",
                "ghs_retry_tok",
                request_fn=lambda *a, **kw: preflight.github_request(
                    *a, backoff_seconds=0.0, urlopen_fn=fake_urlopen, **kw
                ),
            )
        self.assertEqual(delete_attempts["n"], 2)

    def test_check_kit_refreshes_jwt_once_on_401_during_mint(self) -> None:
        mint_tokens: list[str] = []
        delete_calls: list[tuple[str, str, str]] = []

        def fake_req(method, url, token, body=None, **_kw):
            if method == "GET" and url.endswith("/repos/mparticle-integrations/example-kit-1/installation"):
                self.assertEqual(token, "jwt_stale")
                return 200, {"id": 123, "permissions": {"contents": "write"}}, ""
            if method == "POST" and url.endswith("/app/installations/123/access_tokens"):
                mint_tokens.append(token)
                if token == "jwt_stale":
                    return 401, {"message": "Bad credentials"}, "Bad credentials"
                self.assertEqual(token, "jwt_fresh")
                return 201, {"token": "ghs_after_refresh"}, ""
            if method == "DELETE" and url.endswith("/installation/token"):
                delete_calls.append((method, url, token))
                return 204, None, ""
            raise AssertionError(f"unexpected call: {method} {url}")

        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_stale",
            repo_root=self.root,
            request_fn=fake_req,
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
            refresh_jwt_fn=lambda: "jwt_fresh",
        )
        self.assertTrue(res.ok)
        self.assertEqual(res.status, "empty-ready")
        self.assertEqual(mint_tokens, ["jwt_stale", "jwt_fresh"])
        self.assertEqual(
            delete_calls,
            [("DELETE", "https://api.github.com/installation/token", "ghs_after_refresh")],
        )

    def test_read_scoped_token_with_write_installation_passes(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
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
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(status=500),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "api-error")

    def test_token_mint_failure_fails_closed_as_api_error(self) -> None:
        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=self._installation_req(token_status=422),
            ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "api-error")
        self.assertIn("422", res.detail)

    def test_missing_installation_id_fails_closed_as_api_error(self) -> None:
        for bad_id in (None, 0, True, "123"):
            res = preflight.check_kit(
                self._kit(),
                api_url="https://api.github.com",
                github_token="ght",
                app_jwt="jwt_test",
                repo_root=self.root,
                request_fn=self._installation_req(inst_id=bad_id),
                ls_remote_fn=lambda _o, _r, _t: ({}, {}, []),
            )
            self.assertFalse(res.ok)
            self.assertEqual(res.status, "api-error")
            self.assertIn("installation id", res.detail)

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
        def fake_req(method, url, token, _body=None, **_kw):
            if method == "GET" and url.endswith("/repos/mparticle-integrations/example-kit-1/installation"):
                self.assertEqual(token, "jwt_test")
                return 404, {"message": "Not Found"}, "Not Found"
            if method == "GET" and url.endswith("/repos/mparticle-integrations/example-kit-1"):
                self.assertEqual(token, "ght")
                return 404, {"message": "Not Found"}, "Not Found"
            raise AssertionError(f"unexpected call: {method} {url}")

        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
            github_token="ght",
            app_jwt="jwt_test",
            repo_root=self.root,
            request_fn=fake_req,
        )
        self.assertFalse(res.ok)
        self.assertEqual(res.status, "missing-repo")
        self.assertIn("missing or inaccessible", res.detail.lower())
        self.assertIn("visibility", res.detail.lower())

    def test_repo_exists_without_rokt_releases_fails_clearly(self) -> None:
        def fake_req(method, url, token, _body=None, **_kw):
            if method == "GET" and url.endswith("/repos/mparticle-integrations/example-kit-1/installation"):
                self.assertEqual(token, "jwt_test")
                return 404, {"message": "Not Found"}, "Not Found"
            if method == "GET" and url.endswith("/repos/mparticle-integrations/example-kit-1"):
                self.assertEqual(token, "ght")
                return 200, {"id": 999}, ""
            raise AssertionError(f"unexpected call: {method} {url}")

        res = preflight.check_kit(
            self._kit(),
            api_url="https://api.github.com",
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

    def test_create_repo_read_token_scopes_to_single_repo_and_masks_in_ci(self) -> None:
        def fake_req(method, url, token, body=None, **_kw):
            self.assertEqual(method, "POST")
            self.assertEqual(url, "https://api.github.com/app/installations/456/access_tokens")
            self.assertEqual(token, "jwt_test")
            self.assertEqual(
                body,
                {"repositories": ["example-kit-1"], "permissions": {"contents": "read"}},
            )
            return 201, {"token": "ghs_scoped_read"}, ""

        buf = io.StringIO()
        with (
            mock.patch.dict(os.environ, {"GITHUB_ACTIONS": "true"}, clear=False),
            mock.patch("sys.stdout", buf),
        ):
            tok = preflight.create_repo_read_token(
                "https://api.github.com",
                456,
                "example-kit-1",
                "jwt_test",
                request_fn=fake_req,
            )
        self.assertEqual(tok, "ghs_scoped_read")
        self.assertIn("::add-mask::ghs_scoped_read\n", buf.getvalue())

        with self.assertRaises(RuntimeError):
            preflight.create_repo_read_token(
                "https://api.github.com",
                456,
                "example-kit-1",
                "jwt_test",
                request_fn=lambda *_a, **_kw: (201, {"token": ""}, ""),
            )

    def test_create_repo_read_token_does_not_replay_post_after_timeout(self) -> None:
        issued_posts: list[str] = []

        def fake_urlopen(req, timeout=30):
            self.assertEqual(req.get_method(), "POST")
            issued_posts.append(req.full_url)
            raise TimeoutError("timed out after server issued token")

        with mock.patch("time.sleep"), self.assertRaises(RuntimeError):
            preflight.create_repo_read_token(
                "https://api.github.com",
                456,
                "example-kit-1",
                "jwt_test",
                request_fn=lambda *a, **kw: preflight.github_request(
                    *a, backoff_seconds=0.0, urlopen_fn=fake_urlopen, **kw
                ),
            )
        self.assertEqual(len(issued_posts), 1)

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

    def _run_main_with_truncated_delete_503(self, *, fail_all_attempts: bool):
        (self.root / "Kits" / "example" / "example-2").mkdir(parents=True)
        matrix_path = self.root / "matrix.json"
        matrix_path.write_text(
            json.dumps(
                [
                    self._kit(name="example-1", dest_repo="example-kit-1"),
                    self._kit(
                        name="example-2",
                        local_path="Kits/example/example-2",
                        dest_repo="example-kit-2",
                    ),
                ]
            ),
            encoding="utf-8",
        )
        summary_path = self.root / "summary.md"
        tokens_by_repo = {
            "example-kit-1": "ghs_secret_kit_1",
            "example-kit-2": "ghs_secret_kit_2",
        }
        delete_attempts: dict[str, int] = {"ghs_secret_kit_1": 0, "ghs_secret_kit_2": 0}
        ls_remote_repos: list[str] = []

        class _TruncatedStream:
            def read(self) -> bytes:
                raise http.client.IncompleteRead(b'{"message":"trun', expected=32)

            def close(self) -> None:
                return None

        def fake_urlopen(req, timeout=30):
            method = req.get_method()
            url = req.full_url
            auth = req.headers.get("Authorization", "")
            if method == "GET" and url.endswith("/installation"):
                inst_id = 101 if "example-kit-1" in url else 102
                return _FakeHTTPResponse({"id": inst_id, "permissions": {"contents": "write"}})
            if method == "POST" and url.endswith("/access_tokens"):
                repo = json.loads(req.data.decode("utf-8"))["repositories"][0]
                return _FakeHTTPResponse({"token": tokens_by_repo[repo]}, status=201)
            if method == "DELETE" and url.endswith("/installation/token"):
                tok = auth.removeprefix("Bearer ")
                delete_attempts[tok] += 1
                if tok == "ghs_secret_kit_1" and (fail_all_attempts or delete_attempts[tok] == 1):
                    raise urllib.error.HTTPError(
                        url, 503, "Service Unavailable", {}, _TruncatedStream()
                    )
                return _FakeHTTPResponse(None, status=204)
            raise AssertionError(f"unexpected request: {method} {url}")

        def fake_ls_remote(_org: str, repo: str, _token: str):
            ls_remote_repos.append(repo)
            return {}, {}, []

        orig_check_kit = preflight.check_kit

        def check_kit_with_fake_git(*args, **kwargs):
            kwargs.setdefault("ls_remote_fn", fake_ls_remote)
            return orig_check_kit(*args, **kwargs)

        env = {
            "MATRIX_PATH": str(matrix_path),
            "GITHUB_TOKEN": "ghs_workflow",
            "SDK_RELEASE_GITHUB_CLIENT_ID": "Iv1.testclient",
            "SDK_RELEASE_GITHUB_APP_PRIVATE_KEY": "synthetic-test-key-value",
            "GITHUB_STEP_SUMMARY": str(summary_path),
        }
        with (
            mock.patch.dict(os.environ, env, clear=True),
            mock.patch("time.sleep"),
            mock.patch.object(preflight, "create_app_jwt", return_value="jwt_test"),
            mock.patch.object(preflight._SAFE_OPENER, "open", side_effect=fake_urlopen),
            mock.patch.object(preflight, "check_kit", side_effect=check_kit_with_fake_git),
            mock.patch.object(preflight.Path, "cwd", return_value=self.root),
        ):
            rc = preflight.main([])
        return rc, delete_attempts, ls_remote_repos, summary_path.read_text(encoding="utf-8")

    def test_main_retries_truncated_503_on_delete_and_runs_next_kit(self) -> None:
        rc, delete_attempts, ls_remote_repos, summary_md = self._run_main_with_truncated_delete_503(
            fail_all_attempts=False
        )
        self.assertEqual(rc, 0)
        self.assertEqual(delete_attempts["ghs_secret_kit_1"], 2)
        self.assertEqual(delete_attempts["ghs_secret_kit_2"], 1)
        self.assertEqual(ls_remote_repos, ["example-kit-1", "example-kit-2"])
        self.assertIn("`example-1`", summary_md)
        self.assertIn("`example-2`", summary_md)
        self.assertNotIn("token-revoke-error", summary_md)

    def test_main_records_repeated_truncated_503_on_delete_and_runs_next_kit(self) -> None:
        rc, delete_attempts, ls_remote_repos, summary_md = self._run_main_with_truncated_delete_503(
            fail_all_attempts=True
        )
        self.assertEqual(rc, 1)
        self.assertEqual(delete_attempts["ghs_secret_kit_1"], preflight.MAX_HTTP_ATTEMPTS)
        self.assertEqual(delete_attempts["ghs_secret_kit_2"], 1)
        self.assertEqual(ls_remote_repos, ["example-kit-1", "example-kit-2"])
        self.assertIn("`example-1`", summary_md)
        self.assertIn("`example-2`", summary_md)
        self.assertIn("token-revoke-error", summary_md)
        self.assertIn("HTTP 503", summary_md)
        self.assertNotIn("ghs_secret_kit_1", summary_md)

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
        self.assertIn("script headroom, excluding checkout: **4m 10.0s**", md)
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

    @unittest.skipUnless(RELEASE_PUBLISH_WORKFLOW.parent.is_dir(), "workflows folder is not in this checkout")
    def test_preflight_job_has_no_unscoped_github_app_token_step(self) -> None:
        workflow = RELEASE_PUBLISH_WORKFLOW.read_text(encoding="utf-8")
        job = workflow.split("  preflight-kit-mirrors:\n", 1)[1].split("\n  build-kits:\n", 1)[0]
        self.assertNotIn("actions/create-github-app-token", job)
        self.assertNotIn("TOKEN_MPARTICLE_INTEGRATIONS", job)
        self.assertNotIn("TOKEN_ROKT", job)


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


class KitXCFrameworkScriptTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.build_script = SCRIPTS_DIR / "build_kit_xcframework.sh"
        self.import_script = SCRIPTS_DIR / "verify_kit_xcframework_import.sh"

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _run_bash(self, body: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["bash", "-euo", "pipefail", "-c", body],
            capture_output=True,
            text=True,
            check=False,
        )

    def _write_matrix(self, entries: list[dict]) -> Path:
        path = self.root / "matrix.json"
        path.write_text(json.dumps(entries), encoding="utf-8")
        return path

    def test_load_kit_config_rejects_malformed_dynamic_xcframework(self) -> None:
        cases = [
            ("false", False, "must be an object"),
            ("list", [], "must be an object"),
            ("string", "bad", "must be an object"),
            ("empty-dict", {}, "missing 'scheme'"),
            ("missing-module", {"scheme": "Kit-Dynamic"}, "missing 'module'"),
        ]
        for label, bad_value, expected in cases:
            with self.subTest(label=label):
                matrix = self._write_matrix(
                    [
                        {
                            "name": "kit-a",
                            "local_path": "Kits/a",
                            "dynamic_xcframework": bad_value,
                            "schemes": [{"module": "mParticle_KitA", "destination": "iOS"}],
                        }
                    ]
                )
                proc = self._run_bash(
                    f'source "{self.build_script}"\n'
                    f'ROOT="{self.root}"\n'
                    f'MATRIX_JSON="{matrix}"\n'
                    f'init_kit_paths "kit-a"\n'
                    f"load_kit_config\n"
                )
                self.assertNotEqual(proc.returncode, 0)
                self.assertIn(expected, proc.stderr)

    def test_load_kit_config_accepts_absent_or_null_dynamic_as_package_mode(self) -> None:
        for label, entry in [
            ("absent", {"name": "kit-a", "local_path": "Kits/a", "schemes": [{"module": "mParticle_KitA", "destination": "iOS"}]}),
            ("null", {"name": "kit-a", "local_path": "Kits/a", "dynamic_xcframework": None, "schemes": [{"module": "mParticle_KitA", "destination": "iOS"}]}),
        ]:
            with self.subTest(label=label):
                matrix = self._write_matrix([entry])
                proc = self._run_bash(
                    f'source "{self.build_script}"\n'
                    f'ROOT="{self.root}"\n'
                    f'MATRIX_JSON="{matrix}"\n'
                    f'init_kit_paths "kit-a"\n'
                    f"load_kit_config >/dev/null\n"
                    f'kit_field dynamic\n'
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertEqual(proc.stdout.strip(), "no")

    def test_stage_package_fails_fast_when_privacy_manifest_missing(self) -> None:
        kit_dir = self.root / "Kits" / "demo"
        (kit_dir / "Sources" / "DemoKit" / "include").mkdir(parents=True)
        (kit_dir / "Package.swift").write_text(
            'let package = Package(\n'
            '  name: "DemoKit",\n'
            '  products: [.library(name: "DemoKit", targets: ["DemoKit"])],\n'
            '  dependencies: [.package(path: "../../../")],\n'
            '  targets: [.target(name: "DemoKit", resources: [.process("PrivacyInfo.xcprivacy")])]\n'
            ')\n',
            encoding="utf-8",
        )
        matrix = self._write_matrix(
            [
                {
                    "name": "demo",
                    "local_path": "Kits/demo",
                    "schemes": [{"module": "mParticle_Demo", "destination": "iOS"}],
                }
            ]
        )
        dump_json = json.dumps(
            {
                "name": "DemoKit",
                "products": [{"type": {"library": ["dynamic"]}, "targets": ["DemoKit"]}],
                "targets": [{"name": "DemoKit", "settings": [{"kind": {"define": "NS_BLOCK_ASSERTIONS=1"}}]}],
            }
        )
        proc = self._run_bash(
            f'source "{self.build_script}"\n'
            f'ROOT="{self.root}"\n'
            f'MATRIX_JSON="{matrix}"\n'
            f'init_kit_paths "demo"\n'
            f"load_kit_config >/dev/null\n"
            f'MODULE="$(kit_field module)"\n'
            f"swift() {{ printf '%s\\n' '{dump_json}'; }}\n"
            f"stage_package\n"
        )
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("Missing privacy manifest", proc.stderr)

    def test_complete_framework_handles_existing_and_missing_plist_signature(self) -> None:
        for label, set_rc, expected_calls in [
            ("preexisting-key", 0, ["Set :CFBundleSignature ????"]),
            ("missing-key", 1, ["Set :CFBundleSignature ????", "Add :CFBundleSignature string ????"]),
        ]:
            with self.subTest(label=label):
                case_dir = self.root / label
                stage_headers = case_dir / "stage" / "include"
                framework = case_dir / "mParticle_Demo.framework"
                stage_headers.mkdir(parents=True)
                framework.mkdir(parents=True)
                (stage_headers / "mParticle_Demo.h").write_text("// header\n", encoding="utf-8")
                (framework / "mParticle_Demo").write_bytes(b"bin")
                (framework / "Info.plist").write_text("<plist/>\n", encoding="utf-8")
                manifest = case_dir / "PrivacyInfo.xcprivacy"
                manifest.write_text("<plist/>\n", encoding="utf-8")
                log_file = case_dir / "plistbuddy.log"

                proc = self._run_bash(
                    f'source "{self.build_script}"\n'
                    f'MODULE="mParticle_Demo"\n'
                    f'STAGE_DIR="{case_dir}/stage"\n'
                    f'HEADERS_DIR="include"\n'
                    f'PRIVACY_MANIFEST="{manifest}"\n'
                    f'PLIST_BUDDY="fake_plist_buddy"\n'
                    f'fake_plist_buddy() {{\n'
                    f'  echo "$2" >> "{log_file}"\n'
                    f'  if [[ "$2" == Set* ]]; then return {set_rc}; fi\n'
                    f'  return 0\n'
                    f'}}\n'
                    f'complete_framework "{framework}"\n'
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
                self.assertTrue((framework / "PrivacyInfo.xcprivacy").is_file())
                self.assertEqual(log_file.read_text(encoding="utf-8").splitlines(), expected_calls)

    def test_complete_framework_fails_fast_when_staged_manifest_missing(self) -> None:
        case_dir = self.root / "missing-staged"
        stage_headers = case_dir / "stage" / "include"
        framework = case_dir / "mParticle_Demo.framework"
        stage_headers.mkdir(parents=True)
        framework.mkdir(parents=True)
        (stage_headers / "mParticle_Demo.h").write_text("// header\n", encoding="utf-8")
        (framework / "mParticle_Demo").write_bytes(b"bin")

        proc = self._run_bash(
            f'source "{self.build_script}"\n'
            f'MODULE="mParticle_Demo"\n'
            f'STAGE_DIR="{case_dir}/stage"\n'
            f'HEADERS_DIR="include"\n'
            f'PRIVACY_MANIFEST="{case_dir}/absent.xcprivacy"\n'
            f'complete_framework "{framework}"\n'
        )
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("Missing staged privacy manifest", proc.stderr)

    def _make_fake_xcframework(self, name: str, slices: list[str], module: str = "mParticle_Demo") -> Path:
        xcf = self.root / f"{name}.xcframework"
        for slice_name in slices:
            fw = xcf / slice_name / f"{module}.framework"
            fw.mkdir(parents=True)
            (fw / module).write_bytes(b"macho")
        return xcf

    def test_verify_version_symbol_checks_every_arch_of_device_and_simulator_slices(self) -> None:
        xcf = self._make_fake_xcframework("ok", ["ios-arm64", "ios-arm64_x86_64-simulator"])
        proc = self._run_bash(
            f'source "{self.import_script}"\n'
            f'xcrun() {{\n'
            f'  if [[ "$1" == "lipo" ]]; then\n'
            f'    if [[ "$3" == *simulator* ]]; then echo "x86_64 arm64"; else echo "arm64"; fi\n'
            f'    return 0\n'
            f'  fi\n'
            f'  if [[ "$1" == "nm" ]]; then\n'
            f'    echo "0000000000000000 S _mParticle_DemoVersionNumber"\n'
            f'    return 0\n'
            f'  fi\n'
            f'  return 1\n'
            f'}}\n'
            f'verify_version_symbol "{xcf}" "mParticle_Demo" "ios"\n'
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("(ios-arm64, arm64)", proc.stdout)
        self.assertIn("(ios-arm64_x86_64-simulator, x86_64)", proc.stdout)
        self.assertIn("(ios-arm64_x86_64-simulator, arm64)", proc.stdout)

    def test_verify_version_symbol_fails_when_one_arch_missing_export(self) -> None:
        xcf = self._make_fake_xcframework("bad-arch", ["ios-arm64", "ios-arm64_x86_64-simulator"])
        proc = self._run_bash(
            f'source "{self.import_script}"\n'
            f'xcrun() {{\n'
            f'  if [[ "$1" == "lipo" ]]; then\n'
            f'    if [[ "$3" == *simulator* ]]; then echo "x86_64 arm64"; else echo "arm64"; fi\n'
            f'    return 0\n'
            f'  fi\n'
            f'  if [[ "$1" == "nm" ]]; then\n'
            f'    if [[ "$3" == "x86_64" ]]; then echo ""; else echo "0000 S _mParticle_DemoVersionNumber"; fi\n'
            f'    return 0\n'
            f'  fi\n'
            f'  return 1\n'
            f'}}\n'
            f'verify_version_symbol "{xcf}" "mParticle_Demo" "ios"\n'
        )
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("(ios-arm64_x86_64-simulator, x86_64) does not export", proc.stderr)

    def test_verify_version_symbol_fails_when_device_slice_missing_export_or_absent(self) -> None:
        xcf_missing_sym = self._make_fake_xcframework("bad-dev", ["tvos-arm64", "tvos-arm64_x86_64-simulator"])
        proc = self._run_bash(
            f'source "{self.import_script}"\n'
            f'xcrun() {{\n'
            f'  if [[ "$1" == "lipo" ]]; then echo "arm64"; return 0; fi\n'
            f'  if [[ "$1" == "nm" ]]; then\n'
            f'    if [[ "$5" == *simulator* ]]; then echo "0000 S _mParticle_DemoVersionNumber"; else echo ""; fi\n'
            f'    return 0\n'
            f'  fi\n'
            f'  return 1\n'
            f'}}\n'
            f'verify_version_symbol "{xcf_missing_sym}" "mParticle_Demo" "tvos"\n'
        )
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("(tvos-arm64, arm64) does not export", proc.stderr)

        xcf_no_device = self._make_fake_xcframework("no-dev", ["tvos-arm64_x86_64-simulator"])
        proc2 = self._run_bash(
            f'source "{self.import_script}"\n'
            f'xcrun() {{\n'
            f'  if [[ "$1" == "lipo" ]]; then echo "arm64"; return 0; fi\n'
            f'  if [[ "$1" == "nm" ]]; then echo "0000 S _mParticle_DemoVersionNumber"; return 0; fi\n'
            f'  return 1\n'
            f'}}\n'
            f'verify_version_symbol "{xcf_no_device}" "mParticle_Demo" "tvos"\n'
        )
        self.assertNotEqual(proc2.returncode, 0)
        self.assertIn("Expected both tvos device and simulator slices", proc2.stderr)


if __name__ == "__main__":
    unittest.main()
