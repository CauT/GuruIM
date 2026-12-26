# RIME Diagnostic Storage And Lua Repair

## Incident

On 2026-11-01, the connected Guru keyboard container held about 12.96 GB
of native RIME logs dating back to September. The app's debug switch was off.
The latest three-day sample contained about 5.46 million INFO lines and 18,870
deduplicated Lua component creation failures. Raw user data is retained only
outside Git, under ignored `.tmp`; never commit it.

## Storage Contract

- Debug logging defaults off. The existing setting controls app and native
  RIME diagnostics. It is checked again before queued writes execute.
- Native INFO dictionary traces are suppressed. WARN/ERROR go through one
  glog sink to `LogService`, not glog's severity files or stderr. Fatal errors
  may still reach stderr as part of the system crash path.
- `IRimeTraits` forwards `minLogLevel`, `logDir`, and the module list.
- `debug_log.txt` has a 256 KiB byte limit, 500-line limit, and three-day
  retention. Messages are capped at about 4 KiB; at most 64 writes are queued.
  Under diagnostic floods, additional pending messages are dropped rather than
  blocking input or growing memory indefinitely. This is not an audit log.
- Expired records are pruned on service initialization and subsequent writes;
  reads exclude expired records. No timer or per-key directory scan is added.
- Writes are atomic and file handles are closed within each operation. The
  host and keyboard share the bounded diagnostic file; concurrent writes can
  be best-effort rather than transactionally lossless. Do not add suspension-
  unsafe long-lived cross-process file locks to make debug logs lossless.
- Clear invalidates queued writes in the current process and clears the shared
  file. The debug viewer refreshes from completion, not a fixed delay.

## Legacy Migration

The host cannot access the keyboard's private `tmp`. Each process schedules a
utility-queue cleanup once at its first RIME setup. Only the known
`rime.Hamster.<severity>` links and dated
`rime.Hamster.localhost.mobile.log.<severity>.<timestamp>.<pid>` files are removed.
Do not recurse, follow symlinks, clear all of `tmp`, or touch dictionaries,
configuration, collection JSONL, or correction CSVs. A completion marker is
written only after successful enumeration and deletion; partial cleanup retries
on the next process launch.

## Clean Checkout

Run `make verify` from the repository root. The 12 XCFrameworks (arm64
device and simulator) and both schema ZIPs are Git files, not release
downloads. SwiftPM still resolves separate package dependencies. The main
librime archives lack Mach-O platform tags; validate changes by linking the
app for both destinations, not just by reading the XCFramework metadata.
Both glog and LevelDB slices declare minimum OS 26.1, newer than the app's
15.0 deployment target. A successful link does not verify older OS support.

When refreshing the bundled defaults, run these commands from the root:

```bash
(cd Resources/SharedSupport && zip -X SharedSupport.zip hamster.yaml custom_phrase.txt && zip -X rime-ice.zip custom_phrase.txt)
awk '{print $2}' scripts/build_inputs.sha256 | xargs shasum -a 256 > scripts/build_inputs.sha256.new
mv scripts/build_inputs.sha256.new scripts/build_inputs.sha256
make verify
```

Review changed hashes before committing. For a new library, add only its
Info.plist and two static archives to the manifest and Git, not local build
directories. Update the required frameworks in MainFlowConfigurationTests.

## Lua Repair

The local librime 1.8.5 archives lacked a Lua module. Suppressing their errors
does not restore Lua-based input features. `librimeLua.xcframework` adds the
plugin without replacing the existing RIME, glog or other dependency archives.
A strong linker reference retains module registration. Default traits load
`default`, `levers`, and `lua`; RIME manages unloading/reloading normally.

Build inputs:

| Input | Pin |
| --- | --- |
| RIME headers | `08dd95f5d9282346f0d4a3e8fc6b20811dc3d063` (1.8.5) |
| librime-lua | `68f9c364a2d25a04c7d4794981d7c796b05ab627` |
| Lua | 5.4.8, SHA256 `4f18ddae154e793e46eeab727c59ef1c0c0c2b744e7b94219710d76f530629ae` |
| OpenCC headers | `c3caa5f0221aeaf6ace45b37a608a236272a796c` |
| Boost headers | 1.90.0, matching the installed dependency set |
| glog ABI headers | `53d58e4531c7c90f71ddab503d915e027432447a` |

Run `scripts/build_rime_lua.sh` to build a missing artifact, or set
`RIME_LUA_OUTPUT` to a new staging path to rebuild without overwriting it.
The script verifies source archive hashes and builds actual arm64 iOS and
arm64 iOS Simulator objects (Mach-O platform 2 and 7 respectively), minimum
iOS 15. It requires Xcode, CMake, and Boost 1.90 headers; `BOOST_INCLUDE_DIR`
can specify their location. It does not download or replace the main engine.

Compatibility changes are explicit in the script: use librime 1.8's
`boost::optional` ABI; defer the newer filesystem-path specialization until
instantiation; retain the shipped RIME's 32-bit Darts unit; define Lua's
`LUA_USE_IOS` (no shell execution or dynamically loaded Lua C libraries).
Third-party license notices are bundled via RimeKit resources.

## Regression Tests

- `DiagnosticLogTests` (performance gate): off by default, clear/re-enable,
  bounded oversized messages/files, retention, and selective symlink-safe cleanup.
- `testDisabledDiagnosticLoggingStaysUnderBudget`: measured CPU-time p95 <=
  0.08 ms and p99 <= 0.20 ms; no device required.
- `RimeLoggingTests` (keyboard package): real native error generation, switch
  off/on/off, one stored copy, and no standalone glog file in its target directory.
- `RimeLuaIntegrationTests` (keyboard package): actual Lua processor, translator
  and filter produce a candidate through three engine shutdown/restart cycles.
  Its 300-key CPU-time probe enforces p95 <= 5 ms and p99 <= 10 ms for this
  small fixture; it is not a latency claim for arbitrary user Lua scripts.

Required commands:

```bash
bash scripts/test_hamster_keyboard_kit.sh
scripts/perf_gate.sh
```

Verified results for this repair (iPhone Air simulator, CPU-time clock):

| Probe | p95 ms | p99 ms | Result |
| --- | ---: | ---: | --- |
| Disabled diagnostic log | 0.0026 | 0.0095 | Within 0.08 / 0.20 budgets |
| T9 prefix | 0.0908 | 0.1290 | Within 0.25 / 0.80 budgets |
| Correction disabled save | 0.0007 | 0.0007 | Within 0.08 / 0.20 budgets |
| Lua fixture input, 300 keys | 0.159458 | 0.175042 | Within 5 / 10 budgets |

The full keyboard suite passed 60 tests. The full gate passed 26 tests plus
the generic iOS app build. Its two advisory warnings concern the existing
fuzzy-candidate guard scan and keyboard timers; no heavy feature flags changed.
Compared with the accepted T9 baseline (0.0566 / 0.0704 ms), this last run was
about 60% / 83% higher, while an earlier repair run measured 0.0568 / 0.0783 ms.
Record the variation rather than claiming a demonstrated zero-delta result or
assigning causality without a controlled comparison. Existing budgets were not
relaxed. Correction save differs by +0.0003 / +0.0002 ms from its baseline.

Lua artifact SHA256:

- iOS: `05f9ad7b77d496e0b606fcced847b4895ae4e155b6b1bc25e50c4bf45f66263b`
- Simulator: `d29905a642e87e5ac6a5e7bd1e89937db92005ce7404cab13da4c509f2971c2e`

Do not claim these tests diagnose the separate `0xdead10cc` reports. Those
indicate suspension with a held file/database lock, but the owning file has
not been established. A successful simulator test or generic device build is
also not evidence of installing or running the new app on the user's iPhone.
