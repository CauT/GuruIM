# Acceptance Gates

Every change must be classified before final response. Run the strictest applicable gate.

## Gate Matrix

| Change Class | Examples | Required Gate |
| --- | --- | --- |
| Docs only | `*.md`, comments that do not affect compiled code | `git diff --check` |
| Swift package logic | HamsterKit, RimeContext, services | `scripts/perf_gate.sh` |
| Keyboard UI or input path | `KeyboardInputViewController`, key views, candidates, haptics, audio | `scripts/perf_gate.sh` |
| Keyboard startup or lifecycle | focus, render, RIME startup, extension memory | `scripts/perf_gate.sh` plus startup playbook review |
| Settings UI only | settings view models and controllers | Debug build through `scripts/perf_gate.sh`, unless docs-only |
| Project/build settings | Xcode project, entitlements, bundle IDs, app groups | `scripts/perf_gate.sh` and inspect signing/bundle output |
| HamsterKeyboardKit package XCTest workflow | package tests, package test fixtures, package-only XCTest command docs | `bash scripts/test_hamster_keyboard_kit.sh` plus `scripts/perf_gate.sh` for compiled-code changes |
| Performance-gate changes | `PerformanceGate/`, `scripts/perf_gate.sh` | Run changed gate locally and explain changed budget/rationale |

## Default Commands

```bash
git diff --check
scripts/perf_gate.sh
```

The default gate runs both hot-path performance tests and main-flow configuration tests. `MainFlowConfigurationTests` protects host/keyboard bundle IDs, App Group entitlements, keyboard extension plist shape, host app handoff capabilities, first-launch RIME zip resources, required RIME xcframework device/simulator slices, and the current runtime feature-gate defaults.

The gate first runs the same build-input checks as `make verify`. For changes
to binary dependencies or bundled resources, also build the full Hamster
scheme for an arm64 simulator from a clean Git export, not a populated workspace.

For HamsterKeyboardKit package XCTest validation, use the package-local Xcode
iOS Simulator runner:

```bash
bash scripts/test_hamster_keyboard_kit.sh
```

For trusted connected iPhone/iPad validation:

```bash
scripts/perf_gate.sh --device
```

For isolated feature-impact measurement:

```bash
scripts/perf_feature_matrix.sh
scripts/perf_feature_matrix.sh --device
```

## Final Response Evidence

For non-doc changes, report:

- Build or gate command run.
- Pass/fail status.
- Any warnings that remain.
- Any validation not run and why.

For docs-only changes, report:

- Files changed.
- `git diff --check` result.
- No performance gate required because no compiled code changed.

## Heavy Feature Rule

These features must remain behind explicit guards unless the user explicitly asks to enable or measure them:

- Fuzzy-key extra candidate query.
- Keyboard startup collection work.
- Typing-correction CSV write path.
- Timers or polling inside the keyboard extension.

## Keyboard UI Feature Gates

- `HamsterConstants.isWhiteSelectedStateEnabled`: default `true`. It keeps the legacy white selected/pressed key visual path behind a named gate for rollback and measurement.
- Runtime-heavy gates must default to `false` after the 2026-05-17 all-switches rollback for true-device keyboard lag: fuzzy-key candidates, keyboard startup collection work, typing-correction collection/default collection, and adaptive touch polygons.

When enabling one of these, add or update a feature-impact benchmark before treating it as safe.
