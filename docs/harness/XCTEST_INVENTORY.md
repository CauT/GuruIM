# XCTest Inventory

This file is the long-term project memory for Hamster-owned XCTest coverage.
It intentionally excludes third-party tests under `.build/checkouts`.

Counts reflect the current source tree; package tests are separate from the default gate.

## Scope

| Area | Test Count | Files |
| --- | ---: | --- |
| Performance gate | 28 | `PerformanceGate/Tests/HamsterPerformanceGateTests/*.swift` |
| RimeKit | 1 | `Packages/RimeKit/Tests/RimeKitTests/RimeKitTests.swift` |
| HamsteriOS | 2 | `Packages/HamsteriOS/Tests/CloudKit/CloudKitHelperTest.swift` |
| HamsterKit | 45 | `Packages/HamsterKit/Tests/**/*.swift` |
| HamsterKeyboardKit | 60 | `Packages/HamsterKeyboardKit/Tests/**/*.swift` |
| HamsterUIKit | 1 | `Packages/HamsterUIKit/Tests/HamsterUIKitTests/HamsterUIKitTests.swift` |
| HamsterFileServer | 1 | `Packages/HamsterFileServer/Tests/HamsterFileServerTests/HamsterFileServerTests.swift` |
| Total | 138 | Hamster-owned XCTest only |

## Origin

| Origin | Tests | Evidence |
| --- | ---: | --- |
| Added in the 2026-05-10 simulator/main-flow harness work | 9 | `MainFlowConfigurationTests.swift` was added during harness work, with later GURU deletion coverage folded into the same gate. |
| Added in the 2026-06-14 keyboard geometry alignment work | 2 | `KeyboardGeometryConfigurationTests.swift` protects the bundled toolbar height and fallback values. |
| Added in the 2026-06-14 voice-input removal work | 3 | `WhisperRemovalConfigurationTests.swift` prevents the deleted dependency, runtime, models, UI/action entry points, and host capabilities from returning. |
| Added in the 2026-05-16 English suggestion settings work | 4 | `EnglishSuggestionPolicyTests.swift` covers Chinese-keyboard English suggestion policy and setting persistence. |
| Added in the 2026-05-16 backspace swipe deletion work | 4 | `BackspaceSwipeDeletionPolicyTests.swift` covers alphabetic-run deletion for delete-key swipe-up behavior. |
| Existing performance-gate tests from repo history | 4 | Remaining tests in `FeatureImpactPerformanceTests.swift` and `KeyboardHotPathPerformanceTests.swift` were added in `1944fbb` on 2026-05-04. |
| Additional keyboard tests | 34 | Expanded autocomplete, deletion, toolbar, layout, touch, calculator, native logging and Lua coverage. |
| Storage and logging tests | 10 | Seven diagnostic storage tests, the disabled logging benchmark and two record-file tests. |
| Existing project/package tests | 68 | RimeKit, HamsteriOS, HamsterKit, HamsterKeyboardKit, HamsterUIKit, and HamsterFileServer package tests were already present in repo history. Most were added by 2023 project commits; SmartFreq tests were added in 2026 SmartFreq work. |

Do not describe all tests as newly developed by the current agent. Describe
only the specific tests added or changed in the current task.

## Default Gate Tests

These are run by `scripts/perf_gate.sh` and protect the keyboard from silent
performance, build, and configuration regressions.

| File | Tests | Purpose |
| --- | ---: | --- |
| `FeatureImpactPerformanceTests.swift` | 2 | Measures optional feature cost when a heavy feature gate is enabled. |
| `KeyboardGeometryConfigurationTests.swift` | 2 | Protects the bundled toolbar height and fallback values used by keyboard layouts. |
| `DiagnosticLogTests.swift` | 7 | Limits, retention, disable/clear behavior and selective legacy cleanup. |
| `RecordFileTests.swift` | 2 | JSONL boundaries after deletion and idempotent backup merge into a local fixture. |
| `KeyboardHotPathPerformanceTests.swift` | 3 | Enforces CPU-time p95/p99 budgets on keyboard hot paths. |
| `MainFlowConfigurationTests.swift` | 9 | Protects host app, keyboard extension, RIME resources, device/simulator build assumptions, current runtime feature-gate defaults, and GURU local-record deletion semantics. |
| `WhisperRemovalConfigurationTests.swift` | 3 | Protects removal of the retired voice-input runtime, dependency, model assets, UI/action entry points, and host capabilities. |

### `FeatureImpactPerformanceTests`

| Test | Purpose |
| --- | --- |
| `testStartupCollectionServiceImpact` | Measures startup collection services such as clipboard metadata, privacy collection, auto insight, and smart frequency checks. |
| `testTypingCorrectionEnabledSaveCallImpact` | Measures correction CSV save-call cost when typing-correction collection is enabled. |

### `KeyboardHotPathPerformanceTests`

| Test | Purpose |
| --- | --- |
| `testDisabledDiagnosticLoggingStaysUnderBudget` | Bounds CPU time when diagnostic logging is off. |
| `testTypingCorrectionSaveStaysUnderBudget` | Ensures `TypingCorrectionService.save` stays within hot-path budget with collection disabled. |
| `testT9PrefixLookupStaysUnderBudget` | Ensures T9 prefix candidate lookup stays within the accepted hot-path budget. |

### `MainFlowConfigurationTests`

| Test | Purpose |
| --- | --- |
| `testHostAndKeyboardIdentifiersMatchSharedConstants` | Checks host app bundle ID, keyboard bundle ID, App Group, and iCloud constants against plist/entitlement files. |
| `testKeyboardExtensionPlistDeclaresSystemKeyboardService` | Checks the keyboard extension declares `com.apple.keyboard-service`, principal class, language, and open-access requirement. |
| `testHostPlistKeepsAppURLScheme` | Checks the host app keeps `hamster://` for internal navigation. |
| `testRimeResourceArchivesExistForFirstLaunch` | Checks first-launch RIME resource zip files exist and are not empty placeholders. |
| `testRequiredRimeXCFrameworksSupportSimulatorAndDevice` | Checks required RIME xcframeworks include both iOS device and arm64 simulator slices. |
| `testProjectSupportsSimulatorAndDeviceBuilds` | Checks the Xcode project keeps both `iphoneos` and `iphonesimulator` support plus expected signing/bundle identifiers. |
| `testHeavyRuntimeFeaturesAreDisabledByDefault` | Checks the remaining heavy runtime features default to disabled. |
| `testLegacyWhiteSelectedStateIsFeatureGatedOnByDefault` | Checks the old white selected/pressed key state is enabled by default while remaining behind its gate. |
| `testGURUDateDeletionAlsoClearsCorrectionRecords` | Checks GURU date deletion removes same-day typing-correction records and date-row counts include correction records. |

### `WhisperRemovalConfigurationTests`

| Test | Purpose |
| --- | --- |
| `testWhisperRuntimeAndModelsAreRemoved` | Checks the retired dependency, bridge, service, settings, keyboard runtime references, and model assets remain absent. |
| `testHostAppNoLongerRequestsDictationCapabilities` | Checks the host app no longer requests microphone access or background audio. |
| `testWhisperEntryPointsAreRemovedAndSpaceDragIsRestored` | Checks the retired actions, mic icon, external voice detection and UI entry points remain absent and space long-press cursor movement remains active. |

## Package Tests

These tests are not all part of the default performance gate. They are package
coverage and should be promoted into the gate only when they protect a recurring
regression.

### RimeKit

| File | Tests | Purpose |
| --- | ---: | --- |
| `Packages/RimeKit/Tests/RimeKitTests/RimeKitTests.swift` | 1 | Exercises RIME T9 input, candidate selection, and input replacement flow. |

Known limitation: `testT9Rime` contains a hard-coded `/Users/morse/...` resource
path, so it is not a reliable CI/gate test until resource paths are made
repo-relative.

### HamsteriOS

| File | Tests | Purpose |
| --- | ---: | --- |
| `Packages/HamsteriOS/Tests/CloudKit/CloudKitHelperTest.swift` | 2 | Calls CloudKit input-scheme listing and contains a default performance placeholder. |

### HamsterKit

| File | Tests | Purpose |
| --- | ---: | --- |
| `Packages/HamsterKit/Tests/Algo/T9Test.swift` | 7 | Generates/verifies pinyin/T9 mappings, longest pinyin length, T9 replacement, and Trie prefix lookup. |
| `Packages/HamsterKit/Tests/SmartFreq/SmartFreqTests.swift` | 36 | Covers smart-frequency usage/config/result models, rule parsing, line loading, rule merging, month formatting, and `shouldRun` gating. |
| `Packages/HamsterKit/Tests/Extensions/StringTest.swift` | 2 | Covers regex matching and Chinese-character detection string helpers. |

SmartFreq coverage by class:

| Class | Purpose |
| --- | --- |
| `AIUsageTests` | Token total and Codable roundtrip. |
| `SmartFreqConfigTests` | Default values and Codable roundtrip. |
| `SmartFreqResultTests` | Result initialization and Codable roundtrip. |
| `SmartFreqParseRulesTests` | `FREQ`/`NEW` parsing, invalid-line filtering, case normalization, and trimming. |
| `SmartFreqLoadLinesTests` | Loading non-empty rule lines, filtering comments/empty lines, missing-file behavior, and trimming. |
| `SmartFreqMergeFreqRulesTests` | Writing and deduplicating frequency rules. |
| `SmartFreqMergeNewPhrasesTests` | New-phrase line formatting. |
| `SmartFreqMonthStringTests` | Month string formatting. |
| `SmartFreqShouldRunTests` | Disabled state, interval gate, nil last-run behavior, and token-budget checks. |

### HamsterKeyboardKit

| File | Tests | Purpose |
| --- | ---: | --- |
| `Packages/HamsterKeyboardKit/Tests/Configuration/Repositories/HamsterConfigurationRepositoriesTest.swift` | 5 | Covers config load/save through YAML and UserDefaults, unicode transform, and load performance. |
| `Packages/HamsterKeyboardKit/Tests/HamsterKeyboardTests/Customize/CustomizeKeyboardTest.swift` | 7 | Covers custom keyboard YAML decoding, encoding consistency, attribute parsing, and YAML/JSON/plist decode performance. |
| `Packages/HamsterKeyboardKit/Tests/HamsterKeyboardTests/Extensions/CGFloat+.swift` | 1 | Covers `CGFloat` rounding helper. |
| `Packages/HamsterKeyboardKit/Tests/HamsterKeyboardTests/Extensions/String+.swift` | 1 | Covers capitalization helper. |
| `Packages/HamsterKeyboardKit/Tests/HamsterKeyboardTests/Extensions/UILabel+.swift` | 2 | Covers label font-size mapping and a default performance placeholder. |
| `Packages/HamsterKeyboardKit/Tests/KeyboardKit/Autocomplete/EnglishSuggestionPolicyTests.swift` | 9 | Covers English suggestion keyboard-type policy, generated candidate cleanup classification, and Chinese-keyboard setting persistence. |
| `Packages/HamsterKeyboardKit/Tests/KeyboardKit/Appearance/StanderKeyboardAppearanceTest.swift` | 2 | Covers standard keyboard appearance font size/weight behavior and a default performance placeholder. |
| `Packages/HamsterKeyboardKit/Tests/KeyboardKit/Touch/BackspaceSwipeDeletionPolicyTests.swift` | 6 | Covers delete-key swipe-up alphabetic input deletion boundaries. |
| `KeyboardKit/Layout/KeyboardLayoutConfigurationTests.swift` | 4 | Keyboard geometry. |
| `KeyboardKit/Toolbar/KeyboardContextToolbarHeightTests.swift` | 2 | Toolbar height. |
| `KeyboardKit/Toolbar/KeyboardToolbarViewTests.swift` | 4 | Toolbar controls and source selection. |
| `KeyboardKit/Touch/AdaptiveTouchProfileTests.swift` | 4 | Touch profile behavior. |
| `RimeContext/RimeContextAssociationCandidateDeletionTests.swift` | 8 | Association deletion and stale candidate protection. |
| `RimeContext/RimeContextCalculatorTests.swift` | 2 | Calculator candidates. |
| `RimeContext/RimeLoggingTests.swift` | 2 | Native diagnostics. |
| `RimeContext/RimeLuaIntegrationTests.swift` | 1 | Lua integration across engine restarts. |

Run these package tests through the package-local Xcode iOS Simulator workflow:

```bash
bash scripts/test_hamster_keyboard_kit.sh
```

For a focused test run, pass normal `xcodebuild test` filters through the script:

```bash
bash scripts/test_hamster_keyboard_kit.sh -only-testing:HamsterKeyboardKitTests/AdaptiveTouchProfileTests
```

Do not run `xcodebuild test -project Hamster.xcodeproj -scheme HamsterKeyboardKit`
for this package. The root project exposes the package scheme, but that scheme is
not configured for the `test` action. Also avoid `swift test --package-path
Packages/HamsterKeyboardKit` for iOS package validation; that host-macOS SwiftPM
path does not match the UIKit/RimeKit simulator build assumptions. The script
enters `Packages/HamsterKeyboardKit` and uses Xcode's generated package
workspace with an iOS Simulator destination. It also mirrors the app target's
Rime/glog ABI compatibility `OTHER_LDFLAGS` aliases so the package test bundle
links the same RIME binaries as the app.

### HamsterUIKit

| File | Tests | Purpose |
| --- | ---: | --- |
| `Packages/HamsterUIKit/Tests/HamsterUIKitTests/HamsterUIKitTests.swift` | 1 | Swift package template assertion for `HamsterUIKit().text`. |

### HamsterFileServer

| File | Tests | Purpose |
| --- | ---: | --- |
| `Packages/HamsterFileServer/Tests/HamsterFileServerTests/HamsterFileServerTests.swift` | 1 | Swift package template placeholder with no meaningful assertion. |

## Refresh Command

Use this command to refresh the owned XCTest list without third-party checkouts:

```bash
awk '
  /final class .*: XCTestCase/ { cls=$3; sub(/:.*/, "", cls); }
  /func test/ { line=$0; sub(/^.*func /, "", line); sub(/\(.*/, "", line); print FILENAME ":" FNR " " cls "." line; }
' \
  PerformanceGate/Tests/HamsterPerformanceGateTests/*.swift \
  Packages/RimeKit/Tests/RimeKitTests/*.swift \
  Packages/HamsteriOS/Tests/CloudKit/*.swift \
  Packages/HamsterKit/Tests/Algo/*.swift \
  Packages/HamsterKit/Tests/SmartFreq/*.swift \
  Packages/HamsterKit/Tests/Extensions/*.swift \
  Packages/HamsterKeyboardKit/Tests/Configuration/Repositories/*.swift \
  Packages/HamsterKeyboardKit/Tests/HamsterKeyboardTests/Customize/*.swift \
  Packages/HamsterKeyboardKit/Tests/HamsterKeyboardTests/Extensions/*.swift \
  Packages/HamsterKeyboardKit/Tests/KeyboardKit/Autocomplete/*.swift \
  Packages/HamsterKeyboardKit/Tests/KeyboardKit/Appearance/*.swift \
  Packages/HamsterKeyboardKit/Tests/KeyboardKit/Layout/*.swift \
  Packages/HamsterKeyboardKit/Tests/KeyboardKit/Toolbar/*.swift \
  Packages/HamsterKeyboardKit/Tests/KeyboardKit/Touch/*.swift \
  Packages/HamsterKeyboardKit/Tests/RimeContext/*.swift \
  Packages/HamsterUIKit/Tests/HamsterUIKitTests/*.swift \
  Packages/HamsterFileServer/Tests/HamsterFileServerTests/*.swift
```

## Maintenance Rule

When adding, deleting, or repurposing XCTest coverage, update this inventory in
the same change. If a package test starts protecting keyboard performance,
startup, dictation, build settings, entitlements, or simulator/device support,
promote it into `PerformanceGate` or call it from `scripts/perf_gate.sh`.
