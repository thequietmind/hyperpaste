#!/usr/bin/env bash
#
# Verifies that a built HyperPaste.app cannot open network connections of its
# own: the app and every nested Mach-O executable must be validly signed, have
# com.apple.security.app-sandbox set to boolean true, and carry neither network
# entitlement, in every architecture slice. Entitlements are read from the code
# signatures, not from the source .entitlements file.
#
# Usage: Scripts/verify-no-network.sh path/to/HyperPaste.app

set -o errexit -o nounset -o pipefail

readonly SANDBOX_KEY='com.apple.security.app-sandbox'
readonly NETWORK_KEYS=(
	'com.apple.security.network.client'
	'com.apple.security.network.server'
)
readonly PLIST_BUDDY='/usr/libexec/PlistBuddy'

rejections=0

reject() {
	local path=$1 reason=$2
	echo "  FAIL: $path: $reason"
	rejections=$((rejections + 1))
}

is_macho_executable() {
	file -b "$1" | grep -q 'Mach-O.*executable'
}

# PlistBuddy -x prints the value as a standalone plist document; the value is
# boolean true only when the document body is exactly <true/>.
is_boolean_true() {
	local key=$1 entitlements=$2 value_plist
	value_plist=$("$PLIST_BUDDY" -x -c "Print :$key" "$entitlements" 2> /dev/null) || return 1
	[[ $(sed '1,/^<plist/d; /^<\/plist>/,$d' <<< "$value_plist" | tr -d '[:space:]') == '<true/>' ]]
}

# Signatures and entitlements are per architecture, so a universal binary is
# checked slice by slice.
check_code() {
	local path=$1 executable=$2
	local verify_errors="$work_dir/verify.err"

	echo
	echo "Checking $path"

	if ! codesign --verify --strict --all-architectures "$path" 2> "$verify_errors"; then
		reject "$path" "code signature is missing or invalid: $(tr '\n' ' ' < "$verify_errors")"
		return
	fi

	local architectures
	if ! architectures=$(lipo -archs "$executable" 2> "$verify_errors"); then
		reject "$path" "could not read architectures: $(tr '\n' ' ' < "$verify_errors")"
		return
	fi

	local architecture
	for architecture in $architectures; do
		check_entitlements "$path" "$architecture"
	done
}

# Prints the signed entitlements of one architecture of the code at $1 and
# rejects it unless it is sandboxed and has no network entitlements.
check_entitlements() {
	local path=$1 architecture=$2
	local label="$path [$architecture]"
	local entitlements="$work_dir/entitlements.plist"
	local extract_errors="$work_dir/extract.err"

	echo "  Architecture: $architecture"

	if ! codesign -d --arch "$architecture" --entitlements - --xml "$path" > "$entitlements" 2> "$extract_errors"; then
		reject "$label" "could not read signed entitlements: $(tr '\n' ' ' < "$extract_errors")"
		return
	fi

	if [[ ! -s $entitlements ]]; then
		echo '  Signed entitlements: none'
		reject "$label" "$SANDBOX_KEY is missing (no signed entitlements)"
		return
	fi

	echo '  Signed entitlements:'
	"$PLIST_BUDDY" -c 'Print' "$entitlements" | sed 's/^/    /'

	if ! "$PLIST_BUDDY" -c "Print :$SANDBOX_KEY" "$entitlements" &> /dev/null; then
		reject "$label" "$SANDBOX_KEY is missing"
	elif ! is_boolean_true "$SANDBOX_KEY" "$entitlements"; then
		reject "$label" "$SANDBOX_KEY is not boolean true"
	else
		echo "  ok: $SANDBOX_KEY is true"
	fi

	local key value
	for key in "${NETWORK_KEYS[@]}"; do
		if value=$("$PLIST_BUDDY" -c "Print :$key" "$entitlements" 2> /dev/null); then
			reject "$label" "$key is present (value: $value); network access must not be entitled at all"
		else
			echo "  ok: $key is absent"
		fi
	done
}

main() {
	if (($# != 1)); then
		echo "usage: $0 path/to/HyperPaste.app" >&2
		exit 2
	fi

	if [[ ! -d $1 ]]; then
		echo "FAIL: $1: no app bundle at this path" >&2
		exit 1
	fi

	local app
	app=$(cd "$1" && pwd -P)

	work_dir=$(mktemp -d)
	trap 'rm -rf "$work_dir"' EXIT

	local main_executable=''
	local executable_name
	if executable_name=$("$PLIST_BUDDY" -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist" 2> /dev/null); then
		main_executable="$app/Contents/MacOS/$executable_name"
	fi

	if [[ -f $main_executable ]]; then
		check_code "$app" "$main_executable"
	else
		reject "$app" "bundle has no main executable named by CFBundleExecutable"
	fi

	local nested_count=0 file
	while IFS= read -r -d '' file; do
		[[ $file == "$main_executable" ]] && continue
		is_macho_executable "$file" || continue
		nested_count=$((nested_count + 1))
		check_code "$file" "$file"
	done < <(find "$app" -type f -print0)

	echo
	echo "Nested executables checked: $nested_count"

	if ((rejections > 0)); then
		echo "REJECTED: $rejections problem(s) found in $app"
		exit 1
	fi

	echo "PASSED: $app is sandboxed and has no network entitlements"
}

main "$@"
