#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project_dir="$repo_dir/fishing-flow"
godot_bin="${1:-${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}}"

step_output=""

run_step() {
	local label="$1"
	local status
	shift

	set +e
	step_output="$("$@" 2>&1)"
	status=$?
	set -e

	printf '%s\n' "$step_output"
	printf 'check_project: %s exit=%s\n' "$label" "$status"

	if [[ "$status" -ne 0 ]]; then
		printf 'check_project: %s failed with a non-zero exit\n' "$label" >&2
		return 1
	fi

	if grep -Eiq 'ERROR:|SCRIPT ERROR|Parse Error|Failed to (load|open).*(resource|script)|Could not (load|open|resolve).*(resource|script)|Cannot (load|open).*(resource|script)|bootstrap.*(error|fail)|resource.*(error|fail|missing|not found)' <<<"$step_output"; then
		printf 'check_project: %s emitted error output\n' "$label" >&2
		return 1
	fi

	if grep -q 'Scan thread aborted' <<<"$step_output"; then
		printf 'check_project: %s reported allowed warning: Scan thread aborted\n' "$label"
	fi
}

run_step "version" "$godot_bin" --version
if ! grep -Eq '^4\.7([.-]|$)' <<<"$step_output"; then
	printf 'check_project: expected Godot 4.7.x\n' >&2
	exit 1
fi

run_step "import" "$godot_bin" --headless --import --path "$project_dir"
run_step "editor" "$godot_bin" --headless --editor --path "$project_dir" --quit-after 1
run_step "gut" "$godot_bin" --headless -d -s --path "$project_dir" "$project_dir/addons/gut/gut_cmdln.gd" -gexit

gut_plain_output="$(sed $'s/\033\\[[0-9;]*m//g' <<<"$step_output")"
gut_tests="$(sed -nE 's/^[[:space:]]*Tests[[:space:]]+([0-9]+)[[:space:]]*$/\1/p' <<<"$gut_plain_output" | tail -n 1)"
gut_passing="$(sed -nE 's/^[[:space:]]*Passing Tests[[:space:]]+([0-9]+)[[:space:]]*$/\1/p' <<<"$gut_plain_output" | tail -n 1)"

if [[ -z "$gut_tests" || -z "$gut_passing" ]] || ! grep -Fq 'All tests passed!' <<<"$gut_plain_output"; then
	printf 'check_project: GUT output lacks an explicit successful test summary\n' >&2
	exit 1
fi

if [[ "$gut_tests" -eq 0 || "$gut_passing" -ne "$gut_tests" ]]; then
	printf 'check_project: GUT did not report a non-zero all-passing test run\n' >&2
	exit 1
fi

printf 'check_project: validated %s/%s passing tests\n' "$gut_passing" "$gut_tests"
