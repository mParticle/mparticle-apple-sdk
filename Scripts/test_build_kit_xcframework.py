#!/usr/bin/env python3
"""Unit tests for Scripts/build_kit_xcframework.sh staged project preparation."""

from __future__ import annotations

import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Callable

SCRIPTS_DIR = Path(__file__).resolve().parent
MIRROR_ROOT = SCRIPTS_DIR.parent
DYNAMIC_TARGET_ID = "8A0E4DED3B5F47A1B9AF76DF"
SIBLING_PRODUCT_REF_ID = "D3BFFD6271B0312661864F2D"
DYNAMIC_RELEASE_CONFIG_ID = "38C2D6F5CFB24EC3BE67A2B4"
PROJECT_RELEASE_CONFIG_ID = "4EA567CED907C8471C848E61"


class PrepareKitProjectTests(unittest.TestCase):
    def _run_prepare(
        self,
        scheme: str,
        mutate: Callable[[Path], None] | None = None,
    ) -> tuple[Path, Path, Path, str]:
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
        if mutate is not None:
            mutate(orig_project)
        initial_orig_pbxproj = (orig_project / "project.pbxproj").read_text(encoding="utf-8")

        wrapper = f"""
set -euo pipefail
source <(sed '/^main "\\$@"$/d' "{mirror_copy}/Scripts/build_kit_xcframework.sh")
ROOT="{mirror_copy}"
MATRIX_JSON="{mirror_copy}/Kits/matrix.json"
init_kit_paths "$1"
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

    @staticmethod
    def _set_scheme_implicit(project: Path, value: str | None) -> None:
        scheme_path = (
            project / "xcshareddata" / "xcschemes" / "mParticle-AppsFlyer-Dynamic.xcscheme"
        )
        text = scheme_path.read_text(encoding="utf-8")
        old = '      buildImplicitDependencies = "YES">'
        replacement = ">" if value is None else f'      buildImplicitDependencies = "{value}">'
        if old not in text:
            raise AssertionError("expected buildImplicitDependencies attribute in fixture scheme")
        scheme_path.write_text(text.replace(old, replacement, 1), encoding="utf-8")

    @staticmethod
    def _add_dynamic_frameworks_phase(
        project: Path,
        file_ref_id: str,
        extra_file_ref: str = "",
    ) -> None:
        pbxproj_path = project / "project.pbxproj"
        text = pbxproj_path.read_text(encoding="utf-8")
        build_file_id = "111111111111111111111111"
        phase_id = "222222222222222222222222"
        text = text.replace(
            "/* End PBXBuildFile section */",
            f"\t\t{build_file_id} /* Linked in Frameworks */ = {{isa = PBXBuildFile; fileRef = {file_ref_id}; }};\n"
            "/* End PBXBuildFile section */",
            1,
        )
        if extra_file_ref:
            text = text.replace(
                "/* End PBXFileReference section */",
                f"{extra_file_ref}\n/* End PBXFileReference section */",
                1,
            )
        text = text.replace(
            "/* End PBXFrameworksBuildPhase section */",
            f"\t\t{phase_id} /* Frameworks */ = {{\n"
            "\t\t\tisa = PBXFrameworksBuildPhase;\n"
            "\t\t\tbuildActionMask = 2147483647;\n"
            "\t\t\tfiles = (\n"
            f"\t\t\t\t{build_file_id} /* Linked in Frameworks */,\n"
            "\t\t\t);\n"
            "\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
            "\t\t};\n"
            "/* End PBXFrameworksBuildPhase section */",
            1,
        )
        marker = "\t\t\t\t029A39FC8F6742C0B785D34C /* Sources */,\n"
        if marker not in text:
            raise AssertionError("expected Sources build phase in dynamic target")
        text = text.replace(
            marker,
            marker + f"\t\t\t\t{phase_id} /* Frameworks */,\n",
            1,
        )
        pbxproj_path.write_text(text, encoding="utf-8")

    @staticmethod
    def _replace_config_other_ldflags(
        project: Path,
        config_id: str,
        new_entry: str,
    ) -> None:
        pbxproj_path = project / "project.pbxproj"
        text = pbxproj_path.read_text(encoding="utf-8")
        needle = f"\t\t{config_id} /* Release */ = {{"
        start = text.index(needle)
        end = text.index("\n\t\t};", start)
        block = text[start:end]
        old_flags = (
            "\t\t\t\tOTHER_LDFLAGS = (\n"
            '\t\t\t\t\t"-framework",\n'
            "\t\t\t\t\tmParticle_Apple_SDK,\n"
            '\t\t\t\t\t"-framework",\n'
            "\t\t\t\t\tAppsFlyerLib,\n"
            "\t\t\t\t);\n"
        )
        if old_flags in block:
            block = block.replace(old_flags, new_entry, 1)
        elif "OTHER_LDFLAGS" in block:
            raise AssertionError("OTHER_LDFLAGS block did not match fixture layout")
        else:
            block = block.replace(
                "\t\t\tbuildSettings = {\n",
                "\t\t\tbuildSettings = {\n" + new_entry,
                1,
            )
        pbxproj_path.write_text(text[:start] + block + text[end:], encoding="utf-8")

    @staticmethod
    def _add_sibling_target(
        project: Path, name: str, product_path: str, *, attach_to_project: bool = True
    ) -> None:
        pbxproj_path = project / "project.pbxproj"
        text = pbxproj_path.read_text(encoding="utf-8")
        file_ref_id = "333333333333333333333333"
        target_id = "444444444444444444444444"
        text = text.replace(
            "/* End PBXFileReference section */",
            f'\t\t{file_ref_id} /* {product_path} */ = {{isa = PBXFileReference; explicitFileType = wrapper.framework; includeInIndex = 0; path = "{product_path}"; sourceTree = BUILT_PRODUCTS_DIR; }};\n'
            "/* End PBXFileReference section */",
            1,
        )
        text = text.replace(
            "/* End PBXNativeTarget section */",
            f'\t\t{target_id} /* {name} */ = {{\n'
            "\t\t\tisa = PBXNativeTarget;\n"
            "\t\t\tbuildPhases = (\n"
            "\t\t\t);\n"
            "\t\t\tbuildRules = (\n"
            "\t\t\t);\n"
            "\t\t\tdependencies = (\n"
            "\t\t\t);\n"
            f'\t\t\tname = "{name}";\n'
            f'\t\t\tproductName = "{name}";\n'
            f'\t\t\tproductReference = {file_ref_id} /* {product_path} */;\n'
            '\t\t\tproductType = "com.apple.product-type.framework";\n'
            "\t\t};\n"
            "/* End PBXNativeTarget section */",
            1,
        )
        if attach_to_project:
            marker = "\t\t\t\tAECD3EA4B54953C844B5BC75 /* mParticle-AppsFlyer */,\n"
            if marker not in text:
                raise AssertionError("expected targets list in PBXProject")
            text = text.replace(marker, marker + f'\t\t\t\t{target_id} /* {name} */,\n', 1)
        pbxproj_path.write_text(text, encoding="utf-8")

    def _assert_keeps(self, mutate: Callable[[Path], None]) -> None:
        _, orig_project, result_project, initial_orig_pbxproj = self._run_prepare(
            "mParticle-AppsFlyer-Dynamic", mutate=mutate
        )
        self.assertEqual(result_project, orig_project)
        self.assertEqual(
            (orig_project / "project.pbxproj").read_text(encoding="utf-8"),
            initial_orig_pbxproj,
        )

    def _assert_strips(self, mutate: Callable[[Path], None]) -> None:
        mirror_copy, orig_project, result_project, initial_orig_pbxproj = self._run_prepare(
            "mParticle-AppsFlyer-Dynamic", mutate=mutate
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
        self.assertEqual(
            (orig_project / "project.pbxproj").read_text(encoding="utf-8"),
            initial_orig_pbxproj,
        )

    def test_keeps_when_implicit_deps_enabled_and_frameworks_phase_refs_sibling(self) -> None:
        with self.subTest("sibling productReference ID with buildImplicitDependencies=YES"):
            self._assert_keeps(
                lambda p: self._add_dynamic_frameworks_phase(p, SIBLING_PRODUCT_REF_ID)
            )
        with self.subTest("relative sibling xcframework path with attribute omitted"):
            alt_ref_id = "555555555555555555555555"
            alt_ref = (
                f'\t\t{alt_ref_id} /* mParticle_AppsFlyer.xcframework */ = '
                '{isa = PBXFileReference; lastKnownFileType = wrapper.xcframework; '
                'path = "../build/mParticle_AppsFlyer.xcframework"; sourceTree = "<group>"; };'
            )

            def mutate(p: Path) -> None:
                self._set_scheme_implicit(p, None)
                self._add_dynamic_frameworks_phase(p, alt_ref_id, extra_file_ref=alt_ref)

            self._assert_keeps(mutate)

    def test_keeps_when_implicit_deps_enabled_and_other_ldflags_links_sibling(self) -> None:
        cases = [
            (
                "framework separate token",
                None,
                '\t\t\t\tOTHER_LDFLAGS = ("-framework", mParticle_AppsFlyer);\n',
            ),
            (
                "framework equals form",
                None,
                '\t\t\t\tOTHER_LDFLAGS = ("-framework=mParticle_AppsFlyer",);\n',
            ),
            (
                "weak_framework separate token",
                None,
                '\t\t\t\tOTHER_LDFLAGS = ("-weak_framework", "mParticle_AppsFlyer");\n',
            ),
            (
                "quoted scalar framework with spaces",
                ("My Sibling", "My Sibling.framework"),
                '\t\t\t\tOTHER_LDFLAGS = "-framework \\"My Sibling\\"";\n',
            ),
            (
                "l attached form against lib-prefixed sibling",
                ("CustomHelperTarget", "libSiblingHelper.a"),
                '\t\t\t\tOTHER_LDFLAGS = ("-lSiblingHelper",);\n',
            ),
            (
                "l separate token against lib-prefixed sibling",
                ("CustomHelperTarget", "libSiblingHelper.a"),
                '\t\t\t\tOTHER_LDFLAGS = ("-l", "SiblingHelper");\n',
            ),
            (
                "l attached quoted form with spaces",
                ("CustomMyLibTarget", "libMy Lib.a"),
                '\t\t\t\tOTHER_LDFLAGS = ("-l\\"My Lib\\"",);\n',
            ),
            (
                "framework path with trailing slash",
                None,
                '\t\t\t\tOTHER_LDFLAGS = ("-framework", "../build/mParticle_AppsFlyer.framework/");\n',
            ),
            (
                "Wl comma form with spaces",
                ("My Sibling", "My Sibling.framework"),
                '\t\t\t\tOTHER_LDFLAGS = ("-Wl,-framework,My Sibling",);\n',
            ),
            (
                "grouped flag followed by quoted sibling name",
                ("My Sibling", "My Sibling.framework"),
                '\t\t\t\tOTHER_LDFLAGS = ("-ObjC -framework", "\\"My Sibling\\"");\n',
            ),
            (
                "literal sibling archive path",
                ("CustomStatic", "libCustomStatic.a"),
                '\t\t\t\tOTHER_LDFLAGS = ("../build/libCustomStatic.a",);\n',
            ),
            (
                "Xlinker form",
                None,
                '\t\t\t\tOTHER_LDFLAGS = ("-Xlinker", "-framework", "-Xlinker", "mParticle_AppsFlyer");\n',
            ),
        ]
        for label, sibling, entry in cases:
            with self.subTest(label):
                def mutate(
                    p: Path,
                    _sibling: tuple[str, str] | None = sibling,
                    _entry: str = entry,
                ) -> None:
                    if _sibling is not None:
                        self._add_sibling_target(p, _sibling[0], _sibling[1])
                    self._replace_config_other_ldflags(p, DYNAMIC_RELEASE_CONFIG_ID, _entry)

                self._assert_keeps(mutate)

        with self.subTest("omitted buildImplicitDependencies with OTHER_LDFLAGS"):
            def mutate_omitted(p: Path) -> None:
                self._set_scheme_implicit(p, None)
                self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = "-framework mParticle_AppsFlyer";\n',
                )

            self._assert_keeps(mutate_omitted)

        with self.subTest("inherited project OTHER_LDFLAGS via $(inherited)"):
            def mutate_inherited(p: Path) -> None:
                self._replace_config_other_ldflags(
                    p,
                    PROJECT_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = "-framework mParticle_AppsFlyer";\n',
                )
                self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("$(inherited)", "-framework", AppsFlyerLib);\n',
                )

            self._assert_keeps(mutate_inherited)

        with self.subTest("omitted target OTHER_LDFLAGS inherits project OTHER_LDFLAGS"):
            def mutate_omitted_target_flags(p: Path) -> None:
                self._replace_config_other_ldflags(
                    p,
                    PROJECT_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("-framework", mParticle_AppsFlyer);\n',
                )
                self._replace_config_other_ldflags(p, DYNAMIC_RELEASE_CONFIG_ID, "")

            self._assert_keeps(mutate_omitted_target_flags)

    def test_strips_when_implicit_deps_enabled_and_no_sibling_match(self) -> None:
        with self.subTest("$(inherited) with empty project OTHER_LDFLAGS"):
            self._assert_strips(
                lambda p: self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("$(inherited)", "-framework", mParticle_Apple_SDK, "-framework", AppsFlyerLib);\n',
                )
            )
        with self.subTest("$(inherited) combined in array element with no project OTHER_LDFLAGS"):
            self._assert_strips(
                lambda p: self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("$(inherited) -ObjC", "-framework", mParticle_Apple_SDK);\n',
                )
            )
        with self.subTest("-l does not match framework-only sibling"):
            self._assert_strips(
                lambda p: self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("-lmParticle_AppsFlyer",);\n',
                )
            )
        with self.subTest("detached PBXNativeTarget not in PBXProject targets is ignored"):
            def mutate_detached(p: Path) -> None:
                self._add_sibling_target(p, "DetachedTarget", "Detached.framework", attach_to_project=False)
                self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("-framework", Detached);\n',
                )

            self._assert_strips(mutate_detached)
        with self.subTest("array element with space is not split against shorter sibling name"):
            def mutate(p: Path) -> None:
                self._add_sibling_target(p, "My", "My.framework")
                self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("-framework", "My Framework");\n',
                )

            self._assert_strips(mutate)

    def test_strips_when_implicit_deps_explicitly_no(self) -> None:
        with self.subTest("PBXFrameworksBuildPhase sibling reference"):
            def mutate_phase(p: Path) -> None:
                self._set_scheme_implicit(p, "NO")
                self._add_dynamic_frameworks_phase(p, SIBLING_PRODUCT_REF_ID)

            self._assert_strips(mutate_phase)

        with self.subTest("OTHER_LDFLAGS sibling reference"):
            def mutate_ldflags(p: Path) -> None:
                self._set_scheme_implicit(p, "NO")
                self._replace_config_other_ldflags(
                    p,
                    DYNAMIC_RELEASE_CONFIG_ID,
                    '\t\t\t\tOTHER_LDFLAGS = ("-framework", mParticle_AppsFlyer);\n',
                )

            self._assert_strips(mutate_ldflags)

        with self.subTest("explicit productRef in Frameworks phase still keeps when NO"):
            def mutate_product_ref(p: Path) -> None:
                self._set_scheme_implicit(p, "NO")
                pbxproj_path = p / "project.pbxproj"
                text = pbxproj_path.read_text(encoding="utf-8")
                build_file_id = "111111111111111111111112"
                phase_id = "222222222222222222222223"
                text = text.replace(
                    "/* End PBXBuildFile section */",
                    f"\t\t{build_file_id} /* Pkg in Frameworks */ = {{isa = PBXBuildFile; productRef = 8625D1443F52E7A698A680A8; }};\n"
                    "/* End PBXBuildFile section */",
                    1,
                )
                text = text.replace(
                    "/* End PBXFrameworksBuildPhase section */",
                    f"\t\t{phase_id} /* Frameworks */ = {{\n"
                    "\t\t\tisa = PBXFrameworksBuildPhase;\n"
                    "\t\t\tbuildActionMask = 2147483647;\n"
                    "\t\t\tfiles = (\n"
                    f"\t\t\t\t{build_file_id} /* Pkg in Frameworks */,\n"
                    "\t\t\t);\n"
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
                    "\t\t};\n"
                    "/* End PBXFrameworksBuildPhase section */",
                    1,
                )
                marker = "\t\t\t\t029A39FC8F6742C0B785D34C /* Sources */,\n"
                text = text.replace(marker, marker + f"\t\t\t\t{phase_id} /* Frameworks */,\n", 1)
                pbxproj_path.write_text(text, encoding="utf-8")

            self._assert_keeps(mutate_product_ref)

    def test_keeps_when_scheme_phase_or_config_unreadable_or_unparseable(self) -> None:
        def malformed_scheme(p: Path) -> None:
            scheme_path = (
                p / "xcshareddata" / "xcschemes" / "mParticle-AppsFlyer-Dynamic.xcscheme"
            )
            scheme_path.write_text("<Scheme><BuildAction", encoding="utf-8")

        def missing_build_action(p: Path) -> None:
            scheme_path = (
                p / "xcshareddata" / "xcschemes" / "mParticle-AppsFlyer-Dynamic.xcscheme"
            )
            scheme_path.write_text("<Scheme></Scheme>", encoding="utf-8")

        def missing_phase_ref(p: Path) -> None:
            pbxproj_path = p / "project.pbxproj"
            text = pbxproj_path.read_text(encoding="utf-8")
            marker = "\t\t\t\t029A39FC8F6742C0B785D34C /* Sources */,\n"
            pbxproj_path.write_text(
                text.replace(marker, marker + "\t\t\t\t999999999999999999999999 /* Missing */,\n", 1),
                encoding="utf-8",
            )

        def missing_config_ref(p: Path) -> None:
            pbxproj_path = p / "project.pbxproj"
            text = pbxproj_path.read_text(encoding="utf-8")
            pbxproj_path.write_text(
                text.replace(
                    f"\t\t\t\t{DYNAMIC_RELEASE_CONFIG_ID} /* Release */,\n",
                    "\t\t\t\t888888888888888888888888 /* Missing */,\n",
                    1,
                ),
                encoding="utf-8",
            )

        def unparseable_ldflags(p: Path) -> None:
            self._replace_config_other_ldflags(
                p,
                DYNAMIC_RELEASE_CONFIG_ID,
                '\t\t\t\tOTHER_LDFLAGS = "-framework \\"Unclosed";\n',
            )

        def unresolved_var_ldflags(p: Path) -> None:
            self._replace_config_other_ldflags(
                p,
                DYNAMIC_RELEASE_CONFIG_ID,
                '\t\t\t\tOTHER_LDFLAGS = ("$(EXTRA_LDFLAGS)",);\n',
            )

        def xcconfig_ref(p: Path) -> None:
            pbxproj_path = p / "project.pbxproj"
            text = pbxproj_path.read_text(encoding="utf-8")
            needle = f"\t\t{DYNAMIC_RELEASE_CONFIG_ID} /* Release */ = {{\n\t\t\tisa = XCBuildConfiguration;\n"
            pbxproj_path.write_text(
                text.replace(
                    needle,
                    needle + "\t\t\tbaseConfigurationReference = 777777777777777777777777 /* Config.xcconfig */;\n",
                    1,
                ),
                encoding="utf-8",
            )

        def non_string_config_ref(p: Path) -> None:
            pbxproj_path = p / "project.pbxproj"
            text = pbxproj_path.read_text(encoding="utf-8")
            pbxproj_path.write_text(
                text.replace(
                    f"\t\t\t\t{DYNAMIC_RELEASE_CONFIG_ID} /* Release */,\n",
                    "\t\t\t\t(bad,),\n",
                    1,
                ),
                encoding="utf-8",
            )

        def unresolved_sibling_product_name(p: Path) -> None:
            self._add_sibling_target(p, "VarSibling", "$(CUSTOM_PRODUCT_NAME).framework")

        def variable_frameworks_fileref(p: Path) -> None:
            alt_ref_id = "555555555555555555555556"
            alt_ref = (
                f'\t\t{alt_ref_id} /* Var.framework */ = '
                '{isa = PBXFileReference; lastKnownFileType = wrapper.framework; '
                'path = "$(BUILT_PRODUCTS_DIR)/Var.framework"; sourceTree = "<group>"; };'
            )
            self._add_dynamic_frameworks_phase(p, alt_ref_id, extra_file_ref=alt_ref)

        cases = [
            ("malformed XML scheme", malformed_scheme),
            ("missing BuildAction", missing_build_action),
            ("missing phase object", missing_phase_ref),
            ("missing build config object", missing_config_ref),
            ("non-string build config id", non_string_config_ref),
            ("unresolved variable in sibling product path", unresolved_sibling_product_name),
            ("variable in frameworks fileRef path", variable_frameworks_fileref),
            ("unclosed quote in OTHER_LDFLAGS", unparseable_ldflags),
            ("unresolved variable in OTHER_LDFLAGS", unresolved_var_ldflags),
            ("baseConfigurationReference on target config", xcconfig_ref),
        ]
        for label, mutate in cases:
            with self.subTest(label):
                self._assert_keeps(mutate)

        with self.subTest("missing scheme file"):
            _, orig_project, result_project, initial_orig_pbxproj = self._run_prepare(
                "Does-Not-Exist"
            )
            self.assertEqual(result_project, orig_project)
            self.assertEqual(
                (orig_project / "project.pbxproj").read_text(encoding="utf-8"),
                initial_orig_pbxproj,
            )

    def test_build_script_avoids_heredoc_inside_command_substitution(self) -> None:
        script = (SCRIPTS_DIR / "build_kit_xcframework.sh").read_text(encoding="utf-8")
        lines = script.splitlines()
        violations: list[tuple[int, str]] = []
        # Stack entries: "comsub", "dq", "sq", "paren"
        stack: list[str] = []
        heredoc_delim: str | None = None
        heredoc_strip_tabs = False
        heredoc_re = re.compile(r"(?<!<)<<(?!<)(-?)\s*(?:'([^']*)'|\"([^\"]*)\"|([A-Za-z_][A-Za-z0-9_]*))")

        for lineno, line in enumerate(lines, 1):
            if heredoc_delim is not None:
                candidate = line.lstrip("\t") if heredoc_strip_tabs else line
                if candidate == heredoc_delim:
                    heredoc_delim = None
                    heredoc_strip_tabs = False
                continue

            i = 0
            n = len(line)
            while i < n:
                top = stack[-1] if stack else None
                ch = line[i]
                if top == "sq":
                    if ch == "'":
                        stack.pop()
                    i += 1
                    continue
                if ch == "\\" and i + 1 < n:
                    i += 2
                    continue
                if top == "dq":
                    if ch == '"':
                        stack.pop()
                        i += 1
                        continue
                    if ch == "$" and i + 1 < n and line[i + 1] == "(":
                        stack.append("comsub")
                        i += 2
                        continue
                    i += 1
                    continue
                if ch == "#" and (i == 0 or line[i - 1].isspace()):
                    break
                if ch == "'":
                    stack.append("sq")
                    i += 1
                    continue
                if ch == '"':
                    stack.append("dq")
                    i += 1
                    continue
                if ch == "$" and i + 1 < n and line[i + 1] == "(":
                    stack.append("comsub")
                    i += 2
                    continue
                if ch == "(" and "comsub" in stack:
                    stack.append("paren")
                    i += 1
                    continue
                if ch == ")":
                    if top in ("comsub", "paren"):
                        stack.pop()
                    i += 1
                    continue
                if ch == "<":
                    match = heredoc_re.match(line, i)
                    if match:
                        if "comsub" in stack:
                            violations.append((lineno, line.strip()))
                        heredoc_delim = match.group(2) or match.group(3) or match.group(4)
                        heredoc_strip_tabs = match.group(1) == "-"
                        break
                i += 1

        self.assertIsNone(heredoc_delim, f"unterminated heredoc delimiter {heredoc_delim!r}")
        self.assertEqual(stack, [], f"unbalanced quote or command substitution stack: {stack}")
        self.assertEqual(
            violations,
            [],
            f"heredoc inside $(...) breaks macOS Bash 3.2 parsing: {violations}",
        )


if __name__ == "__main__":
    unittest.main()
