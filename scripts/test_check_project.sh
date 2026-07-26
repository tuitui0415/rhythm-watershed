#!/usr/bin/env bash
set -uo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
check_script="$repo_dir/scripts/check_project.sh"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/check-project-test.XXXXXX")"
fake_godot="$0"
failures=0

run_fake_godot() {
	local scenario="${FAKE_GODOT_SCENARIO:?}"

	if [[ " ${*} " == *" --version "* ]]; then
		if [[ "$scenario" == "wrong-version" ]]; then
			printf '%s\n' '4.6.stable.fake'
		else
			printf '%s\n' '4.7.stable.fake'
		fi
		return 0
	fi

	if [[ "$scenario" == "error-output" && " ${*} " == *" --editor "* ]]; then
		printf '%s\n' 'ERROR: Failed to load resource: res://broken.gd'
		return 0
	fi

	if [[ "$scenario" == "valid" && " ${*} " == *" --editor "* ]]; then
		printf '%s\n' 'WARNING: Scan thread aborted...'
		return 0
	fi

	if [[ "${*}" == *"gut_cmdln.gd"* ]]; then
		printf '%s\n' 'GUT version:  9.7.1'
		if [[ "$scenario" == "no-tests" ]]; then
			printf '%s\n' 'Tests                 0' 'Passing Tests         0' 'Asserts               0' '---- All tests passed! ----'
		elif [[ "$scenario" == "valid-ansi" ]]; then
			printf '\033[1m%s\033[0m\n' '2/2 passed.'
			printf '%s\n' 'Tests                 2' 'Passing Tests         2' 'Asserts               5'
			printf '\033[32m%s\033[0m\n' '---- All tests passed! ----'
		elif [[ "$scenario" == "multi-script" ]]; then
			printf '%s\n' '1/1 passed.' '2/2 passed.' 'Tests                 3' 'Passing Tests         3' 'Asserts               5' '---- All tests passed! ----'
		elif [[ "$scenario" == "suite-mismatch" ]]; then
			printf '%s\n' '1/1 passed.' '2/2 passed.' 'Tests                 3' 'Passing Tests         2' 'Asserts               5' '---- All tests passed! ----'
		else
			printf '%s\n' '2/2 passed.' 'Tests                 2' 'Passing Tests         2' 'Asserts               5' '---- All tests passed! ----'
		fi
		return 0
	fi

	printf '%s\n' 'Godot Engine v4.7.stable.fake'
}

if [[ "${FAKE_GODOT_MODE:-0}" == "1" ]]; then
	run_fake_godot "$@"
	exit $?
fi

cleanup() {
	rm -rf "$test_dir"
}
trap cleanup EXIT

run_case() {
	local name="$1"
	local scenario="$2"
	local expected_status="$3"
	local expected_diagnostic="${4:-}"
	local log="$test_dir/$name.log"
	local actual_status

	if FAKE_GODOT_MODE=1 FAKE_GODOT_SCENARIO="$scenario" "$check_script" "$fake_godot" >"$log" 2>&1; then
		actual_status=0
	else
		actual_status=$?
	fi

	if [[ "$actual_status" -eq "$expected_status" ]] && { [[ -z "$expected_diagnostic" ]] || grep -Fq "$expected_diagnostic" "$log"; }; then
		printf 'PASS: %s (exit %s)\n' "$name" "$actual_status"
	else
		printf 'FAIL: %s expected exit %s, got %s\n' "$name" "$expected_status" "$actual_status"
		if [[ -n "$expected_diagnostic" ]]; then
			printf '  expected diagnostic: %s\n' "$expected_diagnostic"
		fi
		sed 's/^/  | /' "$log"
		failures=$((failures + 1))
	fi
}

run_case "exit-zero-no-tests-is-rejected" "no-tests" 1
run_case "exit-zero-error-with-valid-suite-is-rejected" "error-output" 1 "emitted error output"
run_case "non-4.7-version-is-rejected" "wrong-version" 1
run_case "single-script-valid-runner-is-accepted" "valid" 0
run_case "ansi-colored-valid-runner-is-accepted" "valid-ansi" 0
run_case "multi-script-all-green-runner-is-accepted" "multi-script" 0
run_case "suite-total-mismatch-is-rejected" "suite-mismatch" 1

if [[ "$failures" -ne 0 ]]; then
	printf 'FAILED: %s case(s)\n' "$failures"
	exit 1
fi

printf '%s\n' 'PASSED: 7 cases'
