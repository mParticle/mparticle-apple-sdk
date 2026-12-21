#!/usr/bin/env python3
"""Unit tests for Scripts/build_kit_xcframework.sh staged project preparation."""

from __future__ import annotations

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
MIRROR_ROOT = SCRIPTS_DIR.parent


class PrepareKitProjectTests(unittest.TestCase):
    def _run_prepare(self, scheme: str) -> tuple[Path, Path, Path, str]:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        mirror_copy = Path(tmp.name) / "mparticle-apple-sdk"
        shutil.copytree(
            MIRROR_ROOT / "Kits" / "appsflyer" / "appsflyer-6",
            mirror_copy / "Kits" / "appsflyer" / "appsflyer-6",
        )
        shutil.copy2(MIRROR_ROOT / "Kits" / "matrix.json", mirror_copy / "Kits" / "matrix.json")
        (mirror_copy / "Scripts").mkdir()
        shutil.copy2(
            SCRIPTS_DIR / "build_kit_xcframework.sh",
            mirror_copy / "Scripts" / "build_kit_xcframework.sh",
        )
        orig_project = (
            mirror_copy
            / "Kits"
            / "appsflyer"
            / "appsflyer-6"
            / "mParticle-AppsFlyer.xcodeproj"
        )
        initial_orig_pbxproj = (orig_project / "project.pbxproj").read_text(encoding="utf-8")

        wrapper = f"""
set -euo pipefail
source <(sed '/^main "\\$@"$/d' "{mirror_copy}/Scripts/build_kit_xcframework.sh")
ROOT="{mirror_copy}"
MATRIX_JSON="{mirror_copy}/Kits/matrix.json"
BUILD_DIR="{mirror_copy}/build/kit-xcframework/appsflyer-6"
CONFIG_JSON="${{BUILD_DIR}}/config.json"
load_kit_config >/dev/null
local_path="$(kit_field local_path)"
KIT_SCHEME="{scheme}"
KIT_PROJECT="$(find_kit_project "${{local_path}}")"
prepare_kit_project "${{local_path}}"
printf '%s\\n' "${{KIT_PROJECT}}"
"""
        proc = subprocess.run(
            ["bash", "-c", wrapper, "build_kit_xcframework.sh", "appsflyer-6"],
            capture_output=True,
            text=True,
            check=True,
        )
        result_project = Path(proc.stdout.strip().splitlines()[-1])
        return mirror_copy, orig_project, result_project, initial_orig_pbxproj

    def test_strips_swiftpm_references_for_dynamic_scheme(self) -> None:
        mirror_copy, orig_project, result_project, initial_orig_pbxproj = self._run_prepare(
            "mParticle-AppsFlyer-Dynamic"
        )
        expected_staged = (
            mirror_copy
            / "build"
            / "kit-xcframework"
            / "appsflyer-6"
            / "project"
            / "appsflyer-6"
            / "mParticle-AppsFlyer.xcodeproj"
        )
        self.assertEqual(result_project, expected_staged)

        staged_pbxproj = (result_project / "project.pbxproj").read_text(encoding="utf-8")
        for forbidden in (
            "XCLocalSwiftPackageReference",
            "XCRemoteSwiftPackageReference",
            "XCSwiftPackageProductDependency",
            "productRef =",
        ):
            self.assertNotIn(forbidden, staged_pbxproj)
        for required in (
            'name = "mParticle-AppsFlyer-Dynamic";',
            "$(MPARTICLE_DEPENDENCY_FRAMEWORK_PATHS)",
            "mParticle_Apple_SDK,",
            "AppsFlyerLib,",
        ):
            self.assertIn(required, staged_pbxproj)

        orig_pbxproj = (orig_project / "project.pbxproj").read_text(encoding="utf-8")
        self.assertEqual(orig_pbxproj, initial_orig_pbxproj)

    def test_keeps_project_unchanged_when_scheme_target_uses_swiftpm(self) -> None:
        _, orig_project, result_project, initial_orig_pbxproj = self._run_prepare(
            "mParticle-AppsFlyer"
        )
        self.assertEqual(result_project, orig_project)
        orig_pbxproj = (orig_project / "project.pbxproj").read_text(encoding="utf-8")
        self.assertEqual(orig_pbxproj, initial_orig_pbxproj)


if __name__ == "__main__":
    unittest.main()
