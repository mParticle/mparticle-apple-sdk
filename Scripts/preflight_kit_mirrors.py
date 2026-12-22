#!/usr/bin/env python3
"""Preflight check for kit mirror destinations before Release - Publish mirrors kits.

Verifies every track in Kits/matrix.json has:
  1. An existing destination repository on GitHub.
  2. The rokt-releases GitHub App installed with contents:write permission
     (verified via GET /repos/{owner}/{repo}/installation using an App JWT,
     then minting a single-repository contents:read installation token per kit
     for git reads).
  3. Either an empty repository (clean first publish), a legacy tagged mirror
     without refs/heads/main, a fast-forwardable refs/heads/main that is an
     ancestor of the kit's subtree split, or mirror_force_push_main=true.
"""

from __future__ import annotations

import base64
import http.client
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Any

DEFAULT_DEST_ORG = "mparticle-integrations"
ALLOWED_DEST_ORGS: frozenset[str] = frozenset({DEFAULT_DEST_ORG.lower()})
ALLOWED_DEST_REPOS: frozenset[tuple[str, str]] = frozenset({("rokt", "rokt-sdk-plus-ios")})
DEFAULT_API_URL = "https://api.github.com"
TRANSIENT_HTTP_CODES = {429, 500, 502, 503, 504}
MAX_HTTP_ATTEMPTS = 3
RETRY_BACKOFF_SECONDS = 2.0
MAX_RETRY_AFTER_SECONDS = 60.0
GIT_REMOTE_TIMEOUT_SECONDS = 60
GIT_SUBTREE_TIMEOUT_SECONDS = 300
DEFAULT_TIMEOUT_MINUTES = 55
TIMEOUT_WARNING_RATIO = 0.80
JWT_TTL_SECONDS = 540
JWT_REFRESH_AFTER_SECONDS = 420
RELEASE_TAG_RE = re.compile(r"^refs/tags/v[0-9]")


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def create_app_jwt(client_id: str, private_key_pem: str, now: int | None = None) -> str:
    """Create a GitHub App RS256 JWT using the openssl CLI (stdlib only)."""
    issued_at = int(time.time()) if now is None else now
    header = _b64url(json.dumps({"alg": "RS256", "typ": "JWT"}, separators=(",", ":")).encode("utf-8"))
    payload = _b64url(
        json.dumps(
            {
                "iat": issued_at - 60,
                "exp": issued_at + JWT_TTL_SECONDS,
                "iss": client_id,
            },
            separators=(",", ":"),
        ).encode("utf-8")
    )
    signing_input = f"{header}.{payload}".encode("ascii")

    with tempfile.TemporaryDirectory() as tmpdir:
        key_path = os.path.join(tmpdir, "app.pem")
        fd = os.open(key_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write(private_key_pem)
                if not private_key_pem.endswith("\n"):
                    handle.write("\n")
        except Exception:
            try:
                os.unlink(key_path)
            except OSError:
                pass
            raise

        proc = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", key_path],
            input=signing_input,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        if proc.returncode != 0:
            err = proc.stderr.decode("utf-8", errors="replace").strip()
            raise RuntimeError(f"Failed to sign GitHub App JWT with openssl: {err}")
        signature = _b64url(proc.stdout)
    return f"{header}.{payload}.{signature}"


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


@dataclass
class CheckResult:
    kit_name: str
    dest_org: str
    dest_repo: str
    ok: bool
    status: str
    detail: str
    elapsed_s: float = 0.0
    split_elapsed_s: float | None = None


def format_duration(seconds: float) -> str:
    tenths = round(max(0.0, seconds) * 10)
    if tenths < 600:
        return f"{tenths / 10:.1f}s"
    minutes, rem_tenths = divmod(tenths, 600)
    return f"{minutes}m {rem_tenths / 10:04.1f}s"


def _parse_timeout_minutes(raw: str | None) -> int:
    if not raw:
        return DEFAULT_TIMEOUT_MINUTES
    try:
        val = int(raw.strip())
    except ValueError:
        return DEFAULT_TIMEOUT_MINUTES
    return val if val > 0 else DEFAULT_TIMEOUT_MINUTES


def _is_truthy_flag(value: Any) -> bool:
    return value is True or value == "true"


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


def _read_http_error_body(exc: urllib.error.HTTPError) -> tuple[dict[str, Any] | list[Any] | None, str]:
    if exc.fp is None:
        return None, ""
    try:
        raw = exc.read().decode("utf-8", errors="replace")
    except (http.client.HTTPException, TimeoutError, OSError):
        return None, ""
    parsed = None
    try:
        parsed = json.loads(raw) if raw.strip() else None
    except json.JSONDecodeError:
        parsed = None
    msg = parsed.get("message", raw.strip()) if isinstance(parsed, dict) else raw.strip()
    return parsed, str(msg)


def github_request(
    method: str,
    url: str,
    token: str,
    body: dict[str, Any] | None = None,
    *,
    max_attempts: int = MAX_HTTP_ATTEMPTS,
    backoff_seconds: float = RETRY_BACKOFF_SECONDS,
    urlopen_fn=_safe_urlopen,
) -> tuple[int, dict[str, Any] | list[Any] | None, str]:
    """Perform a GitHub REST API request with retries on transient failures."""
    data = None if body is None else json.dumps(body).encode("utf-8")
    headers = {
        "Accept": "application/vnd.github+json",
        "Authorization": f"Bearer {token}",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "mparticle-apple-sdk-release-preflight",
    }
    if data is not None:
        headers["Content-Type"] = "application/json"

    last_err = ""
    for attempt in range(1, max_attempts + 1):
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urlopen_fn(req, timeout=30) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                if not raw.strip():
                    return resp.status, None, ""
                try:
                    parsed = json.loads(raw)
                except json.JSONDecodeError:
                    return resp.status, None, "invalid JSON response"
                return resp.status, parsed, ""
        except urllib.error.HTTPError as exc:
            parsed, msg = _read_http_error_body(exc)
            if _is_transient_http(exc.code, msg, exc.headers) and attempt < max_attempts:
                time.sleep(_retry_delay_seconds(attempt, backoff_seconds, exc.headers))
                continue
            return exc.code, parsed, msg
        except (urllib.error.URLError, http.client.HTTPException, TimeoutError, OSError) as exc:
            last_err = str(exc.reason) if isinstance(exc, urllib.error.URLError) else str(exc)
            if attempt < max_attempts:
                time.sleep(backoff_seconds * attempt)
                continue
            return 0, None, f"network error: {last_err}"
    return 0, None, f"network error: {last_err}"


class _TokenMintAuthError(RuntimeError):
    """Raised when GitHub explicitly rejects the App JWT with HTTP 401 during token minting."""


def is_allowed_destination(
    dest_org: str,
    dest_repo: str,
    *,
    allowed_orgs: frozenset[str] = ALLOWED_DEST_ORGS,
    allowed_repos: frozenset[tuple[str, str]] = ALLOWED_DEST_REPOS,
) -> bool:
    """Return True if dest_org/dest_repo is within the allowed mirror publish destinations."""
    org_key = dest_org.lower()
    if org_key in allowed_orgs:
        return True
    return (org_key, dest_repo.lower()) in allowed_repos


def create_repo_read_token(
    api_url: str,
    installation_id: int,
    dest_repo: str,
    app_jwt: str,
    *,
    request_fn=github_request,
) -> str:
    """Mint a single-repository contents:read installation token for git reads."""
    url = f"{api_url}/app/installations/{installation_id}/access_tokens"
    payload = {
        "repositories": [dest_repo],
        "permissions": {"contents": "read"},
    }
    # Never replay POST after an ambiguous outcome (timeout/network/5xx) to avoid leaking unrevoked tokens.
    status, parsed, msg = request_fn("POST", url, app_jwt, payload, max_attempts=1)
    if status == 401:
        raise _TokenMintAuthError(
            f"Failed to mint read-only installation token for {dest_repo} (HTTP {status}: {msg})"
        )
    if status != 201 or not isinstance(parsed, dict):
        raise RuntimeError(
            f"Failed to mint read-only installation token for {dest_repo} (HTTP {status}: {msg})"
        )
    token = parsed.get("token")
    if not isinstance(token, str) or not token.strip():
        raise RuntimeError(f"GitHub returned an empty installation token for {dest_repo}.")
    token = token.strip()
    if os.environ.get("GITHUB_ACTIONS") == "true":
        print(f"::add-mask::{token}", flush=True)
    return token


def revoke_installation_token(
    api_url: str,
    token: str,
    *,
    request_fn=github_request,
    max_attempts: int = MAX_HTTP_ATTEMPTS,
) -> None:
    """Revoke a short-lived installation token after git reads finish, failing on unresolved errors."""
    try:
        status, _parsed, msg = request_fn(
            "DELETE",
            f"{api_url}/installation/token",
            token,
            max_attempts=max_attempts,
        )
    except (urllib.error.URLError, http.client.HTTPException, TimeoutError, OSError) as exc:
        raise RuntimeError("Failed to revoke read-only installation token (network error).") from exc
    if status != 204:
        safe_msg = str(msg).replace(token, "[REDACTED]") if token else str(msg)
        raise RuntimeError(
            f"Failed to revoke read-only installation token (HTTP {status}: {safe_msg})"
        )


def _git_auth_env(token: str) -> dict[str, str]:
    """Pass the GitHub Basic auth header via GIT_CONFIG_* env vars instead of CLI args."""
    encoded = base64.b64encode(f"x-access-token:{token}".encode("utf-8")).decode("ascii")
    env = os.environ.copy()
    env["GIT_CONFIG_COUNT"] = "1"
    env["GIT_CONFIG_KEY_0"] = "http.https://github.com/.extraheader"
    env["GIT_CONFIG_VALUE_0"] = f"AUTHORIZATION: basic {encoded}"
    return env


def ls_remote_refs(
    dest_org: str,
    dest_repo: str,
    token: str,
    *,
    max_attempts: int = MAX_HTTP_ATTEMPTS,
    backoff_seconds: float = RETRY_BACKOFF_SECONDS,
    timeout_seconds: int = GIT_REMOTE_TIMEOUT_SECONDS,
) -> tuple[dict[str, str], dict[str, str], list[str]]:
    """Return (heads, tags, all_refs) advertised by the destination repository."""
    url = f"https://github.com/{dest_org}/{dest_repo}.git"
    env = _git_auth_env(token)
    last_stderr = ""
    for attempt in range(1, max_attempts + 1):
        try:
            proc = subprocess.run(
                ["git", "ls-remote", url],
                env=env,
                capture_output=True,
                text=True,
                timeout=timeout_seconds,
                check=False,
            )
        except subprocess.TimeoutExpired:
            last_stderr = f"timed out after {timeout_seconds}s"
            if attempt < max_attempts:
                time.sleep(backoff_seconds * attempt)
                continue
            raise RuntimeError(f"git ls-remote failed for {dest_org}/{dest_repo}: {last_stderr}") from None
        if proc.returncode == 0:
            heads: dict[str, str] = {}
            tags: dict[str, str] = {}
            all_refs: list[str] = []
            for line in proc.stdout.splitlines():
                parts = line.split("\t", 1)
                if len(parts) != 2:
                    continue
                sha, ref = parts[0].strip(), parts[1].strip()
                all_refs.append(ref)
                if ref.startswith("refs/heads/"):
                    heads[ref] = sha
                elif ref.startswith("refs/tags/"):
                    tags[ref] = sha
            return heads, tags, all_refs
        last_stderr = proc.stderr.strip()
        if attempt < max_attempts:
            time.sleep(backoff_seconds * attempt)
    raise RuntimeError(f"git ls-remote failed for {dest_org}/{dest_repo}: {last_stderr}")


def parse_subtree_split_sha(stdout: str, local_path: str) -> str:
    """Extract the commit SHA from `git subtree split --prefix <path>` stdout."""
    lines = [line.strip() for line in stdout.splitlines() if line.strip()]
    if not lines:
        raise RuntimeError(f"git subtree split produced empty output for {local_path}")
    sha = lines[-1]
    if len(sha) != 40 or any(ch not in "0123456789abcdef" for ch in sha.lower()):
        raise RuntimeError(f"git subtree split returned unexpected output for {local_path}: {sha!r}")
    return sha


def compute_subtree_split_sha(
    local_path: str,
    *,
    repo_root: Path | None = None,
    timeout_seconds: int = GIT_SUBTREE_TIMEOUT_SECONDS,
) -> str:
    cwd = str(repo_root) if repo_root is not None else None
    try:
        proc = subprocess.run(
            ["git", "subtree", "split", "--prefix", local_path],
            cwd=cwd,
            capture_output=True,
            text=True,
            timeout=timeout_seconds,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise RuntimeError(
            f"git subtree split timed out after {timeout_seconds}s for {local_path}"
        ) from None
    if proc.returncode != 0:
        raise RuntimeError(f"git subtree split failed for {local_path}: {proc.stderr.strip()}")
    return parse_subtree_split_sha(proc.stdout, local_path)


def is_remote_main_ancestor_of_subtree(
    kit_name: str,
    local_path: str,
    dest_org: str,
    dest_repo: str,
    remote_main_sha: str,
    token: str,
    *,
    repo_root: Path | None = None,
    remote_url: str | None = None,
    split_sha_fn=compute_subtree_split_sha,
    split_timing_out: list[float] | None = None,
    max_attempts: int = MAX_HTTP_ATTEMPTS,
    backoff_seconds: float = RETRY_BACKOFF_SECONDS,
    timeout_seconds: int = GIT_REMOTE_TIMEOUT_SECONDS,
) -> bool:
    """Return True iff remote_main_sha is an ancestor of git subtree split for local_path."""
    cwd = str(repo_root) if repo_root is not None else None
    split_start = time.monotonic()
    try:
        split_sha = split_sha_fn(local_path, repo_root=repo_root)
    finally:
        if split_timing_out is not None:
            split_timing_out.append(time.monotonic() - split_start)

    target_url = remote_url if remote_url is not None else f"https://github.com/{dest_org}/{dest_repo}.git"
    temp_ref = f"refs/preflight/{kit_name}"
    fetch_cmd = ["git", "fetch", "--no-tags", target_url, f"refs/heads/main:{temp_ref}"]
    fetch_env = _git_auth_env(token) if remote_url is None else None

    try:
        last_err = ""
        fetched = False
        for attempt in range(1, max_attempts + 1):
            try:
                fetch_proc = subprocess.run(
                    fetch_cmd,
                    cwd=cwd,
                    env=fetch_env,
                    capture_output=True,
                    text=True,
                    timeout=timeout_seconds,
                    check=False,
                )
            except subprocess.TimeoutExpired:
                last_err = f"timed out after {timeout_seconds}s"
                if attempt < max_attempts:
                    time.sleep(backoff_seconds * attempt)
                    continue
                raise RuntimeError(
                    f"git fetch refs/heads/main failed for {dest_org}/{dest_repo}: {last_err}"
                ) from None
            if fetch_proc.returncode == 0:
                fetched = True
                break
            last_err = fetch_proc.stderr.strip()
            if attempt < max_attempts:
                time.sleep(backoff_seconds * attempt)
        if not fetched:
            raise RuntimeError(f"git fetch refs/heads/main failed for {dest_org}/{dest_repo}: {last_err}")

        anc_proc = subprocess.run(
            ["git", "merge-base", "--is-ancestor", remote_main_sha, split_sha],
            cwd=cwd,
            capture_output=True,
            text=True,
            timeout=timeout_seconds,
            check=False,
        )
        if anc_proc.returncode == 0:
            return True
        if anc_proc.returncode == 1:
            return False
        raise RuntimeError(f"git merge-base failed for {dest_org}/{dest_repo}: {anc_proc.stderr.strip()}")
    finally:
        subprocess.run(
            ["git", "update-ref", "-d", temp_ref],
            cwd=cwd,
            capture_output=True,
            text=True,
            check=False,
        )


def _has_release_tag(tags: dict[str, str]) -> bool:
    return any(RELEASE_TAG_RE.match(ref) for ref in tags)


def check_kit(
    kit: dict[str, Any],
    *,
    api_url: str,
    github_token: str,
    app_jwt: str,
    repo_root: Path,
    request_fn=github_request,
    ls_remote_fn=ls_remote_refs,
    ancestor_fn=is_remote_main_ancestor_of_subtree,
    refresh_jwt_fn: Callable[[], str] | None = None,
    allowed_orgs: frozenset[str] = ALLOWED_DEST_ORGS,
    allowed_repos: frozenset[tuple[str, str]] = ALLOWED_DEST_REPOS,
) -> CheckResult:
    kit_name = str(kit["name"])
    local_path = str(kit["local_path"])
    dest_org = str(kit.get("dest_org") or DEFAULT_DEST_ORG)
    dest_repo = str(kit["dest_repo"])
    force_push = _is_truthy_flag(kit.get("mirror_force_push_main", False))

    if not (repo_root / local_path).is_dir():
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="missing-local-path",
            detail=f"Local kit path '{local_path}' does not exist in checkout.",
        )

    if not is_allowed_destination(
        dest_org,
        dest_repo,
        allowed_orgs=allowed_orgs,
        allowed_repos=allowed_repos,
    ):
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="disallowed-destination",
            detail=f"Destination repository {dest_org}/{dest_repo} is not an allowed mirror destination.",
        )

    repo_url = (
        f"{api_url}/repos/{urllib.parse.quote(dest_org, safe='')}/{urllib.parse.quote(dest_repo, safe='')}"
    )
    current_jwt = app_jwt
    inst_url = f"{repo_url}/installation"
    inst_status, inst_body, inst_msg = request_fn("GET", inst_url, current_jwt)
    if inst_status == 401 and refresh_jwt_fn is not None:
        current_jwt = refresh_jwt_fn()
        inst_status, inst_body, inst_msg = request_fn("GET", inst_url, current_jwt)
    if inst_status == 404:
        repo_status, _, repo_msg = request_fn("GET", repo_url, github_token)
        if repo_status == 404:
            return CheckResult(
                kit_name=kit_name,
                dest_org=dest_org,
                dest_repo=dest_repo,
                ok=False,
                status="missing-repo",
                detail=(
                    f"Destination repository {dest_org}/{dest_repo} is missing or inaccessible (HTTP 404). "
                    "Verify repository visibility and rokt-releases App installation; if it does not exist, "
                    "create it empty (no README, .gitignore, or license) and install rokt-releases."
                ),
            )
        if repo_status == 200:
            return CheckResult(
                kit_name=kit_name,
                dest_org=dest_org,
                dest_repo=dest_repo,
                ok=False,
                status="app-not-installed",
                detail=(
                    f"Destination repository {dest_org}/{dest_repo} exists, but rokt-releases is not "
                    "installed on it. Install rokt-releases and have an org owner approve it."
                ),
            )
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="api-error",
            detail=(
                f"Could not verify {dest_org}/{dest_repo}: rokt-releases installation lookup returned "
                f"HTTP 404 and repo lookup returned HTTP {repo_status} ({repo_msg})."
            ),
        )
    if inst_status != 200 or not isinstance(inst_body, dict):
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="api-error",
            detail=(
                f"Could not verify rokt-releases installation permissions for "
                f"{dest_org}/{dest_repo} (HTTP {inst_status}: {inst_msg})."
            ),
        )
    inst_perms = inst_body.get("permissions")
    contents_perm = inst_perms.get("contents") if isinstance(inst_perms, dict) else None
    if contents_perm != "write":
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="app-no-write",
            detail=(
                f"rokt-releases installation on {dest_org}/{dest_repo} does not grant "
                f"contents:write (permissions.contents={contents_perm!r})."
            ),
        )
    inst_id = inst_body.get("id")
    if not isinstance(inst_id, int) or isinstance(inst_id, bool) or inst_id <= 0:
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="api-error",
            detail=(
                f"rokt-releases installation response for {dest_org}/{dest_repo} "
                "did not include a valid installation id."
            ),
        )

    try:
        repo_token = create_repo_read_token(
            api_url,
            inst_id,
            dest_repo,
            current_jwt,
            request_fn=request_fn,
        )
    except _TokenMintAuthError as exc:
        if refresh_jwt_fn is None:
            return CheckResult(
                kit_name=kit_name,
                dest_org=dest_org,
                dest_repo=dest_repo,
                ok=False,
                status="api-error",
                detail=str(exc),
            )
        current_jwt = refresh_jwt_fn()
        try:
            repo_token = create_repo_read_token(
                api_url,
                inst_id,
                dest_repo,
                current_jwt,
                request_fn=request_fn,
            )
        except Exception as retry_exc:
            return CheckResult(
                kit_name=kit_name,
                dest_org=dest_org,
                dest_repo=dest_repo,
                ok=False,
                status="api-error",
                detail=str(retry_exc),
            )
    except Exception as exc:
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="api-error",
            detail=str(exc),
        )

    result: CheckResult | None = None
    revoke_error: str | None = None
    try:
        try:
            heads, tags, all_refs = ls_remote_fn(dest_org, dest_repo, repo_token)
        except Exception as exc:
            result = CheckResult(
                kit_name=kit_name,
                dest_org=dest_org,
                dest_repo=dest_repo,
                ok=False,
                status="git-error",
                detail=str(exc),
            )
        else:
            if not all_refs:
                result = CheckResult(
                    kit_name=kit_name,
                    dest_org=dest_org,
                    dest_repo=dest_repo,
                    ok=True,
                    status="empty-ready",
                    detail="Destination repo is empty and ready for initial push.",
                )
            elif force_push:
                result = CheckResult(
                    kit_name=kit_name,
                    dest_org=dest_org,
                    dest_repo=dest_repo,
                    ok=True,
                    status="force-push-enabled",
                    detail="mirror_force_push_main=true is set for this track.",
                )
            else:
                remote_main_sha = heads.get("refs/heads/main")
                if remote_main_sha is None:
                    if _has_release_tag(tags):
                        result = CheckResult(
                            kit_name=kit_name,
                            dest_org=dest_org,
                            dest_repo=dest_repo,
                            ok=True,
                            status="existing-legacy-branch",
                            detail="Existing tagged mirror has no refs/heads/main; initial push will create main without force.",
                        )
                    else:
                        sample = ", ".join(sorted(all_refs)[:5])
                        result = CheckResult(
                            kit_name=kit_name,
                            dest_org=dest_org,
                            dest_repo=dest_repo,
                            ok=False,
                            status="not-empty",
                            detail=(
                                f"Destination repository {dest_org}/{dest_repo} is not empty (found refs without "
                                f"refs/heads/main or v* release tags: {sample}). Recreate it empty (no README, "
                                ".gitignore, or license) and reinstall rokt-releases."
                            ),
                        )
                else:
                    split_timings: list[float] = []
                    try:
                        ancestor_kwargs: dict[str, Any] = {"repo_root": repo_root}
                        if ancestor_fn is is_remote_main_ancestor_of_subtree:
                            ancestor_kwargs["split_timing_out"] = split_timings
                        is_ancestor = ancestor_fn(
                            kit_name,
                            local_path,
                            dest_org,
                            dest_repo,
                            remote_main_sha,
                            repo_token,
                            **ancestor_kwargs,
                        )
                    except Exception as exc:
                        result = CheckResult(
                            kit_name=kit_name,
                            dest_org=dest_org,
                            dest_repo=dest_repo,
                            ok=False,
                            status="git-error",
                            detail=str(exc),
                            split_elapsed_s=split_timings[0] if split_timings else None,
                        )
                    else:
                        split_elapsed_s = split_timings[0] if split_timings else None
                        if is_ancestor:
                            status_label = "existing-track" if _has_release_tag(tags) else "first-push-retry"
                            result = CheckResult(
                                kit_name=kit_name,
                                dest_org=dest_org,
                                dest_repo=dest_repo,
                                ok=True,
                                status=status_label,
                                detail=f"refs/heads/main ({remote_main_sha[:12]}) is an ancestor of {local_path}.",
                                split_elapsed_s=split_elapsed_s,
                            )
                        elif _has_release_tag(tags):
                            result = CheckResult(
                                kit_name=kit_name,
                                dest_org=dest_org,
                                dest_repo=dest_repo,
                                ok=False,
                                status="diverged-main",
                                detail=(
                                    f"Destination repository {dest_org}/{dest_repo} refs/heads/main ({remote_main_sha[:12]}) "
                                    f"has diverged from {local_path} subtree history."
                                ),
                                split_elapsed_s=split_elapsed_s,
                            )
                        else:
                            result = CheckResult(
                                kit_name=kit_name,
                                dest_org=dest_org,
                                dest_repo=dest_repo,
                                ok=False,
                                status="not-empty",
                                detail=(
                                    f"Destination repository {dest_org}/{dest_repo} is not empty (refs/heads/main is at "
                                    f"{remote_main_sha[:12]} with no v* release tags and is not an ancestor of {local_path} "
                                    "— likely created with a README, .gitignore, or license). Recreate it empty and reinstall "
                                    "rokt-releases."
                                ),
                                split_elapsed_s=split_elapsed_s,
                            )
    finally:
        try:
            revoke_installation_token(api_url, repo_token, request_fn=request_fn)
        except RuntimeError as exc:
            revoke_error = str(exc)

    if revoke_error is not None:
        if result is not None and not result.ok:
            return CheckResult(
                kit_name=result.kit_name,
                dest_org=result.dest_org,
                dest_repo=result.dest_repo,
                ok=False,
                status=result.status,
                detail=f"{result.detail} Cleanup also failed: {revoke_error}",
                split_elapsed_s=result.split_elapsed_s,
            )
        return CheckResult(
            kit_name=kit_name,
            dest_org=dest_org,
            dest_repo=dest_repo,
            ok=False,
            status="token-revoke-error",
            detail=revoke_error,
            split_elapsed_s=result.split_elapsed_s if result is not None else None,
        )

    assert result is not None
    return result


def render_summary(
    results: list[CheckResult],
    *,
    total_elapsed_s: float | None = None,
    timeout_minutes: int = DEFAULT_TIMEOUT_MINUTES,
    mode: str = "preflight",
) -> str:
    failed = [r for r in results if not r.ok]
    passed = [r for r in results if r.ok]
    total_s = total_elapsed_s if total_elapsed_s is not None else sum(r.elapsed_s for r in results)
    split_times = [r.split_elapsed_s for r in results if r.split_elapsed_s is not None]
    total_split_s = sum(split_times)
    budget_s = timeout_minutes * 60.0
    headroom_s = budget_s - total_s
    headroom_label = (
        f"-{format_duration(-headroom_s)} over budget" if headroom_s < 0 else format_duration(headroom_s)
    )

    heading = "## Kit Mirror Subtree Split Timing" if mode == "splits" else "## Kit Mirror Preflight"
    lines = [heading, ""]
    if mode == "splits":
        if failed:
            lines.append(f"**FAILED**: {len(failed)} of {len(results)} kit subtree split(s) failed.")
        else:
            lines.append(f"**PASSED**: timed all {len(results)} serial kit subtree split(s) (destination checks not run).")
    elif failed:
        lines.append(f"**FAILED**: {len(failed)} of {len(results)} kit destination(s) failed preflight.")
    else:
        lines.append(f"**PASSED**: all {len(results)} kit destination(s) are ready.")
    lines.append("")
    lines.append(
        f"Elapsed: **{format_duration(total_s)}** "
        f"(subtree splits: **{format_duration(total_split_s)}** across {len(split_times)}/{len(results)} kits) "
        f"vs **{timeout_minutes}m** job timeout (script headroom, excluding checkout: **{headroom_label}**)."
    )
    if total_s >= budget_s * TIMEOUT_WARNING_RATIO:
        pct = (total_s / budget_s) * 100.0 if budget_s > 0 else 100.0
        lines.append("")
        lines.append(
            f"> **WARNING: Preflight runtime used {pct:.0f}% of the {timeout_minutes}m timeout** — "
            "raise `timeout-minutes` on `preflight-kit-mirrors` or cache/reuse subtree splits."
        )
    lines.append("")

    ordered = failed + passed
    lines.append("| Kit | Destination | Status | Duration | Detail |")
    lines.append("|-----|-------------|--------|----------|--------|")
    for r in ordered:
        icon = "PASS" if r.ok else "FAIL"
        duration_cell = (
            f"{format_duration(r.elapsed_s)} (split {format_duration(r.split_elapsed_s)})"
            if r.split_elapsed_s is not None
            else format_duration(r.elapsed_s)
        )
        safe_detail = " ".join(r.detail.splitlines()).replace("|", "\\|")
        lines.append(
            f"| `{r.kit_name}` | `{r.dest_org}/{r.dest_repo}` | **{icon}** (`{r.status}`) | "
            f"{duration_cell} | {safe_detail} |"
        )
    lines.append("")
    return "\n".join(lines)


def time_all_splits(
    matrix: list[dict[str, Any]],
    *,
    repo_root: Path,
    split_sha_fn=None,
) -> tuple[list[CheckResult], float]:
    """Time serial git subtree split across every kit in matrix without remote API calls."""
    split_fn = compute_subtree_split_sha if split_sha_fn is None else split_sha_fn
    run_start = time.monotonic()
    results: list[CheckResult] = []
    for kit in matrix:
        kit_name = str(kit["name"])
        local_path = str(kit["local_path"])
        dest_org = str(kit.get("dest_org") or DEFAULT_DEST_ORG)
        dest_repo = str(kit["dest_repo"])
        kit_start = time.monotonic()
        if not (repo_root / local_path).is_dir():
            results.append(
                CheckResult(
                    kit_name=kit_name,
                    dest_org=dest_org,
                    dest_repo=dest_repo,
                    ok=False,
                    status="missing-local-path",
                    detail=f"Local kit path '{local_path}' does not exist in checkout.",
                    elapsed_s=time.monotonic() - kit_start,
                )
            )
            continue
        try:
            sha = split_fn(local_path, repo_root=repo_root)
            elapsed = time.monotonic() - kit_start
            results.append(
                CheckResult(
                    kit_name=kit_name,
                    dest_org=dest_org,
                    dest_repo=dest_repo,
                    ok=True,
                    status="split-timed",
                    detail=f"git subtree split -> {sha[:12]}",
                    elapsed_s=elapsed,
                    split_elapsed_s=elapsed,
                )
            )
        except Exception as exc:
            elapsed = time.monotonic() - kit_start
            results.append(
                CheckResult(
                    kit_name=kit_name,
                    dest_org=dest_org,
                    dest_repo=dest_repo,
                    ok=False,
                    status="git-error",
                    detail=str(exc),
                    elapsed_s=elapsed,
                    split_elapsed_s=elapsed,
                )
            )
    return results, time.monotonic() - run_start


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    # Pop the App private key before any child process starts.
    private_key_pem = os.environ.pop("SDK_RELEASE_GITHUB_APP_PRIVATE_KEY", "").strip()

    if args not in ([], ["--time-splits"]):
        print(f"::error::Unknown arguments: {' '.join(args)}. Usage: preflight_kit_mirrors.py [--time-splits]", file=sys.stderr)
        return 2
    time_splits_only = args == ["--time-splits"]

    matrix_path = Path(os.environ.get("MATRIX_PATH", "Kits/matrix.json"))
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY", "").strip()
    timeout_minutes = _parse_timeout_minutes(os.environ.get("PREFLIGHT_TIMEOUT_MINUTES"))

    repo_root = Path.cwd()
    if time_splits_only:
        matrix = json.loads(matrix_path.read_text(encoding="utf-8"))
        if not isinstance(matrix, list) or not matrix:
            print(f"::error::Kit matrix at {matrix_path} is empty or invalid.", file=sys.stderr)
            return 1
        results, total_elapsed_s = time_all_splits(matrix, repo_root=repo_root)
        for res in results:
            if res.ok:
                print(
                    f"[PASS] {res.kit_name} ({res.dest_org}/{res.dest_repo}): "
                    f"{res.status} in {format_duration(res.elapsed_s)} - {res.detail}"
                )
            else:
                print(
                    f"::error::{res.kit_name} ({res.dest_org}/{res.dest_repo}) "
                    f"({format_duration(res.elapsed_s)}): {res.detail}"
                )
        if total_elapsed_s >= timeout_minutes * 60.0 * TIMEOUT_WARNING_RATIO:
            print(
                f"::warning::Subtree split timing {format_duration(total_elapsed_s)} reached "
                f">=80% of the {timeout_minutes}m timeout.",
                file=sys.stderr,
            )
        summary_md = render_summary(
            results,
            total_elapsed_s=total_elapsed_s,
            timeout_minutes=timeout_minutes,
            mode="splits",
        )
        if summary_path:
            with open(summary_path, "a", encoding="utf-8") as fh:
                fh.write(summary_md)
        failed = [r for r in results if not r.ok]
        if failed:
            print(
                f"\nSubtree split timing failed for {len(failed)} of {len(results)} kit(s) "
                f"in {format_duration(total_elapsed_s)}.",
                file=sys.stderr,
            )
            return 1
        print(
            f"\nTimed {len(results)} serial subtree split(s) in {format_duration(total_elapsed_s)} "
            f"(budget {timeout_minutes}m)."
        )
        return 0

    api_url = os.environ.get("GITHUB_API_URL", DEFAULT_API_URL).rstrip("/")
    github_token = os.environ.get("GITHUB_TOKEN", "").strip()
    client_id = os.environ.get("SDK_RELEASE_GITHUB_CLIENT_ID", "").strip()

    if not github_token:
        print("::error::Missing GITHUB_TOKEN for destination repository lookup.", file=sys.stderr)
        return 1
    if not client_id or not private_key_pem:
        print(
            "::error::Missing SDK_RELEASE_GITHUB_CLIENT_ID or SDK_RELEASE_GITHUB_APP_PRIVATE_KEY "
            "for installation permission verification.",
            file=sys.stderr,
        )
        return 1

    matrix = json.loads(matrix_path.read_text(encoding="utf-8"))
    if not isinstance(matrix, list) or not matrix:
        print(f"::error::Kit matrix at {matrix_path} is empty or invalid.", file=sys.stderr)
        return 1

    run_start = time.monotonic()
    app_jwt = create_app_jwt(client_id, private_key_pem)
    jwt_created_at = time.monotonic()

    def get_fresh_jwt(*, force: bool = False) -> str:
        nonlocal app_jwt, jwt_created_at
        if force or time.monotonic() - jwt_created_at >= JWT_REFRESH_AFTER_SECONDS:
            app_jwt = create_app_jwt(client_id, private_key_pem)
            jwt_created_at = time.monotonic()
        return app_jwt

    results: list[CheckResult] = []

    for kit in matrix:
        kit_start = time.monotonic()
        res = check_kit(
            kit,
            api_url=api_url,
            github_token=github_token,
            app_jwt=get_fresh_jwt(),
            repo_root=repo_root,
            refresh_jwt_fn=lambda: get_fresh_jwt(force=True),
        )
        res.elapsed_s = time.monotonic() - kit_start
        results.append(res)
        split_note = f", split {format_duration(res.split_elapsed_s)}" if res.split_elapsed_s is not None else ""
        if res.ok:
            print(
                f"[PASS] {res.kit_name} ({res.dest_org}/{res.dest_repo}): "
                f"{res.status} ({format_duration(res.elapsed_s)}{split_note}) - {res.detail}"
            )
        else:
            print(
                f"::error::{res.kit_name} ({res.dest_org}/{res.dest_repo}) "
                f"({format_duration(res.elapsed_s)}{split_note}): {res.detail}"
            )

    total_elapsed_s = time.monotonic() - run_start
    if total_elapsed_s >= timeout_minutes * 60.0 * TIMEOUT_WARNING_RATIO:
        print(
            f"::warning::Preflight elapsed time {format_duration(total_elapsed_s)} reached "
            f">=80% of the {timeout_minutes}m timeout.",
            file=sys.stderr,
        )

    summary_md = render_summary(
        results,
        total_elapsed_s=total_elapsed_s,
        timeout_minutes=timeout_minutes,
    )
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as fh:
            fh.write(summary_md)

    failed = [r for r in results if not r.ok]
    if failed:
        print(
            f"\nPreflight failed for {len(failed)} of {len(results)} kit(s) "
            f"in {format_duration(total_elapsed_s)}.",
            file=sys.stderr,
        )
        return 1
    print(f"\nPreflight passed for all {len(results)} kit(s) in {format_duration(total_elapsed_s)}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
