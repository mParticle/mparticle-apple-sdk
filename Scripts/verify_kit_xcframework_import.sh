#!/usr/bin/env bash
#
# verify_kit_xcframework_import.sh
#
# Builds the distributable AppsFlyer kit xcframework (representative kit) and
# checks two things manual xcframework consumers depend on:
#
#   1. The kit does not redefine symbols from the core SDK or AppsFlyer, which
#      would give an app two copies of those classes. Enforced by the build.
#   2. Kit public headers compile against the core SDK xcframework module
#      (mParticle_Apple_SDK), not only the SPM/CocoaPods ObjC module name.
#
# It also builds the Kochava kit (iOS and tvOS) from its Package.swift, as every
# kit without an Xcode project is built, imports its module on both iOS and tvOS
# simulators, and verifies the generated version symbol is exported in every
# architecture of each device and simulator slice.
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-${ROOT}/build/xcframework-import-smoke}"
CORE_MODULE="mParticle_Apple_SDK"
KIT_NAME="appsflyer-6"
KIT_MODULE="mParticle_AppsFlyer"
SMOKE_SOURCE="${ROOT}/Tests/XCFrameworkImportSmoke/smoke.m"

# build_kit_xcframework.sh builds the core SDK here when it is not given a
# prebuilt one.
CORE_XCFRAMEWORK="${ROOT}/build/kit-xcframework/${KIT_NAME}/${CORE_MODULE}.xcframework"
KIT_XCFRAMEWORK="${BUILD_DIR}/${KIT_MODULE}.xcframework"
PACKAGE_KIT_NAME="kochava-11"
PACKAGE_KIT_MODULE="mParticle_Kochava"
PACKAGE_KIT_XCFRAMEWORK="${BUILD_DIR}/${PACKAGE_KIT_MODULE}.xcframework"
PACKAGE_SMOKE_SOURCE="${ROOT}/Tests/XCFrameworkImportSmoke/package_kit_smoke.m"

framework_search_path() {
	local xcf="$1" platform="$2" slice
	for slice in "${xcf}/${platform}-"*simulator/*.framework; do
		if [[ -d ${slice} ]]; then
			dirname "${slice}"
			return 0
		fi
	done
	return 0
}

build_xcframeworks() {
	echo "🏗️  Building distributable ${KIT_NAME} kit xcframework..."
	chmod +x "${ROOT}/Scripts/build_kit_xcframework.sh"
	rm -rf "${KIT_XCFRAMEWORK}"
	OUTPUT_DIR="${BUILD_DIR}" "${ROOT}/Scripts/build_kit_xcframework.sh" "${KIT_NAME}"

	echo "🏗️  Building ${PACKAGE_KIT_NAME} kit xcframework from its Swift package..."
	rm -rf "${PACKAGE_KIT_XCFRAMEWORK}"
	OUTPUT_DIR="${BUILD_DIR}" "${ROOT}/Scripts/build_kit_xcframework.sh" "${PACKAGE_KIT_NAME}"
}

compile_smoke_test() {
	local kit_xcframework="$1" smoke_source="$2" platform="${3:-ios}"
	local sdk arch target_triple core_fw_path kit_fw_path sdk_path

	arch="$(uname -m)"
	case "${platform}" in
	ios)
		sdk="iphonesimulator"
		target_triple="${arch}-apple-ios15.5-simulator"
		;;
	tvos)
		sdk="appletvsimulator"
		target_triple="${arch}-apple-tvos16.4-simulator"
		;;
	*)
		echo "::error::Unsupported smoke test platform: ${platform}" >&2
		exit 1
		;;
	esac

	echo "🧪 Compiling $(basename "${smoke_source}") (${platform}) against xcframework modules..."
	core_fw_path="$(framework_search_path "${CORE_XCFRAMEWORK}" "${platform}")"
	kit_fw_path="$(framework_search_path "${kit_xcframework}" "${platform}")"
	sdk_path="$(xcrun --sdk "${sdk}" --show-sdk-path)"

	if [[ -z ${core_fw_path} || -z ${kit_fw_path} ]]; then
		echo "::error::Could not locate ${platform} simulator framework slices in xcframeworks" >&2
		exit 1
	fi

	xcrun --sdk "${sdk}" clang -fsyntax-only -fmodules -fobjc-arc \
		-target "${target_triple}" \
		-isysroot "${sdk_path}" \
		-iframework "${core_fw_path}" \
		-iframework "${kit_fw_path}" \
		"${smoke_source}"

	echo "✅ Kit xcframework import smoke test (${platform}) passed"
}

verify_version_symbol() {
	local kit_xcframework="$1" kit_module="$2" platform="$3"
	local slice_dir slice_name binary arch_list arch symbols
	local found_device=0 found_simulator=0
	local archs=()

	for slice_dir in "${kit_xcframework}/${platform}-"*/; do
		[[ -d ${slice_dir} ]] || continue
		slice_name="$(basename "${slice_dir}")"
		case "${slice_name}" in
		*-simulator) found_simulator=1 ;;
		*-maccatalyst) ;;
		*) found_device=1 ;;
		esac

		binary="${slice_dir}${kit_module}.framework/${kit_module}"
		if [[ ! -f ${binary} ]]; then
			echo "::error::Could not locate ${slice_name} binary for ${kit_module}" >&2
			exit 1
		fi

		arch_list="$(xcrun lipo -archs "${binary}")"
		read -ra archs <<<"${arch_list}"
		if [[ ${#archs[@]} -eq 0 ]]; then
			echo "::error::No architectures found in ${kit_module} (${slice_name})" >&2
			exit 1
		fi

		for arch in "${archs[@]}"; do
			symbols="$(xcrun nm -arch "${arch}" -gU "${binary}")"
			if ! grep -Eq "(^|[[:space:]])_${kit_module}VersionNumber$" <<<"${symbols}"; then
				echo "::error::${kit_module} (${slice_name}, ${arch}) does not export _${kit_module}VersionNumber" >&2
				exit 1
			fi
			echo "✅ Verified _${kit_module}VersionNumber export (${slice_name}, ${arch})"
		done
	done

	if [[ ${found_device} -ne 1 || ${found_simulator} -ne 1 ]]; then
		echo "::error::Expected both ${platform} device and simulator slices in ${kit_xcframework}" >&2
		exit 1
	fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	mkdir -p "${BUILD_DIR}"
	build_xcframeworks
	compile_smoke_test "${KIT_XCFRAMEWORK}" "${SMOKE_SOURCE}" ios
	compile_smoke_test "${PACKAGE_KIT_XCFRAMEWORK}" "${PACKAGE_SMOKE_SOURCE}" ios
	verify_version_symbol "${PACKAGE_KIT_XCFRAMEWORK}" "${PACKAGE_KIT_MODULE}" ios
	compile_smoke_test "${PACKAGE_KIT_XCFRAMEWORK}" "${PACKAGE_SMOKE_SOURCE}" tvos
	verify_version_symbol "${PACKAGE_KIT_XCFRAMEWORK}" "${PACKAGE_KIT_MODULE}" tvos
fi
