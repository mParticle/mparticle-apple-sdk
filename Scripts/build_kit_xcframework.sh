#!/usr/bin/env bash
#
# build_kit_xcframework.sh
#
# Builds a distributable kit xcframework, in one of two ways:
#
# - A kit with `dynamic_xcframework` in Kits/matrix.json links its dependencies
#   dynamically. Kits that archive the SPM scheme absorb static partner SDKs (and
#   the core SDK) into the kit binary. An app that also links those frameworks
#   then gets two copies of every class and crashes at launch. This script
#   archives a Dynamic scheme that links those frameworks at runtime instead.
# - Any other kit is archived from its Package.swift, built against the core SDK
#   in this checkout, for each platform its matrix schemes name. The framework
#   holds what the kit's Xcode project used to build into it: the same binary
#   name, install name, bundle identifier and version symbols, the public
#   headers, the module map and the privacy manifest. Like those projects, it
#   links the core SDK and the partner SDK statically.
#
# Dynamic kit configuration lives in Kits/matrix.json under `dynamic_xcframework`:
#
#   "dynamic_xcframework": {
#     "scheme": "mParticle-AppsFlyer-Dynamic",
#     "module": "mParticle_AppsFlyer",
#     "dependencies": [
#       {
#         "framework": "AppsFlyerLib",
#         "version": "<release tag>",
#         "url": "https://github.com/AppsFlyerSDK/AppsFlyerFramework/releases/download/{version}/AppsFlyerLib-Dynamic.xcframework.zip",
#         "sha256": "<SHA-256 of that zip, 64 lowercase hex characters>"
#       }
#     ]
#   }
#
# `{version}` in `url` is replaced with `version`. The download must match
# `sha256` or the build fails before the zip is unpacked, so bump `version` and
# `sha256` together, taking the new hash from `shasum -a 256` on the new zip.
#
# A kit archived from Package.swift may list extra xcodebuild settings per
# platform under `xcframework_build_settings`, for what its Xcode project set on
# that platform's framework target, such as
# {"tvOS": ["OTHER_LDFLAGS=-ObjC -all_load"]}. They apply to every target the
# archive builds, so use them for link settings only.
#
# Usage:
#   Scripts/build_kit_xcframework.sh <kit-name>
#
# Environment:
#   OUTPUT_DIR          Where the .xcframework and .zip are written (default: xcframeworks)
#   CORE_XCFRAMEWORK    Prebuilt mParticle_Apple_SDK.xcframework; built from source when unset
#   MATRIX_JSON         Path to Kits/matrix.json (default: Kits/matrix.json)
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORE_MODULE="mParticle_Apple_SDK"
MATRIX_JSON="${MATRIX_JSON:-${ROOT}/Kits/matrix.json}"
OUTPUT_DIR="${OUTPUT_DIR:-${ROOT}/xcframeworks}"
PLIST_BUDDY="${PLIST_BUDDY:-/usr/libexec/PlistBuddy}"

BUILD_SETTINGS=(
	CODE_SIGN_IDENTITY=""
	CODE_SIGNING_REQUIRED=NO
	CODE_SIGNING_ALLOWED=NO
	SKIP_INSTALL=NO
	BUILD_LIBRARY_FOR_DISTRIBUTION=YES
)

init_kit_paths() {
	KIT_NAME="$1"
	BUILD_DIR="${ROOT}/build/kit-xcframework/${KIT_NAME}"
	ARCHIVE_DIR="${BUILD_DIR}/archives"
	CONFIG_JSON="${BUILD_DIR}/config.json"
}

load_kit_config() {
	mkdir -p "${BUILD_DIR}"
	python3 - "${MATRIX_JSON}" "${KIT_NAME}" "${CONFIG_JSON}" <<'PY'
import json, re, sys

matrix_path, kit_name, out_path = sys.argv[1:]
matrix = json.load(open(matrix_path))
kit = next((entry for entry in matrix if entry.get("name") == kit_name), None)
if kit is None:
    raise SystemExit(f"::error::Kit '{kit_name}' not found in {matrix_path}")

config = kit.get("dynamic_xcframework")
if config is not None:
    if not isinstance(config, dict):
        raise SystemExit(
            f"::error::Kit '{kit_name}' dynamic_xcframework must be an object"
        )
    for required in ("scheme", "module"):
        if required not in config:
            raise SystemExit(
                f"::error::Kit '{kit_name}' dynamic_xcframework is missing '{required}'"
            )

    payload = {
        "name": kit_name,
        "local_path": kit["local_path"],
        "scheme": config["scheme"],
        "module": config["module"],
        "dependencies": config.get("dependencies", []),
        "dynamic": "yes",
    }
else:
    schemes = kit.get("schemes") or []
    modules = {entry.get("module") for entry in schemes}
    if len(modules) != 1 or None in modules:
        raise SystemExit(
            f"::error::Kit '{kit_name}' needs one module across its schemes, found {sorted(map(str, modules))}"
        )
    platforms = list(dict.fromkeys(entry.get("destination") for entry in schemes))
    unknown = [p for p in platforms if p not in ("iOS", "tvOS")]
    if unknown:
        raise SystemExit(f"::error::Kit '{kit_name}' has unknown destinations {unknown}")

    settings = kit.get("xcframework_build_settings", {})
    if not (
        isinstance(settings, dict)
        and set(settings) <= set(platforms)
        and all(
            isinstance(values, list)
            and all(isinstance(s, str) and re.fullmatch(r"[A-Z][A-Z0-9_]*=[^\n]*", s) for s in values)
            for values in settings.values()
        )
    ):
        raise SystemExit(
            f"::error::Kit '{kit_name}' xcframework_build_settings must map its destinations to NAME=value lists"
        )

    payload = {
        "name": kit_name,
        "local_path": kit["local_path"],
        "module": modules.pop(),
        "platforms": ",".join(platforms),
        "build_settings_iOS": "\n".join(settings.get("iOS", [])),
        "build_settings_tvOS": "\n".join(settings.get("tvOS", [])),
        "dynamic": "no",
    }
json.dump(payload, open(out_path, "w"), indent=2)
print(json.dumps(payload))
PY
}

kit_field() {
	python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "${CONFIG_JSON}" "$1"
}

dependency_count() {
	python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["dependencies"]))' "${CONFIG_JSON}"
}

dependency_field() {
	python3 -c '
import json, sys
deps = json.load(open(sys.argv[1]))["dependencies"]
print(deps[int(sys.argv[2])].get(sys.argv[3], ""))
' "${CONFIG_JSON}" "$1" "$2"
}

find_kit_project() {
	local local_path="$1" project
	project="$(find "${ROOT}/${local_path}" -maxdepth 1 -name '*.xcodeproj' -type d | head -1)"
	if [[ -z ${project} ]]; then
		echo "::error::No .xcodeproj found under ${local_path}" >&2
		exit 1
	fi
	echo "${project}"
}

# Stages a copy of the kit under BUILD_DIR and strips SwiftPM package
# references from its project when every target archived by KIT_SCHEME has no
# explicit SwiftPM or target dependencies and, unless buildImplicitDependencies
# is explicitly "NO", no implicit sibling-target links in PBXFrameworksBuildPhase
# or OTHER_LDFLAGS. Otherwise leaves KIT_PROJECT unchanged.
#
# Xcode resolves project-level packageReferences even when the archived scheme's
# target has no packageProductDependencies (for example, mParticle-AppsFlyer-Dynamic
# shares mParticle-AppsFlyer.xcodeproj with the static SPM target). Stripping
# those references in a staged copy avoids unnecessary package checkouts and
# Resolve Package Graph hangs.
prepare_kit_project() {
	local local_path="$1" kit_dir_name project_name stage_dir staged_project action
	local tmp_dir action_file py_status

	kit_dir_name="$(basename "${local_path}")"
	project_name="$(basename "${KIT_PROJECT}")"
	stage_dir="${BUILD_DIR}/project/${kit_dir_name}"
	staged_project="${stage_dir}/${project_name}"

	# Keep the heredoc out of $(...): macOS Bash 3.2 mis-parses "$(" inside it.
	tmp_dir="${TMPDIR:-/tmp}"
	action_file="$(mktemp "${tmp_dir%/}/prepare_kit_project.XXXXXX")"
	py_status=0
	python3 - "${KIT_PROJECT}" "${KIT_SCHEME}" >"${action_file}" <<'PY' || py_status=$?
import posixpath
import re
import shlex
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Optional

PRODUCT_SUFFIXES = (".xcframework", ".framework", ".dylib", ".tbd", ".a")
INHERITED_TOKENS = {
    "$(inherited)",
    "${inherited}",
    "$(OTHER_LDFLAGS)",
    "${OTHER_LDFLAGS}",
}


def keep(reason: str = "") -> None:
    if reason:
        print(f"warning: prepare_kit_project keeping project: {reason}", file=sys.stderr)
    print("keep")
    sys.exit(0)


class PbxParser:
    def __init__(self, text: str) -> None:
        self.text = text
        self.n = len(text)
        self.pos = 0

    def _skip_ws_and_comments(self) -> None:
        while self.pos < self.n:
            ch = self.text[self.pos]
            if ch.isspace():
                self.pos += 1
            elif ch == "/" and self.pos + 1 < self.n:
                nxt = self.text[self.pos + 1]
                if nxt == "/":
                    nl = self.text.find("\n", self.pos + 2)
                    self.pos = self.n if nl == -1 else nl + 1
                elif nxt == "*":
                    end = self.text.find("*/", self.pos + 2)
                    if end == -1:
                        raise ValueError("unclosed block comment")
                    self.pos = end + 2
                else:
                    break
            else:
                break

    def _parse_quoted(self) -> str:
        self.pos += 1
        out = []
        while self.pos < self.n:
            ch = self.text[self.pos]
            if ch == '"':
                self.pos += 1
                return "".join(out)
            if ch == "\\":
                self.pos += 1
                if self.pos >= self.n:
                    raise ValueError("unterminated escape")
                esc = self.text[self.pos]
                if esc == "n":
                    out.append("\n")
                    self.pos += 1
                elif esc == "r":
                    out.append("\r")
                    self.pos += 1
                elif esc == "t":
                    out.append("\t")
                    self.pos += 1
                elif esc == "U":
                    hex_part = self.text[self.pos + 1 : self.pos + 5]
                    if len(hex_part) != 4:
                        raise ValueError("short unicode escape")
                    code = int(hex_part, 16)
                    self.pos += 5
                    if 0xD800 <= code <= 0xDBFF:
                        if self.text[self.pos : self.pos + 2] != "\\U":
                            raise ValueError("unpaired high surrogate")
                        low_hex = self.text[self.pos + 2 : self.pos + 6]
                        if len(low_hex) != 4:
                            raise ValueError("short low surrogate escape")
                        low = int(low_hex, 16)
                        if not (0xDC00 <= low <= 0xDFFF):
                            raise ValueError("invalid low surrogate")
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                        self.pos += 6
                    elif 0xDC00 <= code <= 0xDFFF:
                        raise ValueError("unpaired low surrogate")
                    out.append(chr(code))
                elif esc in "01234567":
                    j = self.pos
                    while j < min(self.pos + 3, self.n) and self.text[j] in "01234567":
                        j += 1
                    out.append(chr(int(self.text[self.pos : j], 8)))
                    self.pos = j
                else:
                    out.append(esc)
                    self.pos += 1
            else:
                out.append(ch)
                self.pos += 1
        raise ValueError("unclosed quoted string")

    def _parse_unquoted(self) -> str:
        start = self.pos
        while self.pos < self.n:
            ch = self.text[self.pos]
            if ch.isspace() or ch in '=;,(){}"':
                break
            if ch == "/" and self.pos + 1 < self.n and self.text[self.pos + 1] in "/*":
                break
            self.pos += 1
        if self.pos == start:
            raise ValueError(f"unexpected char at {self.pos}")
        return self.text[start : self.pos]

    def _parse_string(self) -> str:
        self._skip_ws_and_comments()
        if self.pos >= self.n:
            raise ValueError("unexpected EOF")
        if self.text[self.pos] == '"':
            return self._parse_quoted()
        return self._parse_unquoted()

    def _parse_value(self):
        self._skip_ws_and_comments()
        if self.pos >= self.n:
            raise ValueError("unexpected EOF")
        ch = self.text[self.pos]
        if ch == "{":
            return self._parse_dict()
        if ch == "(":
            return self._parse_list()
        if ch == '"':
            return self._parse_quoted()
        return self._parse_unquoted()

    def _parse_dict(self) -> dict:
        self.pos += 1
        result = {}
        while True:
            self._skip_ws_and_comments()
            if self.pos >= self.n:
                raise ValueError("unclosed dict")
            if self.text[self.pos] == "}":
                self.pos += 1
                return result
            key = self._parse_string()
            self._skip_ws_and_comments()
            if self.pos >= self.n or self.text[self.pos] != "=":
                raise ValueError(f"expected '=' after key {key!r}")
            self.pos += 1
            val = self._parse_value()
            self._skip_ws_and_comments()
            if self.pos >= self.n or self.text[self.pos] != ";":
                raise ValueError(f"expected ';' after value for {key!r}")
            self.pos += 1
            result[key] = val

    def _parse_list(self) -> list:
        self.pos += 1
        result = []
        while True:
            self._skip_ws_and_comments()
            if self.pos >= self.n:
                raise ValueError("unclosed list")
            if self.text[self.pos] == ")":
                self.pos += 1
                return result
            result.append(self._parse_value())
            self._skip_ws_and_comments()
            if self.pos < self.n and self.text[self.pos] == ",":
                self.pos += 1
            elif self.pos >= self.n or self.text[self.pos] != ")":
                raise ValueError("expected ',' or ')' in list")

    def parse(self) -> dict:
        value = self._parse_value()
        self._skip_ws_and_comments()
        if self.pos != self.n or not isinstance(value, dict):
            raise ValueError("invalid pbxproj root")
        return value


def add_product_names(
    raw: str, names: set, lib_stems: set, *, allow_lib: bool = True
) -> None:
    cleaned = raw.strip().rstrip("/")
    if not cleaned:
        return
    base = posixpath.basename(cleaned)
    if not base:
        return
    base_low = base.lower()
    names.add(base_low)
    stem_low = base_low
    matched_suffix = ""
    for suffix in PRODUCT_SUFFIXES:
        if base_low.endswith(suffix) and len(base_low) > len(suffix):
            stem_low = base_low[: -len(suffix)]
            matched_suffix = suffix
            break
    names.add(stem_low)
    if allow_lib and matched_suffix not in (".framework", ".xcframework"):
        lib_stems.add(stem_low)
        if stem_low.startswith("lib") and len(stem_low) > 3:
            lib_stems.add(stem_low[3:])


def resolve_target_name_expr(expr: str, target_name: str) -> Optional[str]:
    if "$(" not in expr and "${" not in expr:
        return expr
    c99 = re.sub(r"[^A-Za-z0-9_]", "_", target_name)
    resolved = expr
    for token, replacement in (
        ("$(TARGET_NAME:c99extidentifier)", c99),
        ("${TARGET_NAME:c99extidentifier}", c99),
        ("$(TARGET_NAME)", target_name),
        ("${TARGET_NAME}", target_name),
    ):
        resolved = resolved.replace(token, replacement)
    if "$(" in resolved or "${" in resolved:
        return None
    return resolved


def strip_outer_quotes(token: str) -> str:
    if len(token) >= 2 and token[0] == token[-1] and token[0] in ('"', "'"):
        return token[1:-1]
    return token


def flatten_ld_tokens(tokens: list) -> list:
    out = []
    i = 0
    while i < len(tokens):
        tok = tokens[i]
        if tok == "-Xlinker":
            if i + 1 >= len(tokens):
                keep()
            out.append(tokens[i + 1])
            i += 2
        elif tok.startswith("-Wl,"):
            out.extend(tok[4:].split(","))
            i += 1
        else:
            out.append(tok)
            i += 1
    return out


def extract_ld_token_passes(value) -> list:
    if isinstance(value, str):
        try:
            return [shlex.split(value)]
        except ValueError:
            keep()
    if not isinstance(value, list):
        keep()
    raw_tokens = []
    split_tokens = []
    prev_expects_arg = False
    for item in value:
        if not isinstance(item, str):
            keep("non-string entry in OTHER_LDFLAGS")
        is_eq_flag = bool(
            re.match(r"^-(?:weak_)?framework=|^-(?:weak-)?l=|^-Wl,", item)
            and not re.search(r"\s+-", item)
        )
        if prev_expects_arg and not item.startswith("-"):
            raw_tokens.append(item)
            split_tokens.append(strip_outer_quotes(item))
            prev_expects_arg = False
        elif is_eq_flag:
            raw_tokens.append(item)
            split_tokens.append(strip_outer_quotes(item))
            prev_expects_arg = False
        elif any(ch.isspace() for ch in item):
            try:
                parts = shlex.split(item)
            except ValueError as exc:
                keep(f"unparseable OTHER_LDFLAGS entry: {exc}")
            raw_tokens.extend(parts)
            split_tokens.extend(parts)
            prev_expects_arg = bool(parts) and parts[-1] in (
                "-framework",
                "-weak_framework",
                "-l",
                "-weak-l",
                "-Xlinker",
            )
        else:
            raw_tokens.append(item)
            split_tokens.append(item)
            prev_expects_arg = item in ("-framework", "-weak_framework", "-l", "-weak-l", "-Xlinker")
    if split_tokens == raw_tokens:
        return [raw_tokens]
    return [raw_tokens, split_tokens]


def check_ld_value(value, sibling_names: set, sibling_libs: set) -> bool:
    inherits = False
    for pass_tokens in extract_ld_token_passes(value):
        flat = flatten_ld_tokens(pass_tokens)
        i = 0
        while i < len(flat):
            tok = flat[i]
            if tok in INHERITED_TOKENS:
                inherits = True
                i += 1
                continue
            if "$(" in tok or "${" in tok:
                keep()
            if tok in ("-framework", "-weak_framework"):
                if i + 1 >= len(flat):
                    keep()
                arg = flat[i + 1]
                if not arg.strip() or arg in INHERITED_TOKENS or "$(" in arg or "${" in arg:
                    keep()
                names = set()
                add_product_names(arg, names, set())
                if names & sibling_names:
                    keep()
                i += 2
            elif tok.startswith("-framework=") or tok.startswith("-weak_framework="):
                arg = strip_outer_quotes(tok.split("=", 1)[1])
                if not arg.strip() or "$(" in arg or "${" in arg:
                    keep()
                names = set()
                add_product_names(arg, names, set())
                if names & sibling_names:
                    keep()
                i += 1
            elif tok in ("-l", "-weak-l"):
                if i + 1 >= len(flat):
                    keep()
                arg = flat[i + 1]
                if not arg.strip() or arg in INHERITED_TOKENS or "$(" in arg or "${" in arg:
                    keep()
                libs = set()
                add_product_names(arg, set(), libs)
                if libs & sibling_libs:
                    keep()
                i += 2
            elif tok.startswith("-l=") or tok.startswith("-weak-l="):
                arg = strip_outer_quotes(tok.split("=", 1)[1])
                if not arg.strip() or "$(" in arg or "${" in arg:
                    keep()
                libs = set()
                add_product_names(arg, set(), libs)
                if libs & sibling_libs:
                    keep()
                i += 1
            elif tok.startswith("-weak-l") and len(tok) > 7:
                libs = set()
                add_product_names(strip_outer_quotes(tok[7:]), set(), libs)
                if libs & sibling_libs:
                    keep()
                i += 1
            elif tok.startswith("-l") and len(tok) > 2:
                libs = set()
                add_product_names(strip_outer_quotes(tok[2:]), set(), libs)
                if libs & sibling_libs:
                    keep()
                i += 1
            else:
                stripped = strip_outer_quotes(tok)
                stripped_low = stripped.strip().rstrip("/").lower()
                if any(
                    stripped_low.endswith(sfx) and len(stripped_low) > len(sfx)
                    for sfx in PRODUCT_SUFFIXES
                ):
                    path_names = set()
                    add_product_names(stripped, path_names, set(), allow_lib=False)
                    if path_names & sibling_names:
                        keep(f"implicit sibling path {tok} in OTHER_LDFLAGS")
                i += 1
    return inherits


project_dir = Path(sys.argv[1])
scheme_name = sys.argv[2]
scheme_path = project_dir / "xcshareddata" / "xcschemes" / f"{scheme_name}.xcscheme"
pbxproj_path = project_dir / "project.pbxproj"

if not scheme_path.is_file() or not pbxproj_path.is_file():
    keep()

try:
    pbxproj = pbxproj_path.read_text(encoding="utf-8")
except (OSError, UnicodeDecodeError) as exc:
    keep(f"unreadable pbxproj: {exc}")

try:
    parsed = PbxParser(pbxproj).parse()
except ValueError as exc:
    keep(f"unparseable pbxproj: {exc}")

objects = parsed.get("objects")
root_id = parsed.get("rootObject")
if not isinstance(objects, dict) or not isinstance(root_id, str):
    keep("missing objects or rootObject in pbxproj")
root_obj = objects.get(root_id)
if not isinstance(root_obj, dict) or root_obj.get("isa") != "PBXProject":
    keep("missing PBXProject root object")

pkg_refs = root_obj.get("packageReferences")
if not isinstance(pkg_refs, list) or not pkg_refs:
    keep()

try:
    root = ET.parse(scheme_path).getroot()
except (OSError, ET.ParseError) as exc:
    keep(f"unreadable or unparseable scheme: {exc}")

build_actions = root.findall(".//BuildAction")
if len(build_actions) != 1:
    keep("expected exactly one BuildAction in scheme")
build_action = build_actions[0]
check_implicit = build_action.get("buildImplicitDependencies") != "NO"

target_ids = []
for entry in build_action.findall("BuildActionEntries/BuildActionEntry"):
    if entry.get("buildForArchiving") != "YES":
        continue
    ref = entry.find("BuildableReference")
    if ref is None:
        keep()
    if ref.get("ReferencedContainer", "") != f"container:{project_dir.name}":
        keep()
    blueprint_id = ref.get("BlueprintIdentifier")
    if not blueprint_id:
        keep()
    target_ids.append(blueprint_id)

if not target_ids:
    keep()

for target_id in target_ids:
    target = objects.get(target_id)
    if not isinstance(target, dict) or target.get("isa") != "PBXNativeTarget":
        keep(f"missing archived PBXNativeTarget {target_id}")
    for field in ("packageProductDependencies", "dependencies"):
        value = target.get(field)
        if value is None:
            continue
        if not isinstance(value, list) or value:
            keep()
    build_phases = target.get("buildPhases")
    if not isinstance(build_phases, list):
        keep(f"missing buildPhases for target {target_id}")
    for phase_id in build_phases:
        if not isinstance(phase_id, str):
            keep(f"non-string buildPhase id in target {target_id}")
        phase = objects.get(phase_id)
        if not isinstance(phase, dict):
            keep(f"missing build phase {phase_id}")
        if phase.get("isa") != "PBXFrameworksBuildPhase":
            continue
        files = phase.get("files")
        if not isinstance(files, list):
            keep(f"missing files list in frameworks phase {phase_id}")
        for build_file_id in files:
            if not isinstance(build_file_id, str):
                keep(f"non-string build file id in phase {phase_id}")
            build_file = objects.get(build_file_id)
            if not isinstance(build_file, dict) or build_file.get("isa") != "PBXBuildFile":
                keep(f"missing PBXBuildFile {build_file_id}")
            if "productRef" in build_file:
                keep(f"SwiftPM productRef {build_file_id} in frameworks phase")

if check_implicit:
    target_id_set = set(target_ids)
    project_targets = root_obj.get("targets")
    if not isinstance(project_targets, list) or not all(
        isinstance(t, str) for t in project_targets
    ):
        keep("missing or invalid PBXProject targets list")
    sibling_product_ref_ids = set()
    sibling_names = set()
    sibling_libs = set()
    for obj_id in project_targets:
        if obj_id in target_id_set:
            continue
        obj = objects.get(obj_id)
        if not isinstance(obj, dict):
            keep(f"missing project target {obj_id}")
        if obj.get("isa") != "PBXNativeTarget":
            continue
        target_name = obj.get("name") if isinstance(obj.get("name"), str) else ""
        is_static_lib = obj.get("productType") in (
            "com.apple.product-type.library.static",
            "com.apple.product-type.library.dynamic",
        )
        product_ref_id = obj.get("productReference")
        if product_ref_id is not None:
            if not isinstance(product_ref_id, str):
                keep(f"non-string productReference on target {obj_id}")
            sibling_product_ref_ids.add(product_ref_id)
            product_ref = objects.get(product_ref_id)
            if not isinstance(product_ref, dict):
                keep(f"missing productReference {product_ref_id} on target {obj_id}")
            for attr in ("path", "name"):
                val = product_ref.get(attr)
                if isinstance(val, str):
                    if "$(" in val or "${" in val:
                        keep(f"variable product {attr} on sibling target {obj_id}")
                    add_product_names(val, sibling_names, sibling_libs)
        product_name = obj.get("productName")
        if isinstance(product_name, str):
            resolved = resolve_target_name_expr(product_name, target_name)
            if resolved is None:
                keep(f"unresolved productName on sibling target {obj_id}")
            add_product_names(resolved, sibling_names, sibling_libs, allow_lib=is_static_lib)
        cfg_list_id = obj.get("buildConfigurationList")
        if isinstance(cfg_list_id, str):
            cfg_list = objects.get(cfg_list_id)
            if isinstance(cfg_list, dict) and isinstance(cfg_list.get("buildConfigurations"), list):
                for cfg_id in cfg_list["buildConfigurations"]:
                    if not isinstance(cfg_id, str):
                        keep(f"non-string buildConfiguration id on sibling target {obj_id}")
                    cfg = objects.get(cfg_id)
                    if not isinstance(cfg, dict):
                        continue
                    settings = cfg.get("buildSettings")
                    if not isinstance(settings, dict):
                        continue
                    for key, val in settings.items():
                        if (key == "PRODUCT_NAME" or key.startswith("PRODUCT_NAME[")) and isinstance(
                            val, str
                        ):
                            resolved = resolve_target_name_expr(val, target_name)
                            if resolved is None:
                                keep(f"unresolved PRODUCT_NAME on sibling target {obj_id}")
                            add_product_names(
                                resolved, sibling_names, sibling_libs, allow_lib=is_static_lib
                            )

    proj_cfg_list_id = root_obj.get("buildConfigurationList")
    proj_cfg_list = objects.get(proj_cfg_list_id) if isinstance(proj_cfg_list_id, str) else None
    if not isinstance(proj_cfg_list, dict) or not isinstance(
        proj_cfg_list.get("buildConfigurations"), list
    ):
        keep("missing project buildConfigurationList")
    proj_configs_by_name = {}
    for cfg_id in proj_cfg_list["buildConfigurations"]:
        if not isinstance(cfg_id, str):
            keep("non-string project buildConfiguration id")
        cfg = objects.get(cfg_id)
        if not isinstance(cfg, dict) or cfg.get("isa") != "XCBuildConfiguration":
            keep(f"missing project XCBuildConfiguration {cfg_id}")
        name = cfg.get("name")
        if not isinstance(name, str) or not name or name in proj_configs_by_name:
            keep(f"invalid or duplicate project config name {name!r}")
        proj_configs_by_name[name] = cfg

    for target_id in target_ids:
        target = objects[target_id]
        for phase_id in target["buildPhases"]:
            phase = objects[phase_id]
            if phase.get("isa") != "PBXFrameworksBuildPhase":
                continue
            for build_file_id in phase["files"]:
                build_file = objects[build_file_id]
                file_ref_id = build_file.get("fileRef")
                if not isinstance(file_ref_id, str) or not file_ref_id:
                    keep(f"missing fileRef in PBXBuildFile {build_file_id}")
                if file_ref_id in sibling_product_ref_ids:
                    keep(f"implicit sibling productReference {file_ref_id}")
                file_ref = objects.get(file_ref_id)
                if not isinstance(file_ref, dict):
                    keep(f"missing fileRef object {file_ref_id}")
                file_names, file_libs = set(), set()
                has_name = False
                for attr in ("path", "name"):
                    val = file_ref.get(attr)
                    if isinstance(val, str) and val.strip():
                        if "$(" in val or "${" in val:
                            keep(f"variable {attr} in frameworks fileRef {file_ref_id}")
                        has_name = True
                        add_product_names(val, file_names, file_libs)
                if not has_name:
                    keep(f"unnamed frameworks fileRef {file_ref_id}")
                if file_names & sibling_names:
                    keep(f"implicit sibling product match on fileRef {file_ref_id}")

        cfg_list_id = target.get("buildConfigurationList")
        cfg_list = objects.get(cfg_list_id) if isinstance(cfg_list_id, str) else None
        if not isinstance(cfg_list, dict) or cfg_list.get("isa") != "XCConfigurationList":
            keep(f"missing buildConfigurationList on target {target_id}")
        cfg_ids = cfg_list.get("buildConfigurations")
        if not isinstance(cfg_ids, list) or not cfg_ids:
            keep(f"missing buildConfigurations on target {target_id}")
        for cfg_id in cfg_ids:
            if not isinstance(cfg_id, str):
                keep(f"non-string buildConfiguration id on target {target_id}")
            cfg = objects.get(cfg_id)
            if not isinstance(cfg, dict) or cfg.get("isa") != "XCBuildConfiguration":
                keep(f"missing XCBuildConfiguration {cfg_id}")
            if cfg.get("baseConfigurationReference"):
                keep(f"baseConfigurationReference on target config {cfg_id}")
            settings = cfg.get("buildSettings")
            if not isinstance(settings, dict):
                keep(f"missing buildSettings on config {cfg_id}")
            target_ld_keys = [
                key
                for key in settings
                if key == "OTHER_LDFLAGS" or key.startswith("OTHER_LDFLAGS[")
            ]
            check_project = "OTHER_LDFLAGS" not in settings
            for key in target_ld_keys:
                if check_ld_value(settings[key], sibling_names, sibling_libs):
                    check_project = True
            if check_project:
                proj_cfg = proj_configs_by_name.get(cfg.get("name"))
                if not isinstance(proj_cfg, dict):
                    keep(f"missing matching project config for {cfg.get('name')!r}")
                if proj_cfg.get("baseConfigurationReference"):
                    keep(f"baseConfigurationReference on project config {cfg.get('name')!r}")
                proj_settings = proj_cfg.get("buildSettings")
                if not isinstance(proj_settings, dict):
                    keep(f"missing buildSettings on project config {cfg.get('name')!r}")
                for key in proj_settings:
                    if key == "OTHER_LDFLAGS" or key.startswith("OTHER_LDFLAGS["):
                        check_ld_value(proj_settings[key], sibling_names, sibling_libs)

print("strip")
PY
	if [[ ${py_status} -ne 0 ]]; then
		rm -f "${action_file}"
		return "${py_status}"
	fi
	action="$(cat "${action_file}")" || {
		rm -f "${action_file}"
		return 1
	}
	rm -f "${action_file}"

	if [[ ${action} == "keep" ]]; then
		return 0
	fi
	if [[ ${action} != "strip" ]]; then
		echo "::error::Unexpected project inspection result: ${action}" >&2
		exit 1
	fi

	echo "🧹 Staging ${project_name} without unused SwiftPM package references"
	rm -rf "${stage_dir}"
	mkdir -p "${BUILD_DIR}/project"
	cp -R "${ROOT}/${local_path}" "${stage_dir}"
	rm -rf "${stage_dir}/Example" "${stage_dir}/.build" "${stage_dir}/.swiftpm"

	python3 - "${staged_project}/project.pbxproj" <<'PY'
import re
import sys
from pathlib import Path

pbxproj_path = Path(sys.argv[1])
text = pbxproj_path.read_text(encoding="utf-8")

product_build_file_ids = set()


def strip_product_build_file(match: re.Match) -> str:
    product_build_file_ids.add(match.group(1))
    return ""


text = re.sub(
    r"^\t\t([0-9A-Fa-f]+)\b[^\n]*\{isa = PBXBuildFile;[^\n]*\bproductRef = [^\n]*\};\n",
    strip_product_build_file,
    text,
    flags=re.M,
)

for build_file_id in product_build_file_ids:
    text = re.sub(
        rf"^\t+{re.escape(build_file_id)}\b[^\n]*\n",
        "",
        text,
        flags=re.M,
    )

text = re.sub(
    r"packageReferences\s*=\s*\([^;]*?\)\s*;",
    "packageReferences = (\n\t\t\t);",
    text,
    flags=re.S,
)
text = re.sub(
    r"packageProductDependencies\s*=\s*\([^;]*?\)\s*;",
    "packageProductDependencies = (\n\t\t\t);",
    text,
    flags=re.S,
)

for section in (
    "XCLocalSwiftPackageReference",
    "XCRemoteSwiftPackageReference",
    "XCSwiftPackageProductDependency",
):
    text = re.sub(
        rf"\n/\* Begin {section} section \*/\n.*?/\* End {section} section \*/\n",
        "\n",
        text,
        flags=re.S,
    )

for forbidden in (
    "XCLocalSwiftPackageReference",
    "XCRemoteSwiftPackageReference",
    "XCSwiftPackageProductDependency",
    "productRef =",
):
    if forbidden in text:
        raise SystemExit(
            f"::error::{pbxproj_path}: SwiftPM reference '{forbidden}' remained after stripping"
        )

pbxproj_path.write_text(text, encoding="utf-8")
PY

	KIT_PROJECT="${staged_project}"
}

# Exits unless the file's SHA-256 is the expected digest. A missing or malformed
# digest exits too, so an unpinned dependency is never unpacked.
verify_sha256() {
	local file="$1" expected="$2" actual

	if [[ ! ${expected} =~ ^[0-9a-f]{64}$ ]]; then
		echo "::error::Expected a sha256 of 64 lowercase hex characters for $(basename "${file}")" >&2
		exit 1
	fi
	actual="$(shasum -a 256 "${file}" | cut -d ' ' -f 1)"
	if [[ ${actual} != "${expected}" ]]; then
		echo "::error::$(basename "${file}") has SHA-256 ${actual}, expected ${expected}" >&2
		exit 1
	fi
}

# Downloads a partner xcframework zip, checks it against its pinned sha256 and
# sets DEPENDENCY_XCFRAMEWORK_PATH.
fetch_dependency_xcframework() {
	local index="$1"
	local framework version url_template sha256 url destination staging archive unpacked

	framework="$(dependency_field "${index}" framework)"
	version="$(dependency_field "${index}" version)"
	url_template="$(dependency_field "${index}" url)"
	sha256="$(dependency_field "${index}" sha256)"

	if [[ -z ${framework} || -z ${version} || -z ${url_template} ]]; then
		echo "::error::Dependency is missing framework, version or url" >&2
		exit 1
	fi

	url="${url_template//\{version\}/${version}}"
	destination="${BUILD_DIR}/${framework}.xcframework"
	DEPENDENCY_XCFRAMEWORK_PATH="${destination}"

	if [[ -d ${destination} ]]; then
		echo "♻️  Reusing ${destination}"
		return
	fi

	staging="${BUILD_DIR}/${framework}-download"
	archive="${staging}/${framework}.xcframework.zip"
	echo "⬇️  Fetching ${framework} ${version}"
	rm -rf "${staging}"
	mkdir -p "${staging}"
	if ! curl -fsSL -o "${archive}" "${url}"; then
		echo "::error::Failed to download ${url}" >&2
		exit 1
	fi
	verify_sha256 "${archive}" "${sha256}"
	unzip -q "${archive}" -d "${staging}"

	unpacked="$(find "${staging}" -maxdepth 2 -name "${framework}.xcframework" -type d | head -1)"
	if [[ -z ${unpacked} ]]; then
		# Some zips nest a differently named xcframework; take the first one found.
		unpacked="$(find "${staging}" -maxdepth 2 -name '*.xcframework' -type d | head -1)"
	fi
	if [[ -z ${unpacked} ]]; then
		echo "::error::No .xcframework found in ${url}" >&2
		exit 1
	fi
	mv "${unpacked}" "${destination}"
	rm -rf "${staging}"
}

# Sets CORE_XCFRAMEWORK_PATH.
build_core_xcframework() {
	local destination="${BUILD_DIR}/${CORE_MODULE}.xcframework"

	if [[ -n ${CORE_XCFRAMEWORK-} ]]; then
		CORE_XCFRAMEWORK_PATH="${CORE_XCFRAMEWORK}"
		echo "♻️  Using prebuilt core SDK at ${CORE_XCFRAMEWORK_PATH}"
		return
	fi

	CORE_XCFRAMEWORK_PATH="${destination}"
	if [[ -d ${destination} ]]; then
		echo "♻️  Reusing ${destination}"
		return
	fi

	echo "🏗️  Building core SDK xcframework"
	(
		cd "${ROOT}"
		chmod +x ./Scripts/xcframework.sh
		rm -rf archives "${CORE_MODULE}.xcframework" "${CORE_MODULE}_Swift.xcframework"
		./Scripts/xcframework.sh mParticle-Apple-SDK
		mv "${CORE_MODULE}.xcframework" "${destination}"
		rm -rf archives "${CORE_MODULE}_Swift.xcframework"
	)
}

# Absolute path to the directory holding the .framework for a platform variant.
slice_search_path() {
	local xcframework="$1" variant="$2" platform="$3" slice platform_key
	platform_key="$(printf '%s' "${platform}" | tr '[:upper:]' '[:lower:]')"

	case "${variant}" in
	device)
		slice="$(find "${xcframework}" -maxdepth 1 -type d -name "${platform_key}-arm64" | head -1)"
		;;
	simulator)
		slice="$(find "${xcframework}" -maxdepth 1 -type d -name "${platform_key}-*-simulator" | head -1)"
		;;
	*)
		echo "::error::Unknown variant ${variant}" >&2
		exit 1
		;;
	esac

	if [[ -z ${slice} ]]; then
		echo "::error::No ${platform} ${variant} slice in $(basename "${xcframework}")" >&2
		exit 1
	fi
	echo "${slice}"
}

# Sets ARCHIVE_PATH. Links the Dynamic scheme against core + partner frameworks.
archive_slice() {
	local variant="$1" platform_name="$2"
	local platform archive_path search_paths=() path

	case "${variant}" in
	device)
		platform="generic/platform=${platform_name}"
		archive_path="${ARCHIVE_DIR}/${MODULE}-${platform_name}"
		;;
	simulator)
		platform="generic/platform=${platform_name} Simulator"
		archive_path="${ARCHIVE_DIR}/${MODULE}-${platform_name}_Simulator"
		;;
	*)
		echo "::error::Unknown variant ${variant}" >&2
		exit 1
		;;
	esac

	path="$(slice_search_path "${CORE_XCFRAMEWORK_PATH}" "${variant}" "${platform_name}")"
	search_paths+=("${path}")

	for path in "${DEPENDENCY_PATHS[@]}"; do
		search_paths+=("$(slice_search_path "${path}" "${variant}" "${platform_name}")")
	done

	echo "🏗️  Archiving ${MODULE} for ${platform}"
	xcodebuild archive \
		-project "${KIT_PROJECT}" \
		-scheme "${KIT_SCHEME}" \
		-destination "${platform}" \
		-archivePath "${archive_path}" \
		-packageAuthorizationProvider netrc \
		"${BUILD_SETTINGS[@]}" \
		MPARTICLE_DEPENDENCY_FRAMEWORK_PATHS="${search_paths[*]}"

	ARCHIVE_PATH="${archive_path}.xcarchive"
}

# Copies the kit's package to STAGE_DIR and edits the copy's manifest: the
# library product becomes a dynamic framework named after the module, the core
# SDK dependency points at this checkout, and the privacy manifest is left out of
# SwiftPM's resource bundle so complete_framework() can put it in the framework.
# Sets PACKAGE_NAME, TARGET_DIR and HEADERS_DIR (relative to STAGE_DIR) and
# PRIVACY_MANIFEST.
stage_package() {
	local local_path info fields

	local_path="$(kit_field local_path)"
	STAGE_DIR="${BUILD_DIR}/package/$(basename "${local_path}")"
	rm -rf "${STAGE_DIR}"
	mkdir -p "${BUILD_DIR}/package"
	cp -R "${ROOT}/${local_path}" "${STAGE_DIR}"
	rm -rf "${STAGE_DIR}/Example" "${STAGE_DIR}/.build" "${STAGE_DIR}/.swiftpm"

	python3 - "${STAGE_DIR}/Package.swift" "${ROOT}" "${MODULE}" <<'PY'
import re, sys

path, root, module = sys.argv[1:]
text = open(path).read()
edits = (
    (r'\.package\((?:name:\s*"[^"]*",\s*)?path:\s*"\.\./\.\./\.\./"\)',
     f'.package(name: "mparticle-apple-sdk", path: "{root}")'),
    (r'\.library\(\s*name:\s*"[^"]+"', f'.library(name: "{module}", type: .dynamic'),
    # The argument and its comma, whether it sits before other arguments or last.
    (r'resources:\s*\[\s*\.process\("PrivacyInfo\.xcprivacy"\)\s*\],\s*'
     r'|,\s*resources:\s*\[\s*\.process\("PrivacyInfo\.xcprivacy"\)\s*\](?=\s*\))', ""),
)
for pattern, replacement in edits:
    text, count = re.subn(pattern, lambda _: replacement, text)
    if count != 1:
        raise SystemExit(f"::error::{path}: expected one match of {pattern}, found {count}")
# A project framework target's Release build compiles NSAssert out (ENABLE_NS_ASSERTIONS=NO); a package target
# keeps it, and the setting on the command line would reach the core and partner targets too.
text += """
for case let library as Product.Library in package.products {
    for target in package.targets where library.targets.contains(target.name) {
        target.cSettings = (target.cSettings ?? []) + [.define("NS_BLOCK_ASSERTIONS", to: "1")]
    }
}
"""
open(path, "w").write(text)
PY

	info="$(cd "${STAGE_DIR}" && USE_LOCAL_VERSION=1 swift package dump-package)"
	fields="$(python3 -c '
import json, os, sys

package = json.loads(sys.argv[1])
libraries = [p for p in package["products"] if "library" in p["type"]]
if len(libraries) != 1 or len(libraries[0]["targets"]) != 1:
    raise SystemExit("::error::expected one library product with one target")
name = libraries[0]["targets"][0]
target = next(t for t in package["targets"] if t["name"] == name)
if "NS_BLOCK_ASSERTIONS=1" not in json.dumps(target.get("settings", [])):
    raise SystemExit("::error::the kit target does not block NSAssert")
if target.get("resources"):
    raise SystemExit("::error::resources other than PrivacyInfo.xcprivacy would not reach the framework")
target_dir = target.get("path") or "Sources/" + name
print(package["name"])
print(target_dir)
print(os.path.normpath(os.path.join(target_dir, target.get("publicHeadersPath") or "include")))
' "${info}")"
	{
		read -r PACKAGE_NAME
		read -r TARGET_DIR
		read -r HEADERS_DIR
	} <<<"${fields}"

	# Xcode still bundles an undeclared privacy manifest that sits in the public
	# headers folder, so move it out of the staged target.
	PRIVACY_MANIFEST="${BUILD_DIR}/PrivacyInfo.xcprivacy"
	rm -f "${PRIVACY_MANIFEST}"
	if [[ ! -f "${STAGE_DIR}/${TARGET_DIR}/PrivacyInfo.xcprivacy" ]]; then
		echo "::error::Missing privacy manifest ${TARGET_DIR}/PrivacyInfo.xcprivacy" >&2
		exit 1
	fi
	mv "${STAGE_DIR}/${TARGET_DIR}/PrivacyInfo.xcprivacy" "${PRIVACY_MANIFEST}"
}

# The <module>VersionNumber and VersionString symbols Xcode generates for a
# project framework target (VERSIONING_SYSTEM=apple-generic), for kits whose
# umbrella header declares a version number (some under an older name), as their
# projects versioned them. Setting that on the command line would also version
# every package target, giving the kit's object file a duplicate.
write_version_source() {
	if ! grep -qs "VersionNumber;" "${STAGE_DIR}/${HEADERS_DIR}/${MODULE}.h"; then
		return 0
	fi
	cat >"${STAGE_DIR}/${TARGET_DIR}/${MODULE}_vers.c" <<EOF
 extern const unsigned char ${MODULE}VersionString[];
 extern const double ${MODULE}VersionNumber;

 const unsigned char ${MODULE}VersionString[] __attribute__ ((used)) = "@(#)PROGRAM:${MODULE}  PROJECT:${PACKAGE_NAME}-1" "\n";
 const double ${MODULE}VersionNumber __attribute__ ((used)) = (double)1.;
EOF
}

# Adds what a package archive leaves out of the framework: the public headers,
# the module map Xcode generates for them, the privacy manifest and the
# CFBundleSignature the kits' Info.plist files set.
complete_framework() {
	local framework="$1"

	if [[ ! -f "${framework}/${MODULE}" ]]; then
		echo "::error::The archive has no ${MODULE}.framework" >&2
		exit 1
	fi
	if [[ ! -f "${STAGE_DIR}/${HEADERS_DIR}/${MODULE}.h" ]]; then
		echo "::error::No umbrella header ${HEADERS_DIR}/${MODULE}.h" >&2
		exit 1
	fi
	mkdir -p "${framework}/Headers" "${framework}/Modules"
	cp "${STAGE_DIR}/${HEADERS_DIR}"/*.h "${framework}/Headers/"
	cat >"${framework}/Modules/module.modulemap" <<EOF
framework module ${MODULE} {
  umbrella header "${MODULE}.h"
  export *

  module * { export * }
}
EOF
	if [[ ! -f ${PRIVACY_MANIFEST} ]]; then
		echo "::error::Missing staged privacy manifest ${PRIVACY_MANIFEST}" >&2
		exit 1
	fi
	cp "${PRIVACY_MANIFEST}" "${framework}/"
	if ! "${PLIST_BUDDY}" -c "Set :CFBundleSignature ????" "${framework}/Info.plist" 2>/dev/null; then
		"${PLIST_BUDDY}" -c "Add :CFBundleSignature string ????" "${framework}/Info.plist"
	fi
}

# Archives the device and simulator slices for one platform and adds them to
# XCFRAMEWORK_ARGS. The settings after BUILD_SETTINGS match the kits' Xcode
# projects: their bundle identifiers, dylib version 1, and clang as the linker
# driver, since swiftc records the deployment target as the SDK version.
archive_package_slices() {
	local platform="$1" variant destination archive_path bundle_id settings setting
	local kit_settings=()

	settings="$(kit_field "build_settings_${platform}")"
	while IFS= read -r setting; do
		if [[ -n ${setting} ]]; then
			kit_settings+=("${setting}")
		fi
	done <<<"${settings}"

	bundle_id="com.mparticle.${PACKAGE_NAME}"
	if [[ ${platform} == "tvOS" ]]; then
		bundle_id+="-tvOS"
	fi

	for variant in device simulator; do
		destination="generic/platform=${platform}"
		archive_path="${ARCHIVE_DIR}/${MODULE}-${platform}"
		if [[ ${variant} == "simulator" ]]; then
			destination+=" Simulator"
			archive_path+="_Simulator"
		fi

		echo "🏗️  Archiving ${MODULE} for ${destination}"
		# shellcheck disable=SC2016 # $(LOCAL_LIBRARY_DIR) is an Xcode build setting
		(cd "${STAGE_DIR}" && USE_LOCAL_VERSION=1 xcodebuild archive \
			-scheme "${PACKAGE_NAME}" \
			-destination "${destination}" \
			-archivePath "${archive_path}" \
			-derivedDataPath "${BUILD_DIR}/DerivedData" \
			-packageAuthorizationProvider netrc \
			"${BUILD_SETTINGS[@]}" \
			${kit_settings[@]+"${kit_settings[@]}"} \
			'INSTALL_PATH=$(LOCAL_LIBRARY_DIR)/Frameworks' \
			PRODUCT_BUNDLE_IDENTIFIER="${bundle_id}" \
			DYLIB_COMPATIBILITY_VERSION=1 \
			DYLIB_CURRENT_VERSION=1 \
			LINKER_DRIVER=clang)

		complete_framework "${archive_path}.xcarchive/Products/Library/Frameworks/${MODULE}.framework"
		XCFRAMEWORK_ARGS+=(-archive "${archive_path}.xcarchive" -framework "${MODULE}.framework")
	done
}

build_package() {
	local platform_list platforms platform

	MODULE="$(kit_field module)"
	mkdir -p "${BUILD_DIR}" "${OUTPUT_DIR}"
	stage_package
	echo "📌 Building ${KIT_NAME} (${MODULE}) from ${PACKAGE_NAME}/Package.swift"
	write_version_source

	rm -rf "${ARCHIVE_DIR}" "${OUTPUT_DIR:?}/${MODULE}.xcframework"
	mkdir -p "${ARCHIVE_DIR}"

	XCFRAMEWORK_ARGS=()
	platform_list="$(kit_field platforms)"
	IFS=',' read -ra platforms <<<"${platform_list}"
	for platform in "${platforms[@]}"; do
		archive_package_slices "${platform}"
	done

	xcodebuild -create-xcframework "${XCFRAMEWORK_ARGS[@]}" -output "${OUTPUT_DIR}/${MODULE}.xcframework"
	rm -rf "${ARCHIVE_DIR}"
}

build_dynamic() {
	local local_path count index device_archive simulator_archive
	local verify_args=()

	local_path="$(kit_field local_path)"
	KIT_SCHEME="$(kit_field scheme)"
	MODULE="$(kit_field module)"
	KIT_PROJECT="$(find_kit_project "${local_path}")"

	mkdir -p "${BUILD_DIR}" "${OUTPUT_DIR}"
	prepare_kit_project "${local_path}"
	echo "📌 Building ${KIT_NAME} (${MODULE}) via ${KIT_SCHEME}"

	build_core_xcframework

	DEPENDENCY_PATHS=()
	count="$(dependency_count)"
	for ((index = 0; index < count; index++)); do
		fetch_dependency_xcframework "${index}"
		DEPENDENCY_PATHS+=("${DEPENDENCY_XCFRAMEWORK_PATH}")
	done

	rm -rf "${ARCHIVE_DIR}" "${OUTPUT_DIR:?}/${MODULE}.xcframework"
	mkdir -p "${ARCHIVE_DIR}"

	# iOS only for now; kits that also ship tvOS can extend destinations later.
	archive_slice device iOS
	device_archive="${ARCHIVE_PATH}"
	archive_slice simulator iOS
	simulator_archive="${ARCHIVE_PATH}"

	xcodebuild -create-xcframework \
		-archive "${device_archive}" -framework "${MODULE}.framework" \
		-archive "${simulator_archive}" -framework "${MODULE}.framework" \
		-output "${OUTPUT_DIR}/${MODULE}.xcframework"

	rm -rf "${ARCHIVE_DIR}"

	echo "🔍 Verifying the kit does not redefine its dependencies"
	chmod +x "${ROOT}/Scripts/verify_kit_xcframework_symbols.sh"
	verify_args=(
		"${OUTPUT_DIR}/${MODULE}.xcframework"
		"${CORE_XCFRAMEWORK_PATH}"
	)
	if [[ ${#DEPENDENCY_PATHS[@]} -gt 0 ]]; then
		verify_args+=("${DEPENDENCY_PATHS[@]}")
	fi
	"${ROOT}/Scripts/verify_kit_xcframework_symbols.sh" "${verify_args[@]}"
}

main() {
	local dynamic

	if [[ $# -lt 1 ]]; then
		echo "usage: $(basename "$0") <kit-name>" >&2
		exit 2
	fi
	init_kit_paths "$1"

	load_kit_config >/dev/null
	dynamic="$(kit_field dynamic)"
	if [[ ${dynamic} == "yes" ]]; then
		build_dynamic
	else
		build_package
	fi

	(cd "${OUTPUT_DIR}" && rm -f "${MODULE}.xcframework.zip" && zip -qr "${MODULE}.xcframework.zip" "${MODULE}.xcframework")
	echo "✅ ${OUTPUT_DIR}/${MODULE}.xcframework.zip"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	main "$@"
fi
