# Spec: WeChat Keyboard Height Alignment

Status: Implemented; final keyboard screenshot verification pending

## Assumptions

1. The reference target is the pair of screenshots captured on the same device and app state: `/Users/donglingyong/Documents/guru.png` and `/Users/donglingyong/Documents/wx.png`.
2. "Align height" means matching the keyboard top boundary, toolbar height, row pitch, and visible keycap height. It does not mean copying WeChat branding, colors, icons, labels, or typography.
3. The implementation target is the standard portrait phone keyboard on the screenshot's `420 x 912pt` display and all keyboard views that reuse the standard row configuration.
4. Landscape, iPad, and custom YAML keyboards with explicit `rowHeight` values keep their existing dimensions unless separate reference screenshots are supplied.
5. Explicit user overrides of toolbar height remain supported. The new value is the default, not an unconditional runtime override.

## Objective

Make Hamster's standard keyboard occupy the same vertical space as the WeChat keyboard in the supplied reference screenshot without changing key actions or width allocation.

The target content geometry is:

```text
toolbar:       56pt
keyboard rows: 4 x 56pt
content total: 280pt
safe bottom:   75pt (system-provided, unchanged)
overall:       355pt on the reference device
```

## Measurement Evidence

Both screenshots are `1260 x 2736px`. Their geometry and UI scale show a `3x` capture of a `420 x 912pt` display.

| Metric | Hamster current | WeChat reference | Required delta |
| --- | ---: | ---: | ---: |
| Keyboard top boundary | `y = 1713px` | `y = 1671px` | `-42px / +14pt height` |
| Overall keyboard height | `1023px / 341pt` | `1065px / 355pt` | `+42px / +14pt` |
| Toolbar height | `150px / 50pt` | `168px / 56pt` | `+18px / +6pt` |
| Row pitch | `162px / 54pt` | `168px / 56pt` | `+6px / +2pt per row` |
| Visible keycap height | `126px / 42pt` | about `136px / 45.3pt` | about `+3.3pt` |
| Bottom safe region | `225px / 75pt` | `225px / 75pt` | none |
| First-row keycap width | about `36pt` | about `35.7pt` | within screenshot rounding |

The `14pt` overall difference is fully accounted for by `6pt` of toolbar height plus `4 x 2pt` of row height. Width changes are not required for this height-alignment task.

## Root Cause

Hamster currently uses:

- `toolbar.heightOfToolbar = 50` from `Resources/SharedSupport/hamster.yaml`.
- The normal phone layout: `rowHeight = 54`, vertical key inset `6`.

The repository already has a large-phone layout that matches the reference closely:

- `rowHeight = 56`.
- Vertical key inset `5.5`, producing a roughly `45pt` visible keycap.

However, the current `420 x 912pt` screen does not match the only large-phone reference size, `428 x 926pt`, because the height differs by `14pt` while the current tolerance is `10pt`. It therefore falls back to the `54pt` normal-phone layout.

There is also a default-value inconsistency: toolbar height is `50` in the bundled YAML and settings fallback, but `55` in `KeyboardContext` when configuration is absent.

## Proposed Behavior

1. Recognize `420 x 912pt` as a large portrait phone size using an explicit known-size rule rather than globally widening the comparison tolerance.
2. Reuse the existing large-phone layout on that size:
   - portrait row height `56pt`;
   - portrait vertical key inset `5.5pt`;
   - existing horizontal insets and width allocation unchanged;
   - landscape behavior remains the existing large-phone landscape configuration.
3. Change the default toolbar height to `56pt` and make all missing-configuration fallbacks agree on `56`.
4. Keep toolbar height user-configurable. Explicit app or YAML overrides continue to win over the default.
5. Do not alter YAML custom keyboards that specify their own row heights.

## Existing-Install Behavior

The effective configuration is persisted and may still contain the old `50pt` value after the bundled default changes. Verification must distinguish these cases:

- Fresh/reset/default configuration: toolbar resolves to `56pt` automatically.
- Explicit user override: retain the user's value.
- Existing stored configuration inherited from an older default: redeploy/reset is required unless implementation can reliably distinguish it from an intentional `50pt` override.

No migration should silently overwrite a value that can be proven to be user-selected. If provenance cannot be established, document the one-time redeploy/reset requirement instead of forcing `56pt` at runtime.

## Tech Stack

- Swift and UIKit Auto Layout.
- `KeyboardLayoutConfiguration` for row height and key insets.
- `KeyboardToolbarConfiguration` and `KeyboardContext` for toolbar height.
- YAML configuration through `Resources/SharedSupport/hamster.yaml`.
- XCTest and the Hamster performance gate.

## Project Structure

- `Packages/HamsterKeyboardKit/Sources/KeyboardKit/Extensions/CGSize+.swift`: known phone display sizes.
- `Packages/HamsterKeyboardKit/Sources/KeyboardKit/Layout/KeyboardLayoutConfiguration.swift`: device/orientation layout selection and row metrics.
- `Packages/HamsterKeyboardKit/Sources/KeyboardKit/Keyboard/KeyboardContext.swift`: runtime toolbar fallback.
- `Packages/HamsteriOS/Sources/ViewModel/Keyboard/KeyboardSettingsViewModel.swift`: settings fallback and editing.
- `Resources/SharedSupport/hamster.yaml`: bundled default toolbar height.
- `Packages/HamsterKeyboardKit/Tests/KeyboardKit/Layout/`: layout-selection tests.
- `PerformanceGate/Tests/HamsterPerformanceGateTests/`: default-configuration guard.

## Code Style

Use an explicit size predicate and existing configuration objects. Do not scatter device-specific row heights through view code.

```swift
if size.isScreenSize(.iPhoneLargeScreenPortrait) {
  return isPortrait ? .standardPhoneProMax : .standardPhoneProMaxLandscape
}
```

The final symbol name may differ, but the decision must remain centralized in layout configuration.

## Implementation Tasks

- [x] Add explicit recognition for the `420 x 912pt` display.
  - Acceptance: portrait selects `standardPhoneProMax`; landscape selects `standardPhoneProMaxLandscape`.
  - Verify: focused XCTest for `420 x 912`, `428 x 926`, and a normal phone size.
- [x] Set all default/fallback toolbar heights to `56pt`.
  - Acceptance: bundled configuration, keyboard runtime fallback, and settings fallback agree.
  - Verify: configuration and toolbar tests.
- [x] Add a default-configuration regression assertion.
  - Acceptance: the performance gate fails if the bundled default drifts from `56pt`.
  - Verify: `scripts/perf_gate.sh`.
- [ ] Validate the rendered keyboard against the reference screenshot.
  - Acceptance: geometry falls within the tolerances below and no Auto Layout conflict is logged.
  - Verify: simulator screenshot on the same `420 x 912pt`, 3x device profile.
  - Current result: the app and keyboard extension build, install, and launch on the matching simulator, with no Auto Layout conflict in captured logs. Automated keyboard switching is blocked because macOS denied assistive access to the Simulator process, so the final keyboard screenshot still requires a manual switch to Hamster.

## Verification Results

Completed on June 14, 2026:

- `KeyboardLayoutConfigurationTests`: 4 passed, covering `420 x 912pt`, its landscape orientation, existing `428 x 926pt`, and normal `390 x 844pt` behavior.
- `KeyboardContextToolbarHeightTests`: 2 passed, proving the `56pt` missing-configuration default and preservation of an explicit `50pt` override.
- `KeyboardGeometryConfigurationTests`: 2 passed, guarding the bundled YAML and runtime/settings fallbacks.
- Simulator Debug build for `iPhone Air`: succeeded; the generated app and keyboard extension installed and launched.
- `scripts/perf_gate.sh`: passed with 17 tests, all runtime performance budgets passing, and the generic iOS Debug build succeeding.

## Testing Strategy

Focused tests must cover:

1. `420 x 912pt`, portrait: row height `56`, top/bottom inset `5.5`.
2. `420 x 912pt`, landscape: existing large-phone landscape values remain unchanged.
3. `428 x 926pt`: existing large-phone behavior remains unchanged.
4. A normal phone size: remains on the `54pt` portrait layout.
5. Missing toolbar configuration: resolves to `56pt`.
6. Explicit toolbar configuration: continues to override the default.
7. Bundled `hamster.yaml`: contains `heightOfToolbar: 56`.

Commands:

```bash
bash scripts/test_hamster_keyboard_kit.sh
scripts/perf_gate.sh
```

Visual validation on the reference simulator must measure:

- Overall keyboard top boundary: within `3px / 1pt` of WeChat.
- Toolbar height: `168px / 56pt`, tolerance `3px / 1pt`.
- Row pitch: `168px / 56pt`, tolerance `2px`.
- Visible keycap height: `135-137px / 45-45.7pt`.
- Bottom safe region: unchanged at `225px / 75pt`.
- Key widths: no regression greater than `1pt` from current Hamster output.

## Boundaries

- Always: preserve explicit user configuration, use centralized layout metrics, add regression tests, run the full performance gate.
- Ask first: changing small-phone, iPad, landscape, or explicit custom-keyboard heights; adding a forced migration of stored toolbar values.
- Never: hard-code total keyboard height in `KeyboardInputViewController`, change the system safe-area height, or alter key actions to obtain visual alignment.

## Success Criteria

1. On the reference device and orientation, Hamster's keyboard top boundary matches WeChat within `1pt`.
2. The toolbar is `56pt`, each of the four standard rows is `56pt`, and the content area is `280pt`.
3. Visible keycaps are approximately `45pt` high while touch targets remain the full `56pt` row height.
4. Width allocation and horizontal touch targets do not materially change.
5. Normal-phone, landscape, iPad, and explicit custom-keyboard behavior remains unchanged except where the large-phone selector already applies.
6. Focused tests and `scripts/perf_gate.sh` pass.

## Risks And Open Questions

1. Screenshot evidence covers one phone size and portrait orientation only. Claiming parity on other devices requires additional WeChat references.
2. Existing stored `50pt` toolbar values have no obvious provenance. Forcing them to `56pt` could overwrite an intentional user choice.
3. The WeChat toolbar contains different controls and visual spacing. Matching its `56pt` container does not guarantee identical internal icon alignment; that is outside this height-only scope.
4. The current screenshots are PNG files, although the request named JPG paths. Measurements use the PNG files found in `~/Documents`.
5. Hamster does not directly assign a total `UIInputViewController` height. The expected `14pt` expansion relies on the existing Auto Layout fitting chain, so simulator screenshot validation is mandatory before considering the alignment complete.

## Approval Decision

Recommended approval scope: implement the explicit `420 x 912pt` large-phone classification and `56pt` default toolbar, preserve all explicit overrides, and require a reset/redeploy for existing inherited configuration when provenance is unavailable.
