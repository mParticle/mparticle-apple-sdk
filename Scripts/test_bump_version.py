#!/usr/bin/env python3
"""Unit tests for Scripts/bump_version.sh."""

from __future__ import annotations

import json
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
BUMP_SCRIPT = SCRIPTS_DIR / "bump_version.sh"

CORE_PODSPECS = (
    "mParticle-Apple-SDK.podspec",
    "mParticle-Apple-SDK-ObjC.podspec",
    "mParticle-Apple-SDK-Swift.podspec",
    "mParticle-SwiftUI.podspec",
)

ROKT_KIT = "Kits/rokt/rokt/Sources/mParticle-Rokt-Internal/MPRoktKitImplementation.swift"
SDK_PLUS = "Kits/rokt-sdk-plus/rokt-sdk-plus-ios/Sources/RoktSDKPlus/RoktSDKPlus.swift"
SDK_PLUS_PACKAGE = "Kits/rokt-sdk-plus/rokt-sdk-plus-ios/Package.swift"
CLEVERTAP_KIT = "Kits/clevertap/clevertap-7/Sources/mParticle-CleverTap/MPKitCleverTap.m"
BRANCH_KIT = "Kits/branchmetrics/branchmetrics-3/Sources/mParticle-BranchMetrics/MPKitBranchMetrics.m"
SAMPLE_KIT_PODSPEC = "Kits/example/example-1/mParticle-Example-1.podspec"
SAMPLE_KIT_2_PODSPEC = "Kits/example/example-2/mParticle-Example-2.podspec"
SAMPLE_KIT_PACKAGE = "Kits/example/example-1/Package.swift"
SPM_ONLY_KIT_PACKAGE = "Kits/spm-only/spm-only-kit/Package.swift"


def _write(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def _snapshot_tree(root: Path) -> dict[str, bytes]:
    if not root.exists():
        return {}
    return {
        str(p.relative_to(root)): p.read_bytes()
        for p in sorted(root.rglob("*"))
        if p.is_file()
    }


def _seed_tree(root: Path, version: str = "8.32.2") -> None:
    _write(root / "VERSION", f"{version}\n")
    for idx, spec in enumerate(CORE_PODSPECS):
        quote = "'" if idx % 2 else '"'
        _write(
            root / spec,
            f"Pod::Spec.new do |s|\n  s.version          = {quote}{version}{quote}\nend\n",
        )
    _write(
        root / "mParticle-Apple-SDK" / "MPIConstants.m",
        f'NSString *const kMParticleSDKVersion = @"{version}";\n',
    )
    _write(
        root / "Framework" / "Info.plist",
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        "<plist version=\"1.0\">\n<dict>\n"
        "\t<key>CFBundleExecutable</key>\n"
        "\t<string>${EXECUTABLE_NAME}</string>\n"
        "\t<key>CFBundleShortVersionString</key>\n"
        f"\t<string>{version}</string>\n"
        "</dict>\n</plist>\n",
    )
    _write(
        root / "Kits" / "matrix.json",
        json.dumps(
            [
                {"name": "example-1", "podspec": SAMPLE_KIT_PODSPEC},
                {"name": "spm-only-kit", "local_path": "Kits/spm-only/spm-only-kit"},
                {"name": "example-2", "podspec": SAMPLE_KIT_2_PODSPEC},
            ],
            indent=2,
        )
        + "\n",
    )
    _write(
        root / SAMPLE_KIT_PODSPEC,
        "Pod::Spec.new do |s|\n"
        f'  s.version = "{version}"\n'
        "  s.dependency 'mParticle-Apple-SDK/mParticle', '~> 8.0'\n"
        "end\n",
    )
    _write(
        root / SAMPLE_KIT_2_PODSPEC,
        "Pod::Spec.new do |s|\n"
        f"  s.version = '{version}'\n"
        "  s.dependency 'mParticle-Apple-SDK', '~> 8.0'\n"
        "end\n",
    )
    _write(
        root / SAMPLE_KIT_PACKAGE,
        'let version = "8.10.0"\n',
    )
    _write(
        root / SPM_ONLY_KIT_PACKAGE,
        'let version = "8.10.0"\n',
    )
    _write(
        root / ROKT_KIT,
        f'struct MPRoktKitImplementation {{ static let kitVersion = "{version}" }}\n',
    )
    _write(
        root / SDK_PLUS,
        f'public enum RoktSDKPlus {{ public static let version = "{version}" }}\n',
    )
    _write(
        root / SDK_PLUS_PACKAGE,
        f'let version = "{version}"\n',
    )
    _write(
        root / CLEVERTAP_KIT,
        f'static NSString *const kLibVersion = @"{version}";\n',
    )
    _write(
        root / BRANCH_KIT,
        f'[branch registerPluginName:@"mParticleKit" version:@"{version}"];\n',
    )


class BumpVersionTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        _seed_tree(self.root, version="8.32.2")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _run_bump(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["sh", str(BUMP_SCRIPT), *args],
            cwd=str(self.root),
            capture_output=True,
            text=True,
            check=False,
        )

    def _assert_core_version(self, expected: str) -> None:
        self.assertEqual((self.root / "VERSION").read_text(encoding="utf-8").strip(), expected)
        for spec in CORE_PODSPECS:
            self.assertIn(f'"{expected}"', (self.root / spec).read_text(encoding="utf-8"))
        self.assertIn(
            f'kMParticleSDKVersion = @"{expected}"',
            (self.root / "mParticle-Apple-SDK" / "MPIConstants.m").read_text(encoding="utf-8"),
        )
        plist = (self.root / "Framework" / "Info.plist").read_text(encoding="utf-8")
        self.assertIn("<string>${EXECUTABLE_NAME}</string>", plist)
        self.assertIn(f"<string>{expected}</string>", plist)

    def test_script_has_executable_bit(self) -> None:
        self.assertTrue(bool(BUMP_SCRIPT.stat().st_mode & stat.S_IXUSR))

    def test_default_mode_bumps_core_and_kit_files(self) -> None:
        res = self._run_bump("8.32.3", "patch")
        self.assertEqual(res.returncode, 0, msg=res.stderr)
        self._assert_core_version("8.32.3")

        kit_spec = (self.root / SAMPLE_KIT_PODSPEC).read_text(encoding="utf-8")
        self.assertIn('s.version = "8.32.3"', kit_spec)
        self.assertIn("'~> 8.0'", kit_spec)
        kit2_spec = (self.root / SAMPLE_KIT_2_PODSPEC).read_text(encoding="utf-8")
        self.assertIn('s.version = "8.32.3"', kit2_spec)
        self.assertIn("'~> 8.0'", kit2_spec)
        self.assertIn('let version = "8.10.0"', (self.root / SAMPLE_KIT_PACKAGE).read_text(encoding="utf-8"))
        self.assertIn('let version = "8.10.0"', (self.root / SPM_ONLY_KIT_PACKAGE).read_text(encoding="utf-8"))
        self.assertIn('static let kitVersion = "8.32.3"', (self.root / ROKT_KIT).read_text(encoding="utf-8"))
        self.assertIn('public static let version = "8.32.3"', (self.root / SDK_PLUS).read_text(encoding="utf-8"))
        self.assertIn('let version = "8.32.3"', (self.root / SDK_PLUS_PACKAGE).read_text(encoding="utf-8"))
        self.assertIn('kLibVersion = @"8.32.3"', (self.root / CLEVERTAP_KIT).read_text(encoding="utf-8"))
        self.assertIn(
            'registerPluginName:@"mParticleKit" version:@"8.32.3"',
            (self.root / BRANCH_KIT).read_text(encoding="utf-8"),
        )

    def test_default_mode_major_bump_updates_kit_pins(self) -> None:
        res = self._run_bump("9.0.0", "major")
        self.assertEqual(res.returncode, 0, msg=res.stderr)
        self._assert_core_version("9.0.0")

        kit_spec = (self.root / SAMPLE_KIT_PODSPEC).read_text(encoding="utf-8")
        self.assertIn('s.version = "9.0.0"', kit_spec)
        self.assertIn("'~> 9.0'", kit_spec)
        kit2_spec = (self.root / SAMPLE_KIT_2_PODSPEC).read_text(encoding="utf-8")
        self.assertIn('s.version = "9.0.0"', kit2_spec)
        self.assertIn("'~> 9.0'", kit2_spec)
        self.assertIn('let version = "9.0.0"', (self.root / SAMPLE_KIT_PACKAGE).read_text(encoding="utf-8"))
        self.assertIn('let version = "9.0.0"', (self.root / SPM_ONLY_KIT_PACKAGE).read_text(encoding="utf-8"))

    def test_core_only_bumps_core_and_leaves_kits_byte_for_byte_untouched(self) -> None:
        kits_before = _snapshot_tree(self.root / "Kits")
        self.assertTrue(kits_before)

        res = self._run_bump("--core-only", "8.32.3", "patch")
        self.assertEqual(res.returncode, 0, msg=res.stderr)
        self._assert_core_version("8.32.3")
        self.assertEqual(_snapshot_tree(self.root / "Kits"), kits_before)

    def test_core_only_succeeds_without_kits_directory(self) -> None:
        shutil.rmtree(self.root / "Kits")

        res = self._run_bump("--core-only", "8.33.0", "minor")
        self.assertEqual(res.returncode, 0, msg=res.stderr)
        self._assert_core_version("8.33.0")
        self.assertFalse((self.root / "Kits").exists())

    def test_forward_only_rejects_older_and_equal_versions(self) -> None:
        before = _snapshot_tree(self.root)
        cases = (
            ("8.32.2", "patch"),
            ("8.32.1", "patch"),
            ("8.31.9", "minor"),
            ("7.99.9", "major"),
        )
        for prefix in ((), ("--core-only",)):
            for version, bump in cases:
                with self.subTest(prefix=prefix, version=version, bump=bump):
                    res = self._run_bump(*prefix, version, bump)
                    self.assertEqual(res.returncode, 2)
                    self.assertIn("is not newer than the current version", res.stderr)
                    self.assertEqual(_snapshot_tree(self.root), before)

    def test_bump_type_mismatch_rejected_without_modifying_tree(self) -> None:
        before = _snapshot_tree(self.root)
        cases = (
            ("8.33.0", "major", "needs a new major version"),
            ("9.0.0", "minor", "so the bump is major, not minor"),
            ("9.0.0", "patch", "so the bump is major, not patch"),
        )
        for prefix in ((), ("--core-only",)):
            for version, bump, expected_msg in cases:
                with self.subTest(prefix=prefix, version=version, bump=bump):
                    res = self._run_bump(*prefix, version, bump)
                    self.assertEqual(res.returncode, 2)
                    self.assertIn(expected_msg, res.stderr)
                    self.assertEqual(_snapshot_tree(self.root), before)


if __name__ == "__main__":
    unittest.main()
