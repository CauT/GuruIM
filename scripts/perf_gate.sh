#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE="full"
RUNTIME_TARGET="${PERF_GATE_RUNTIME_TARGET:-simulator}"
BUILD_LOG="${TMPDIR:-/tmp}/hamster_perf_gate_build.log"
BENCHMARK_LOG="${TMPDIR:-/tmp}/hamster_perf_gate_benchmark.log"
SIM_DESTINATION="${PERF_GATE_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone Air,OS=latest}"

usage() {
  cat <<'USAGE'
Usage: scripts/perf_gate.sh [--fast] [--device|--simulator]

Modes:
  default        Run local iOS Simulator runtime benchmarks and Debug generic iOS build.
  --fast        Run runtime benchmarks but skip the final app build.
  --device      Run runtime benchmarks on a connected physical iOS device.
  --simulator   Run runtime benchmarks on the local iOS Simulator. This is the default.

Device selection:
  PERF_GATE_DEVICE_DESTINATION='platform=iOS,id=<UDID>' scripts/perf_gate.sh --device
  PERF_GATE_DEVICE_ID=<UDID> scripts/perf_gate.sh --device

If no device destination is provided, the script attempts to detect the first connected
iPhone/iPad from `xcrun xctrace list devices`.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --fast|fast)
      MODE="fast"
      ;;
    --device|device)
      RUNTIME_TARGET="device"
      ;;
    --simulator|simulator)
      RUNTIME_TARGET="simulator"
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\n\n' "$arg" >&2
      usage >&2
      exit 2
      ;;
  esac
done

failures=0
warnings=0

fail() {
  printf '[FAIL] %s\n' "$1"
  failures=$((failures + 1))
}

warn() {
  printf '[WARN] %s\n' "$1"
  warnings=$((warnings + 1))
}

pass() {
  printf '[PASS] %s\n' "$1"
}

detect_connected_ios_device_id() {
  xcrun xctrace list devices 2>/dev/null \
    | awk '
      /^== Devices ==/ { in_devices = 1; next }
      /^==/ { in_devices = 0 }
      in_devices { print }
    ' \
    | grep -E '\([0-9]+(\.[0-9]+)*\) \([0-9A-Fa-f-]+\)$' \
    | sed -E 's/.*\(([0-9A-Fa-f-]+)\)$/\1/' \
    | head -n 1
}

resolve_benchmark_destination() {
  if [[ "$RUNTIME_TARGET" == "device" ]]; then
    if [[ -n "${PERF_GATE_DEVICE_DESTINATION:-}" ]]; then
      printf '%s\n' "$PERF_GATE_DEVICE_DESTINATION"
      return 0
    fi
    if [[ -n "${PERF_GATE_DEVICE_ID:-}" ]]; then
      printf 'platform=iOS,id=%s\n' "$PERF_GATE_DEVICE_ID"
      return 0
    fi

    local device_id
    device_id="$(detect_connected_ios_device_id || true)"
    if [[ -z "$device_id" ]]; then
      return 1
    fi
    printf 'platform=iOS,id=%s\n' "$device_id"
    return 0
  fi

  printf '%s\n' "$SIM_DESTINATION"
}

require_text() {
  local file="$1"
  local needle="$2"
  local message="$3"
  if grep -Fq "$needle" "$ROOT_DIR/$file"; then
    pass "$message"
  else
    fail "$message"
  fi
}

warn_unless_text() {
  local file="$1"
  local needle="$2"
  local message="$3"
  if grep -Fq "$needle" "$ROOT_DIR/$file"; then
    pass "$message"
  else
    warn "$message"
  fi
}

assert_no_match() {
  local pattern="$1"
  local message="$2"
  shift 2
  local matches
  matches="$(cd "$ROOT_DIR" && rg -n "$pattern" "$@" || true)"
  if [[ -z "$matches" ]]; then
    pass "$message"
  else
    fail "$message"$'\n'"$matches"
  fi
}

warn_on_match() {
  local pattern="$1"
  local message="$2"
  shift 2
  local matches
  matches="$(cd "$ROOT_DIR" && rg -n "$pattern" "$@" || true)"
  if [[ -z "$matches" ]]; then
    pass "$message"
  else
    warn "$message"$'\n'"$matches"
  fi
}

printf '== Hamster Performance Regression Gate ==\n'
printf 'repo=%s\nmode=%s\nruntime_target=%s\n\n' "$ROOT_DIR" "$MODE" "$RUNTIME_TARGET"

printf '== Build Inputs ==\n'
bash "$ROOT_DIR/scripts/verify_build_inputs.sh"

printf '== Static Risk Scan ==\n'
printf 'Static scan is advisory; runtime performance benchmarks are the blocking gate.\n'

if [[ "${PERF_GATE_ALLOW_HEAVY_FEATURES:-0}" != "1" ]]; then
  warn_unless_text "Packages/HamsterKit/Sources/Constants/HamsterConstants.swift" \
    "public static let isFuzzyKeyCorrectionCandidatesEnabled = false" \
    "Fuzzy-key extra candidate query is disabled by default"
  warn_unless_text "Packages/HamsterKit/Sources/Constants/HamsterConstants.swift" \
    "public static let isKeyboardStartupCollectionWorkEnabled = false" \
    "Keyboard startup collection work is disabled by default"
  warn_unless_text "Packages/HamsterKit/Sources/Constants/HamsterConstants.swift" \
    "public static let isTypingCorrectionCollectionEnabledByDefault = false" \
    "Typing correction CSV collection is disabled by default"
else
  warn "PERF_GATE_ALLOW_HEAVY_FEATURES=1: heavy runtime feature gates are allowed for this run"
fi

warn_unless_text "Packages/HamsterKeyboardKit/Sources/RimeContext/RimeContext.swift" \
  "guard HamsterConstants.isFuzzyKeyCorrectionCandidatesEnabled else { return result }" \
  "RIME candidate refresh has a hard fuzzy-candidate guard"
warn_unless_text "Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController.swift" \
  "guard HamsterConstants.isKeyboardStartupCollectionWorkEnabled else { return }" \
  "Deferred keyboard startup work has a hard guard"
warn_unless_text "Packages/HamsterKit/Sources/Services/TypingCorrectionService.swift" \
  "guard HamsterConstants.isTypingCorrectionCollectionEnabled else { return }" \
  "Typing correction write path has a hard guard"
warn_on_match "Whisper|whisper|SwiftWhisper|ggml" \
  "Whisper runtime, settings, dependency, and model references are absent" \
  "Hamster" "Packages/HamsterKit/Sources" "Packages/HamsteriOS/Sources" \
  "Packages/HamsteriOS/Package.swift" "Packages/HamsterKeyboardKit/Sources"

candidate_callers="$(cd "$ROOT_DIR" && rg -n "candidateLists\\(" Packages/HamsterKeyboardKit/Sources || true)"
if [[ -z "$candidate_callers" ]]; then
  pass "Keyboard package does not call temporary RIME candidate batch query"
elif [[ "$candidate_callers" == *"FuzzyKeyCandidateProvider.swift"* ]] && ! grep -v "FuzzyKeyCandidateProvider.swift" <<<"$candidate_callers" >/dev/null; then
  pass "Temporary RIME candidate batch query is isolated to FuzzyKeyCandidateProvider"
else
  warn "Temporary RIME candidate batch query leaked outside FuzzyKeyCandidateProvider"$'\n'"$candidate_callers"
fi

timer_matches="$(cd "$ROOT_DIR" && rg -n "Timer\\.scheduledTimer" Packages/HamsterKeyboardKit/Sources || true)"
if [[ -n "$timer_matches" ]]; then
  warn "Keyboard extension contains timers; confirm they remain guarded or gesture-only"$'\n'"$timer_matches"
fi

if [[ "${PERF_GATE_SKIP_BENCHMARKS:-0}" == "1" ]]; then
  warn "Skipping runtime performance benchmarks because PERF_GATE_SKIP_BENCHMARKS=1 was used"
else
  printf '\n== Runtime Performance Benchmarks ==\n'
  if benchmark_destination="$(resolve_benchmark_destination)"; then
    printf 'target=%s\ndestination=%s\n' "$RUNTIME_TARGET" "$benchmark_destination"
    rm -f "$BENCHMARK_LOG"
    if (
      cd "$ROOT_DIR/PerformanceGate"
      set -o pipefail
      xcodebuild test \
        -scheme HamsterPerformanceGate \
        -destination "$benchmark_destination" \
        -only-testing:HamsterPerformanceGateTests \
        | tee "$BENCHMARK_LOG"
    ); then
      if [[ "$RUNTIME_TARGET" == "device" ]]; then
        pass "physical iOS device performance benchmarks passed"
      else
        pass "local iOS Simulator performance benchmarks passed"
      fi
      if grep -F "PERF_GATE " "$BENCHMARK_LOG" >/dev/null 2>&1; then
        grep -F "PERF_GATE " "$BENCHMARK_LOG"
      else
        warn "Performance benchmark log did not contain PERF_GATE metric lines"
      fi
    else
      fail "$RUNTIME_TARGET performance benchmarks failed; log=$BENCHMARK_LOG"
    fi
  else
    fail "No connected physical iOS device found. Connect and trust a device, or set PERF_GATE_DEVICE_ID / PERF_GATE_DEVICE_DESTINATION."
  fi
fi

if [[ "$MODE" == "fast" || "${PERF_GATE_SKIP_BUILD:-0}" == "1" ]]; then
  warn "Skipping xcodebuild because fast mode or PERF_GATE_SKIP_BUILD=1 was used"
else
  printf '\n== Build Check ==\n'
  if (
    cd "$ROOT_DIR"
    set -o pipefail
    xcodebuild -project Hamster.xcodeproj -scheme Hamster -configuration Debug -destination 'generic/platform=iOS' build | tee "$BUILD_LOG"
  ); then
    pass "xcodebuild Debug generic iOS build succeeded"
  else
    fail "xcodebuild Debug generic iOS build failed; log=$BUILD_LOG"
  fi
fi

printf '\n== Gate Summary ==\n'
printf 'failures=%d warnings=%d\n' "$failures" "$warnings"
if (( failures > 0 )); then
  printf 'Performance regression gate failed.\n'
  exit 1
fi
printf 'Performance regression gate passed.\n'
