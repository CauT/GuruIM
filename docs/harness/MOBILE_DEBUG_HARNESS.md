# Mobile Debug Harness

Hamster debugging must distinguish three execution contexts:

| Context | Process | Common Failures |
| --- | --- | --- |
| Host app | `Hamster.app` / Guru main app | settings, URL handling, data import, and shared-service lifecycle. |
| Keyboard extension | `HamsterKeyboard.appex` | startup latency, memory pressure, RIME, candidates, touch/audio/haptic feedback. |
| iOS system UI | SpringBoard/input host app | focus transitions, keyboard process lifetime, extension crash visibility. |

## Device Identification

Do not assume bundle names from unrelated apps. Check installed apps and bundle IDs before installing or launching.

Useful commands:

```bash
xcrun xctrace list devices
xcrun devicectl list devices
xcrun devicectl device info details --device <DEVICE>
xcrun devicectl device info apps --device <UDID>
```

`devicectl list devices` reports a CoreDevice identifier. `xcodebuild`
destinations usually use the hardware UDID shown by `xcodebuild` destination
errors or by `devicectl device info details --device <DEVICE>` under
`hardwareProperties.udid`.

If `xcodebuild` times out waiting for a physical device, inspect device details
before chasing app code. `developerModeStatus` should be enabled,
`ddiServicesAvailable` should become true, and `tunnelState` should be
available. If the device is only paired but unavailable, unlock it, attach USB
or ensure the same LAN for wireless debugging, and wait for Xcode to finish
preparing developer services.

Known Hamster/Guru identifiers observed in this repo:

- Host app bundle prefix: `com.desgemini.guru` or current project-configured equivalent.
- Keyboard extension bundle prefix: host app bundle plus keyboard extension suffix.
- App group must match the active signing configuration.

## Crash Collection

Keyboard extension crashes may not appear in the foreground console. Check DiagnosticReports:

```bash
ls -lt ~/Library/Logs/DiagnosticReports/HamsterKeyboard-*.ips | head
```

Parse a crash report:

```bash
python3 - <<'PY'
import json, sys
path = sys.argv[1]
text = open(path).read()
idx = text.index('\n{')
body = json.loads(text[idx:])
thread = next(t for t in body['threads'] if t.get('triggered'))
print('pc=', hex(thread['threadState']['pc']['value']))
for frame in thread['frames'][:12]:
    print(frame)
PY crash.ips
```

## Log Evidence

When adding user-facing debug logs, prefer structured tags and clear state transitions:

- `[KeyboardStartup]` for focus, lifecycle, root view setup, and RIME readiness.
- `[TypingCorrection]` for correction record capture/export decisions.
- `[AudioFeedback]` for input-click and haptic timing issues.

Logs must be user-controllable when they can grow over time:

- Default off unless the user enabled debug logging.
- Settings must provide clear log and disable log controls.
- Do not log private input text unless the feature explicitly collects it and the user enabled it.

## Reproduction Loop

For a user-reported true-device bug:

1. Ask the user to reproduce only if the bug cannot be reproduced locally.
2. Capture device logs or crash reports immediately after reproduction.
3. Identify the process: host app, keyboard extension, or SpringBoard/input host.
4. Convert the observed sequence into a minimal playbook in [INCIDENT_PLAYBOOKS.md](INCIDENT_PLAYBOOKS.md) if it is likely to recur.
5. Fix the narrowest lifecycle or state-transition bug.
6. Run local performance gate.
7. If device-only, ask the user for one final reproduction pass or run `scripts/perf_gate.sh --device` when connected.

## Screenshot Rule

Screenshots are evidence, not diagnosis. Use them to confirm UI state, but pair them with logs or code-path inspection before deciding root cause.
