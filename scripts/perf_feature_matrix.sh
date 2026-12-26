#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONSTANTS_FILE="$ROOT_DIR/Packages/HamsterKit/Sources/Constants/HamsterConstants.swift"
RUNTIME_TARGET="${PERF_GATE_RUNTIME_TARGET:-simulator}"
SIM_DESTINATION="${PERF_GATE_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone Air,OS=latest}"
LOG_DIR="${PERF_FEATURE_LOG_DIR:-${TMPDIR:-/tmp}/hamster_perf_feature_matrix_$(date +%Y%m%d_%H%M%S)}"
RESULTS_TSV="$LOG_DIR/feature_metrics.tsv"
BASELINE_COPY="$LOG_DIR/HamsterConstants.baseline.swift"

usage() {
  cat <<'USAGE'
Usage: scripts/perf_feature_matrix.sh [--device|--simulator]

Modes:
  default        Run feature-impact matrix on the local iOS Simulator.
  --device      Run feature-impact matrix on a connected physical iOS device.
  --simulator   Run feature-impact matrix on the local iOS Simulator.

Device selection:
  PERF_GATE_DEVICE_DESTINATION='platform=iOS,id=<UDID>' scripts/perf_feature_matrix.sh --device
  PERF_GATE_DEVICE_ID=<UDID> scripts/perf_feature_matrix.sh --device

If no device destination is provided, the script attempts to detect the first connected
iPhone/iPad from `xcrun xctrace list devices`.
USAGE
}

for arg in "$@"; do
  case "$arg" in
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

mkdir -p "$LOG_DIR"
cp "$CONSTANTS_FILE" "$BASELINE_COPY"

restore_constants() {
  if [[ -f "$BASELINE_COPY" ]]; then
    cp "$BASELINE_COPY" "$CONSTANTS_FILE"
  fi
}

trap restore_constants EXIT

set_constant_true() {
  local constant="$1"
  if grep -Fq "public static let ${constant} = false" "$CONSTANTS_FILE"; then
    perl -0pi -e "s/public static let ${constant} = false/public static let ${constant} = true/g" "$CONSTANTS_FILE"
  elif grep -Fq "public static let ${constant} = true" "$CONSTANTS_FILE"; then
    :
  else
    printf '[WARN] constant not found: %s\n' "$constant"
  fi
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

extract_field() {
  local key="$1"
  local line="$2"
  sed -n "s/.* ${key}=\\([^ ]*\\).*/\\1/p" <<<"$line"
}

append_metrics() {
  local case_name="$1"
  local log_file="$2"
  while IFS= read -r line; do
    local metric source mean p95 p99 max
    source="$(awk '{print $1}' <<<"$line")"
    metric="$(awk '{print $2}' <<<"$line")"
    mean="$(extract_field "meanMs" "$line")"
    p95="$(extract_field "p95Ms" "$line")"
    p99="$(extract_field "p99Ms" "$line")"
    max="$(extract_field "maxMs" "$line")"
    [[ -n "$metric" && -n "$mean" ]] || continue
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$case_name" "$source" "$metric" "$mean" "$p95" "$p99" "$max" >> "$RESULTS_TSV"
  done < <(grep -E "PERF_(GATE|FEATURE) " "$log_file" || true)
}

run_case() {
  local case_name="$1"
  local constants_csv="$2"
  local destination="$3"
  local log_file="$LOG_DIR/${case_name}.log"

  restore_constants
  if [[ -n "$constants_csv" ]]; then
    IFS=',' read -r -a constants <<<"$constants_csv"
    for constant in "${constants[@]}"; do
      set_constant_true "$constant"
    done
  fi

  printf '\n== Feature Impact Case: %s ==\n' "$case_name"
  if [[ -n "$constants_csv" ]]; then
    printf 'enabled_constants=%s\n' "$constants_csv"
  else
    printf 'enabled_constants=<none>\n'
  fi
  printf 'target=%s\ndestination=%s\n' "$RUNTIME_TARGET" "$destination"

  set +e
  (
    cd "$ROOT_DIR/PerformanceGate"
    env HAMSTER_PERF_FEATURE_IMPACT=1 xcodebuild test \
      -scheme HamsterPerformanceGate \
      -destination "$destination" \
      -only-testing:HamsterPerformanceGateTests \
      -skip-testing:HamsterPerformanceGateTests/MainFlowConfigurationTests/testHeavyRuntimeFeaturesAreDisabledByDefault \
      > "$log_file" 2>&1
  )
  local status=$?
  set -e

  append_metrics "$case_name" "$log_file"
  grep -E "PERF_(GATE|FEATURE) " "$log_file" || true

  if [[ "$status" -eq 0 ]]; then
    printf '[PASS] case=%s log=%s\n' "$case_name" "$log_file"
  else
    printf '[FAIL] case=%s log=%s\n' "$case_name" "$log_file"
  fi
  return "$status"
}

printf 'case\tsource\tmetric\tmeanMs\tp95Ms\tp99Ms\tmaxMs\n' > "$RESULTS_TSV"

failures=0
if benchmark_destination="$(resolve_benchmark_destination)"; then
  run_case "baseline" "" "$benchmark_destination" || failures=$((failures + 1))
  run_case "fuzzy_key_candidates" "isFuzzyKeyCorrectionCandidatesEnabled" "$benchmark_destination" || failures=$((failures + 1))
  run_case "startup_collection_work" "isKeyboardStartupCollectionWorkEnabled" "$benchmark_destination" || failures=$((failures + 1))
  run_case "typing_correction_collection" "isTypingCorrectionCollectionEnabled,isTypingCorrectionCollectionEnabledByDefault" "$benchmark_destination" || failures=$((failures + 1))
else
  printf '[FAIL] No connected physical iOS device found. Connect and trust a device, or set PERF_GATE_DEVICE_ID / PERF_GATE_DEVICE_DESTINATION.\n'
  failures=$((failures + 1))
fi

restore_constants

printf '\n== Feature Impact Metrics TSV ==\n'
printf '%s\n' "$RESULTS_TSV"
cat "$RESULTS_TSV"

if [[ "$failures" -gt 0 ]]; then
  printf '\nFeature impact matrix failed: failures=%d log_dir=%s\n' "$failures" "$LOG_DIR"
  exit 1
fi

printf '\nFeature impact matrix passed: log_dir=%s\n' "$LOG_DIR"
