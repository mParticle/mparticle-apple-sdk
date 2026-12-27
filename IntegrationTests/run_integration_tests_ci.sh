#!/bin/bash
# shellcheck disable=SC2155
# shellcheck disable=SC2312
# CI-specific integration test script that runs WireMock as a Java process
# instead of Docker (for GitHub Actions macOS runners)
set -e

# === Parse script-specific arguments ===
HTTP_PORT=${1:-8080}
# Use port 443 for HTTPS since the SDK connects to this port by default
# Note: This requires elevated privileges on macOS
HTTPS_PORT=${2:-443}
MAPPINGS_DIR=${3:-"./wiremock-recordings"}

# Source common functions
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/common.sh"

# === CI-specific configuration ===
WIREMOCK_JAR="${WIREMOCK_JAR:-../wiremock.jar}"
WIREMOCK_PID_FILE="${SCRIPT_DIR}/wiremock.pid"
WIREMOCK_LOG_FILE="${SCRIPT_DIR}/wiremock.log"

# Tracks which version was injected so we can restore the placeholder on cleanup
SDK_INJECTED_VERSION=""

# Set by create_wiremock_certificate
WIREMOCK_TLS_DIR=""
WIREMOCK_CA=""
WIREMOCK_KEYSTORE=""

# The diagnostic report, taken once before WireMock stops; the workflow uploads this folder on failure
DIAGNOSTICS_DIR="${SCRIPT_DIR}/artifacts"
DIAGNOSTICS_WRITTEN=false
DIAGNOSTIC_MARKS=()

# Set by run_auto_screen_integration_tests so cleanup removes it on any exit.
AUTO_SCREEN_STUBS_DIR=""

# === Generate project with Tuist (using source-based distribution) ===
echo "🔄 Generating project with Tuist..."
tuist generate --no-open

inject_sdk_version() {
	local VERSION
	VERSION="${SDK_VERSION:-$(tr -d '[:space:]' <"${SCRIPT_DIR}/../VERSION" 2>/dev/null)}"

	if [[ -z ${VERSION} ]]; then
		echo "❌ Could not determine SDK version (set SDK_VERSION env var or ensure VERSION file exists)"
		exit 1
	fi

	echo "🔄 Injecting SDK version ${VERSION} into mapping files..."
	local MAPPINGS_FILES="${MAPPINGS_DIR}/mappings"

	python3 - "${VERSION}" "${MAPPINGS_FILES}" <<'EOF'
import sys, os, glob
version, mappings_dir = sys.argv[1], sys.argv[2]
for f in glob.glob(os.path.join(mappings_dir, '*.json')):
    with open(f, 'r') as fh:
        content = fh.read()
    if 'SDK_VERSION_PLACEHOLDER' in content:
        with open(f, 'w') as fh:
            fh.write(content.replace('SDK_VERSION_PLACEHOLDER', version))
EOF

	SDK_INJECTED_VERSION="${VERSION}"
	echo "✅ SDK version ${VERSION} injected"
}

restore_sdk_version_placeholder() {
	if [[ -z ${SDK_INJECTED_VERSION} ]]; then
		return 0
	fi

	echo "🔄 Restoring SDK_VERSION_PLACEHOLDER in mapping files..."
	local MAPPINGS_FILES="${MAPPINGS_DIR}/mappings"

	python3 - "${SDK_INJECTED_VERSION}" "${MAPPINGS_FILES}" <<'EOF'
import sys, os, glob
version, mappings_dir = sys.argv[1], sys.argv[2]
for f in glob.glob(os.path.join(mappings_dir, '*.json')):
    with open(f, 'r') as fh:
        content = fh.read()
    if version in content:
        with open(f, 'w') as fh:
            fh.write(content.replace(version, 'SDK_VERSION_PLACEHOLDER'))
EOF

	echo "✅ SDK_VERSION_PLACEHOLDER restored"
}

escape_mapping_bodies() {
	echo "🔄 Converting mapping bodies to escaped format (WireMock-compatible)..."
	local MAPPINGS_FILES="${MAPPINGS_DIR}/mappings"

	if [[ -d ${MAPPINGS_FILES} ]] && [[ -n "$(ls -A "${MAPPINGS_FILES}"/*.json 2>/dev/null)" ]]; then
		for mapping_file in "${MAPPINGS_FILES}"/*.json; do
			if [[ -f ${mapping_file} ]]; then
				python3 transform_mapping_body.py "${mapping_file}" escape >/dev/null 2>&1 || {
					echo "⚠️  Failed to escape $(basename "${mapping_file}")"
				}
			fi
		done
	fi
}

unescape_mapping_bodies() {
	echo "🔄 Converting mapping bodies back to unescaped format (readable)..."
	local MAPPINGS_FILES="${MAPPINGS_DIR}/mappings"

	if [[ -d ${MAPPINGS_FILES} ]] && [[ -n "$(ls -A "${MAPPINGS_FILES}"/*.json 2>/dev/null)" ]]; then
		for mapping_file in "${MAPPINGS_FILES}"/*.json; do
			if [[ -f ${mapping_file} ]]; then
				python3 transform_mapping_body.py "${mapping_file}" unescape >/dev/null 2>&1 || {
					echo "⚠️  Failed to unescape $(basename "${mapping_file}")"
				}
			fi
		done
	fi
}

create_wiremock_certificate() {
	# With pinning disabled the SDK still requires system trust, so WireMock serves a certificate
	# from a throwaway CA that the simulator is told to trust.
	echo "🔐 Creating a throwaway certificate authority for WireMock's HTTPS port..."
	WIREMOCK_TLS_DIR="$(mktemp -d)"
	local CONFIG="${WIREMOCK_TLS_DIR}/openssl.cnf"
	cat >"${CONFIG}" <<'EOF'
[req]
distinguished_name = dn
[dn]
[ca]
basicConstraints = critical, CA:TRUE
keyUsage = critical, keyCertSign, cRLSign
[server]
basicConstraints = CA:FALSE
keyUsage = digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = IP:127.0.0.1, DNS:localhost
EOF
	(
		cd "${WIREMOCK_TLS_DIR}" &&
			openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 2 -subj "/CN=mParticle Integration Tests CA" \
				-config "${CONFIG}" -extensions ca -keyout ca.key -out ca.pem &&
			openssl req -new -newkey rsa:2048 -nodes -subj "/CN=127.0.0.1" -config "${CONFIG}" \
				-keyout server.key -out server.csr &&
			openssl x509 -req -sha256 -days 2 -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial \
				-extfile "${CONFIG}" -extensions server -out server.pem &&
			openssl pkcs12 -export -name wiremock -inkey server.key -in server.pem -certfile ca.pem \
				-passout pass:password -out wiremock.p12
	) >"${WIREMOCK_TLS_DIR}/openssl.log" 2>&1 || {
		echo "❌ Could not create the WireMock certificate:"
		cat "${WIREMOCK_TLS_DIR}/openssl.log"
		exit 1
	}
	WIREMOCK_CA="${WIREMOCK_TLS_DIR}/ca.pem"
	WIREMOCK_KEYSTORE="${WIREMOCK_TLS_DIR}/wiremock.p12"
	echo "✅ Certificate created"
}

trust_wiremock_certificate() {
	echo "🔐 Trusting the WireMock certificate authority on the simulator..."
	xcrun simctl keychain "${DEVICE_ID}" add-root-cert "${WIREMOCK_CA}"
	echo "✅ Certificate authority trusted"
}

start_wiremock_java() {
	echo "🚀 Starting WireMock as Java process..."

	# Stop any existing WireMock
	stop_wiremock_java

	# Check if JAR exists
	if [[ ! -f ${WIREMOCK_JAR} ]]; then
		echo "❌ WireMock JAR not found at: ${WIREMOCK_JAR}"
		exit 1
	fi

	# Convert MAPPINGS_DIR to absolute path
	local ABS_MAPPINGS_DIR="$(cd "${MAPPINGS_DIR}" && pwd)"

	# Start WireMock in background
	# Use sudo if HTTPS_PORT is privileged (< 1024)
	if [[ ${HTTPS_PORT} -lt 1024 ]]; then
		echo "ℹ️  Using sudo to bind to privileged port ${HTTPS_PORT}"
		sudo java -jar "${WIREMOCK_JAR}" \
			--port "${HTTP_PORT}" \
			--https-port "${HTTPS_PORT}" \
			--https-keystore "${WIREMOCK_KEYSTORE}" \
			--keystore-type PKCS12 \
			--root-dir "${ABS_MAPPINGS_DIR}" \
			--verbose 2>&1 | sudo tee "${WIREMOCK_LOG_FILE}" >/dev/null &
	else
		java -jar "${WIREMOCK_JAR}" \
			--port "${HTTP_PORT}" \
			--https-port "${HTTPS_PORT}" \
			--https-keystore "${WIREMOCK_KEYSTORE}" \
			--keystore-type PKCS12 \
			--root-dir "${ABS_MAPPINGS_DIR}" \
			--verbose \
			>"${WIREMOCK_LOG_FILE}" 2>&1 &
	fi

	echo $! >"${WIREMOCK_PID_FILE}"
	echo "✅ WireMock started with PID: $(cat "${WIREMOCK_PID_FILE}")"
}

stop_wiremock_java() {
	if [[ -f ${WIREMOCK_PID_FILE} ]]; then
		local pid=$(cat "${WIREMOCK_PID_FILE}")
		if kill -0 "${pid}" 2>/dev/null; then
			echo "🛑 Stopping WireMock (PID: ${pid})..."
			kill "${pid}" 2>/dev/null || sudo kill "${pid}" 2>/dev/null || true
			sleep 2
			kill -9 "${pid}" 2>/dev/null || sudo kill -9 "${pid}" 2>/dev/null || true
		fi
		rm -f "${WIREMOCK_PID_FILE}"
	fi
	# Also try to kill any remaining WireMock processes (may need sudo if started with sudo)
	pkill -f "wiremock" 2>/dev/null || true
	sudo pkill -f "wiremock" 2>/dev/null || true
}

wait_for_wiremock_java() {
	echo "⏳ Waiting for WireMock to start..."
	local MAX_RETRIES=30
	local RETRY_COUNT=0

	while [[ ${RETRY_COUNT} -lt ${MAX_RETRIES} ]]; do
		# Check HTTP admin endpoint
		# shellcheck disable=SC2312
		if curl -s -o /dev/null -w "%{http_code}" http://localhost:"${HTTP_PORT}"/__admin/mappings 2>/dev/null | grep -q "200"; then
			# Also verify HTTPS is working (skip certificate validation with -k)
			# shellcheck disable=SC2312
			if curl -k -s -o /dev/null -w "%{http_code}" https://localhost:"${HTTPS_PORT}"/__admin/mappings 2>/dev/null | grep -q "200"; then
				echo "✅ WireMock is ready! (HTTP: ${HTTP_PORT}, HTTPS: ${HTTPS_PORT})"
				return 0
			fi
		fi
		RETRY_COUNT=$((RETRY_COUNT + 1))
		echo "Waiting... (${RETRY_COUNT}/${MAX_RETRIES})"
		sleep 1
	done

	echo "❌ WireMock failed to start within ${MAX_RETRIES} seconds"
	echo "📋 WireMock logs:"
	cat "${WIREMOCK_LOG_FILE}" || true
	exit 1
}

show_wiremock_logs_java() {
	echo ""
	echo "📋 WireMock logs:"
	echo "════════════════════════════════════════════════════════════════"
	cat "${WIREMOCK_LOG_FILE}" 2>/dev/null || echo "❌ Could not retrieve logs"
	echo "════════════════════════════════════════════════════════════════"
	echo ""
}

mark_time() {
	# Records an epoch-milliseconds point on the diagnostic report's timeline
	local NAME="${1}"
	local NOW
	NOW="$(python3 -c 'import time; print(int(time.time() * 1000))' 2>/dev/null)" || NOW=""
	if [[ -n ${NOW} ]]; then
		DIAGNOSTIC_MARKS+=("--mark" "${NAME}=${NOW}")
	fi
}

write_diagnostic_report() {
	# Reads WireMock's request journal before teardown; never changes the run's exit status
	local STAGE="${1}"
	if [[ ${DIAGNOSTICS_WRITTEN} == true ]]; then
		return 0
	fi
	DIAGNOSTICS_WRITTEN=true
	local APP_OUTCOMES_FILE=""
	if [[ -n ${DEVICE_ID} ]]; then
		local APP_DATA_CONTAINER
		APP_DATA_CONTAINER=$(xcrun simctl get_app_container "${DEVICE_ID}" "${BUNDLE_ID}" data 2>/dev/null || true)
		if [[ -n ${APP_DATA_CONTAINER} ]]; then
			APP_OUTCOMES_FILE="${APP_DATA_CONTAINER}/tmp/integration-outcomes.log"
		fi
	fi
	python3 "${SCRIPT_DIR}/diagnostic_report.py" \
		--admin-url "http://localhost:${HTTP_PORT}" \
		--mappings-dir "${MAPPINGS_DIR}/mappings" \
		--out "${DIAGNOSTICS_DIR}/integration-diagnostics.json" \
		--stage "${STAGE}" \
		--device-name "${DEVICE_NAME}" \
		--device-id "${DEVICE_ID}" \
		--app-output "${APP_OUTCOMES_FILE}" \
		"${DIAGNOSTIC_MARKS[@]}" ||
		echo "⚠️  Could not write the diagnostic report"
}

verify_wiremock_results() {
	write_diagnostic_report verify

	echo ""
	echo "🔍 Verifying WireMock results..."
	echo ""

	local WIREMOCK_PORT=${HTTP_PORT}
	local FAILED=false

	# Count all requests
	local SERVED=$(curl -s http://localhost:"${WIREMOCK_PORT}"/__admin/requests)

	# An unreadable journal is not a run with no requests, so say which it is
	if ! printf '%s\n' "${SERVED}" | jq -e '.requests | type == "array"' >/dev/null 2>&1; then
		echo "❌ WireMock's request journal could not be read, so the run cannot be verified."
		show_wiremock_logs_java
		stop_wiremock_java
		exit 1
	fi
	local TOTAL=$(printf '%s\n' "${SERVED}" | jq '.requests | length')
	local UNMATCHED=$(curl -s http://localhost:"${WIREMOCK_PORT}"/__admin/requests/unmatched | jq '.requests | length')
	local MATCHED=$((TOTAL - UNMATCHED))

	echo "📊 WireMock summary:"
	echo "──────────────────────────────"
	echo "  Total requests:     ${TOTAL}"
	echo "  Matched requests:   ${MATCHED}"
	echo "  Unmatched requests: ${UNMATCHED}"
	echo "──────────────────────────────"
	echo ""

	if [[ ${TOTAL} -eq 0 ]]; then
		echo "❌ The application sent no requests."
		FAILED=true
	fi

	# Check for unmatched requests
	if [[ ${UNMATCHED} -gt 0 ]]; then
		echo "❌ Found requests that did not match any mappings:"
		curl -s http://localhost:"${WIREMOCK_PORT}"/__admin/requests/unmatched |
			jq -r '.requests[] | "  [\(.method)] \(.url)"'
		FAILED=true
	else
		echo "✅ All incoming requests matched their mappings."
	fi

	# A mapping no request matched is a request the application no longer sends.
	echo ""
	echo "🧩 Checking: were all mappings invoked..."

	local USED_IDS=$(printf '%s\n' "${SERVED}" | jq -r '.requests[] | select(.wasMatched) | .stubMapping.id')
	local UNUSED_FOUND=false
	for mapping_file in "${MAPPINGS_DIR}"/mappings/*.json; do
		if ! grep -qxF "$(jq -r '.id' "${mapping_file}")" <<<"${USED_IDS}"; then
			if [[ ${UNUSED_FOUND} == false ]]; then
				echo "❌ Some mappings were not invoked by the application:"
				UNUSED_FOUND=true
			fi
			echo "  $(basename "${mapping_file}")"
		fi
	done

	if [[ ${UNUSED_FOUND} == false ]]; then
		echo "✅ All recorded mappings were invoked by the application."
	else
		FAILED=true
	fi

	if [[ ${FAILED} == true ]]; then
		echo ""
		show_wiremock_logs_java
		stop_wiremock_java
		exit 1
	fi

	echo ""
	echo "🎉 Verification completed successfully!"
}

run_auto_screen_integration_tests() {
	local ADMIN_URL="http://localhost:${HTTP_PORT}"
	AUTO_SCREEN_STUBS_DIR="$(mktemp -d)"
	local OVERALL_STATUS=0
	local AUTO_SCREEN_DIAGNOSTICS_WRITTEN=false
	local SCENARIO_BASE_MARKS=()
	local MARK_IDX=0
	while [[ $((MARK_IDX + 1)) -lt ${#DIAGNOSTIC_MARKS[@]} ]]; do
		if [[ ${DIAGNOSTIC_MARKS[${MARK_IDX}]} == "--mark" && ${DIAGNOSTIC_MARKS[$((MARK_IDX + 1))]} == wiremock_ready=* ]]; then
			SCENARIO_BASE_MARKS+=("--mark" "${DIAGNOSTIC_MARKS[$((MARK_IDX + 1))]}")
		fi
		MARK_IDX=$((MARK_IDX + 2))
	done
	local SCENARIO_SPEC
	for SCENARIO_SPEC in "true:1" "false:2" "missing:3"; do
		local SCENARIO="${SCENARIO_SPEC%%:*}"
		local KEY_INDEX="${SCENARIO_SPEC##*:}"
		local SCENARIO_API_KEY
		SCENARIO_API_KEY="$(printf 'us1-%032x' "${KEY_INDEX}")"
		echo ""
		echo "🧪 Running AutoLogPageView integration scenario: ${SCENARIO}..."

		curl -sf --connect-timeout 5 --max-time 15 -X DELETE "${ADMIN_URL}/__admin/requests" >/dev/null

		local STUB_IDS=()
		local STUB_FILE
		python3 - "${MAPPINGS_DIR}" "${SCENARIO}" "${SCENARIO_API_KEY}" "${AUTO_SCREEN_STUBS_DIR}" <<'EOF'
import glob, hashlib, json, os, sys

mappings_root, scenario, api_key, out_dir = sys.argv[1:5]

def find_body_file(method, url_marker, default_name):
    for path in sorted(glob.glob(os.path.join(mappings_root, "mappings", "*.json"))):
        with open(path, "r", encoding="utf-8") as fh:
            mapping = json.load(fh)
        req = mapping.get("request", {})
        resp = mapping.get("response", {})
        url_spec = str(req.get("url") or req.get("urlPath") or req.get("urlPattern") or "")
        if req.get("method") == method and url_marker in url_spec and resp.get("bodyFileName"):
            return resp["bodyFileName"]
    return default_name

config_body_file = find_body_file("GET", "/config", "body-v4-us1-get-config-response.json")
identify_body_file = find_body_file("POST", "/v1/identify", "body-v1-identify-response.json")
with open(os.path.join(mappings_root, "__files", config_body_file), "r", encoding="utf-8") as fh:
    config = json.load(fh)
flags = config.setdefault("flags", {})
if scenario == "true":
    flags["AutoLogPageView"] = "True"
elif scenario == "false":
    flags["AutoLogPageView"] = "False"
else:
    flags.pop("AutoLogPageView", None)

config_body = json.dumps(config)
# MPNetworkCommunication.requestConfig ignores 200 config responses without an ETag header,
# so include one to ensure MPResponseConfig applies flags.AutoLogPageView.
config_etag = hashlib.sha256(config_body.encode("utf-8")).hexdigest()[:32]

stubs = {
    "config.json": {
        "priority": 1,
        "request": {"method": "GET", "urlPath": f"/v4/{api_key}/config"},
        "response": {
            "status": 200,
            "body": config_body,
            "headers": {
                "Content-Type": "application/json",
                "ETag": config_etag,
            },
        },
    },
    "identify.json": {
        "priority": 1,
        "request": {"method": "POST", "urlPath": "/v1/identify"},
        "response": {
            "status": 200,
            "bodyFileName": identify_body_file,
            "headers": {"Content-Type": "application/json; charset=utf-8"},
        },
    },
    "events.json": {
        "priority": 1,
        "request": {"method": "POST", "urlPath": f"/v2/{api_key}/events"},
        "response": {
            "status": 202,
            "body": "{}",
            "headers": {"Content-Type": "application/json"},
        },
    },
}
for name, stub in stubs.items():
    with open(os.path.join(out_dir, name), "w", encoding="utf-8") as fh:
        json.dump(stub, fh)
EOF

		local STUB_NAME
		for STUB_NAME in config.json identify.json events.json; do
			STUB_FILE="${AUTO_SCREEN_STUBS_DIR}/${STUB_NAME}"
			local STUB_ID
			STUB_ID="$(curl -sf --connect-timeout 5 --max-time 15 -X POST -H "Content-Type: application/json" --data-binary @"${STUB_FILE}" "${ADMIN_URL}/__admin/mappings" | jq -r '.id')"
			if [[ -z ${STUB_ID} || ${STUB_ID} == "null" ]]; then
				echo "❌ Failed to register WireMock stub ${STUB_NAME} for AutoLogPageView scenario ${SCENARIO}"
				for PREV_ID in "${STUB_IDS[@]}"; do
					curl -sf --connect-timeout 5 --max-time 15 -X DELETE "${ADMIN_URL}/__admin/mappings/${PREV_ID}" >/dev/null || true
				done
				exit 1
			fi
			STUB_IDS+=("${STUB_ID}")
		done

		# Uninstall if currently installed so cached config and manual-screen latch start clean.
		if xcrun simctl get_app_container "${DEVICE_ID}" "${BUNDLE_ID}" >/dev/null 2>&1; then
			xcrun simctl uninstall "${DEVICE_ID}" "${BUNDLE_ID}"
		fi
		install_application

		local SCENARIO_LAUNCH_MS
		SCENARIO_LAUNCH_MS="$(python3 -c 'import time; print(int(time.time() * 1000))' 2>/dev/null)" || SCENARIO_LAUNCH_MS=""
		local LAUNCH_OUTPUT
		LAUNCH_OUTPUT="$(
			SIMCTL_CHILD_MPARTICLE_INTEGRATION_MODE="auto_screen_check" \
				SIMCTL_CHILD_MPARTICLE_AUTO_SCREEN_SCENARIO="${SCENARIO}" \
				SIMCTL_CHILD_MPARTICLE_API_KEY="${SCENARIO_API_KEY}" \
				SIMCTL_CHILD_MPARTICLE_API_SECRET="fake-secret-for-integration-tests" \
				xcrun simctl launch "${DEVICE_ID}" "${BUNDLE_ID}"
		)"
		APP_PID="$(echo "${LAUNCH_OUTPUT}" | awk -F': ' '{print $2}')"
		if [[ -z ${APP_PID} ]]; then
			echo "❌ Failed to launch app for AutoLogPageView scenario ${SCENARIO}"
			if [[ ${AUTO_SCREEN_DIAGNOSTICS_WRITTEN} == false ]]; then
				rm -f "${DIAGNOSTICS_DIR}/integration-diagnostics.json"
				AUTO_SCREEN_DIAGNOSTICS_WRITTEN=true
			fi
			for PREV_ID in "${STUB_IDS[@]}"; do
				curl -sf --connect-timeout 5 --max-time 15 -X DELETE "${ADMIN_URL}/__admin/mappings/${PREV_ID}" >/dev/null || true
			done
			OVERALL_STATUS=1
			continue
		fi

		local WAIT_COUNT=0
		local MAX_SCENARIO_WAIT=90
		local TIMED_OUT=false
		while kill -0 "${APP_PID}" 2>/dev/null; do
			sleep 1
			WAIT_COUNT=$((WAIT_COUNT + 1))
			if [[ ${WAIT_COUNT} -ge ${MAX_SCENARIO_WAIT} ]]; then
				echo "❌ AutoLogPageView scenario ${SCENARIO} was still running after ${MAX_SCENARIO_WAIT}s"
				xcrun simctl terminate "${DEVICE_ID}" "${BUNDLE_ID}" >/dev/null 2>&1 || true
				TIMED_OUT=true
				break
			fi
		done
		local SCENARIO_WAIT_ENDED_MS
		SCENARIO_WAIT_ENDED_MS="$(python3 -c 'import time; print(int(time.time() * 1000))' 2>/dev/null)" || SCENARIO_WAIT_ENDED_MS=""

		local VERIFY_STATUS=0
		if [[ ${TIMED_OUT} == true ]]; then
			VERIFY_STATUS=1
		else
			python3 "${SCRIPT_DIR}/verify_auto_screen.py" \
				--admin-url "${ADMIN_URL}" \
				--scenario "${SCENARIO}" \
				--api-key "${SCENARIO_API_KEY}" || VERIFY_STATUS=$?
		fi

		if [[ ${VERIFY_STATUS} -ne 0 && ${AUTO_SCREEN_DIAGNOSTICS_WRITTEN} == false ]]; then
			rm -f "${DIAGNOSTICS_DIR}/integration-diagnostics.json"
			DIAGNOSTICS_WRITTEN=false
			DIAGNOSTIC_MARKS=()
			if [[ ${#SCENARIO_BASE_MARKS[@]} -gt 0 ]]; then
				DIAGNOSTIC_MARKS+=("${SCENARIO_BASE_MARKS[@]}")
			fi
			if [[ -n ${SCENARIO_LAUNCH_MS} ]]; then
				DIAGNOSTIC_MARKS+=("--mark" "app_launched=${SCENARIO_LAUNCH_MS}")
			fi
			if [[ -n ${SCENARIO_WAIT_ENDED_MS} ]]; then
				DIAGNOSTIC_MARKS+=("--mark" "app_wait_ended=${SCENARIO_WAIT_ENDED_MS}")
			fi
			write_diagnostic_report "auto-screen-${SCENARIO}"
			AUTO_SCREEN_DIAGNOSTICS_WRITTEN=true
		fi

		local STUB_ID
		for STUB_ID in "${STUB_IDS[@]}"; do
			curl -sf --connect-timeout 5 --max-time 15 -X DELETE "${ADMIN_URL}/__admin/mappings/${STUB_ID}" >/dev/null || true
		done

		if [[ ${VERIFY_STATUS} -ne 0 ]]; then
			echo "❌ AutoLogPageView scenario ${SCENARIO} failed verification"
			OVERALL_STATUS=1
		else
			echo "✅ AutoLogPageView scenario ${SCENARIO} passed"
		fi
	done
	rm -rf "${AUTO_SCREEN_STUBS_DIR}"
	AUTO_SCREEN_STUBS_DIR=""
	if [[ ${OVERALL_STATUS} -ne 0 ]]; then
		exit "${OVERALL_STATUS}"
	fi
}

# Cleanup function
cleanup() {
	unescape_mapping_bodies
	restore_sdk_version_placeholder
	stop_wiremock_java
	if [[ -n ${WIREMOCK_TLS_DIR} ]]; then
		rm -rf "${WIREMOCK_TLS_DIR}"
	fi
	if [[ -n ${AUTO_SCREEN_STUBS_DIR} ]]; then
		rm -rf "${AUTO_SCREEN_STUBS_DIR}"
	fi
}

# Error handler
error_handler() {
	local exit_code=$?
	echo ""
	echo "❌ Script failed with exit code: ${exit_code}"
	write_diagnostic_report error
	show_wiremock_logs_java
	unescape_mapping_bodies
	restore_sdk_version_placeholder
	stop_wiremock_java
	exit "${exit_code}"
}

# Trap to ensure cleanup on exit or error
trap cleanup EXIT INT TERM
trap error_handler ERR

# === Main execution flow ===
python3 -m unittest discover -s "${SCRIPT_DIR}" -p 'test_*.py' -v
build_application
find_app_path
reset_simulators
find_available_device
find_device
inject_sdk_version
escape_mapping_bodies
create_wiremock_certificate
start_wiremock_java
wait_for_wiremock_java
mark_time wiremock_ready
echo "📝 WireMock is running in verification mode"
echo "🔗 Admin UI: http://localhost:${HTTP_PORT}/__admin"
echo "🔗 HTTPS Endpoint: https://localhost:${HTTPS_PORT}"
echo ""
start_simulator
trust_wiremock_certificate
install_application
launch_application
mark_time app_launched
wait_for_app_completion
mark_time app_wait_ended
# A run cut short leaves its last recordings unused; report that cause instead
if kill -0 "${APP_PID}" 2>/dev/null; then
	echo "❌ The application was still running when the wait ended, so its run is incomplete."
	write_diagnostic_report app-incomplete
	show_wiremock_logs_java
	stop_wiremock_java
	exit 1
fi
verify_wiremock_results
run_auto_screen_integration_tests
unescape_mapping_bodies
restore_sdk_version_placeholder
stop_wiremock_java
