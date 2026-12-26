#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
package_dir="$repo_root/Packages/HamsterKeyboardKit"
destination="${HAMSTER_KEYBOARD_KIT_TEST_DESTINATION:-platform=iOS Simulator,name=iPhone Air,OS=latest}"
derived_data="${HAMSTER_KEYBOARD_KIT_TEST_DERIVED_DATA:-/private/tmp/HamsterKeyboardKitPackageTestDerivedData}"

# Mirror the app target's Rime/glog ABI aliases for standalone package test links.
rime_linker_alias_flags=(
  -Xlinker -alias
  -Xlinker __ZN6google10LogMessageC1EPKciNS_11LogSeverityE
  -Xlinker __ZN6google10LogMessageC1EPKcii
  -Xlinker -alias
  -Xlinker __ZN6google10LogMessageC2EPKciNS_11LogSeverityE
  -Xlinker __ZN6google10LogMessageC2EPKcii
  -Xlinker -alias
  -Xlinker __ZN6google15LogMessageFatalC1EPKciRKNS_7logging8internal13CheckOpStringE
  -Xlinker __ZN6google15LogMessageFatalC1EPKciRKNS_13CheckOpStringE
  -Xlinker -alias
  -Xlinker __ZN6google15LogMessageFatalC2EPKciRKNS_7logging8internal13CheckOpStringE
  -Xlinker __ZN6google15LogMessageFatalC2EPKciRKNS_13CheckOpStringE
  -Xlinker -alias
  -Xlinker __ZN6google26GetExistingTempDirectoriesERNSt3__16vectorINS0_12basic_stringIcNS0_11char_traitsIcEENS0_9allocatorIcEEEENS5_IS7_EEEE
  -Xlinker __ZN6google26GetExistingTempDirectoriesEPNSt3__16vectorINS0_12basic_stringIcNS0_11char_traitsIcEENS0_9allocatorIcEEEENS5_IS7_EEEE
  -Xlinker -alias
  -Xlinker __ZN6google7logging8internal21CheckOpMessageBuilderC1EPKc
  -Xlinker __ZN6google4base21CheckOpMessageBuilderC1EPKc
  -Xlinker -alias
  -Xlinker __ZN6google7logging8internal21CheckOpMessageBuilderC2EPKc
  -Xlinker __ZN6google4base21CheckOpMessageBuilderC2EPKc
  -Xlinker -alias
  -Xlinker __ZN6google7logging8internal21CheckOpMessageBuilderD1Ev
  -Xlinker __ZN6google4base21CheckOpMessageBuilderD1Ev
  -Xlinker -alias
  -Xlinker __ZN6google7logging8internal21CheckOpMessageBuilderD2Ev
  -Xlinker __ZN6google4base21CheckOpMessageBuilderD2Ev
  -Xlinker -alias
  -Xlinker __ZN6google7logging8internal21CheckOpMessageBuilder7ForVar2Ev
  -Xlinker __ZN6google4base21CheckOpMessageBuilder7ForVar2Ev
  -Xlinker -alias
  -Xlinker __ZN6google7logging8internal21CheckOpMessageBuilder9NewStringEv
  -Xlinker __ZN6google4base21CheckOpMessageBuilder9NewStringEv
)

cd "$package_dir"

exec xcodebuild test \
  -scheme HamsterKeyboardKit \
  -destination "$destination" \
  -derivedDataPath "$derived_data" \
  "OTHER_LDFLAGS=${rime_linker_alias_flags[*]}" \
  "$@"
