# Incident Playbooks

This file captures Hamster-specific regressions that have already happened. Future agents should use these as starting points instead of rediscovering failure modes.

## Keyboard Focus But No Render

Symptoms:

- User taps an input field.
- Focus succeeds, but keyboard does not render or appears blank.
- Startup feels slow or inconsistent.

Known root causes to check:

- `KeyboardInputViewController.viewWillAppear` doing heavy work before root view setup.
- Recreating `KeyboardRootView` and constraints on every focus instead of reusing it.
- Previous expanded candidate state leaving `primaryKeyboardView` detached.
- Duplicate RIME startup tasks or handler registration.

Expected fix shape:

- Make root view setup idempotent.
- Reset transient candidate presentation state on appear/disappear.
- Throttle RIME startup scheduling.
- Keep heavy collection work behind gates.

Required validation:

```bash
scripts/perf_gate.sh
```

## Keyboard Extension DEAD10CC Kill

Symptoms:

- True-device DiagnosticReports contains `HamsterKeyboard-*.ips` with `EXC_CRASH / SIGKILL`.
- The report termination namespace is `RUNNINGBOARD` and the termination code is `0xDEAD10CC`.
- The keyboard appears to lose newly changed transient behavior because iOS kills and restarts the extension process.

Known root causes to check:

- RIME or another app-group-backed database is still running after the input view disappears.
- An async startup task starts RIME after the keyboard has already been dismissed.
- Keyboard extension timers or background work continue after `viewWillDisappear`.

Expected fix shape:

- Stop timers and deferred work in `viewWillDisappear`.
- Shut down RIME before the extension can be suspended so userdb file locks are released.
- Make async RIME startup bail out or shut down if the keyboard view is no longer visible.

Required validation:

```bash
scripts/perf_gate.sh
```

## Keyboard Tap Latency Or Delayed Haptics

Symptoms:

- Keyboard appears, but taps sometimes do not respond.
- Text input occurs while haptic/audio feedback is delayed.
- Key sound is missing most of the time and appears later in bursts.

Known areas to inspect:

- Main-thread blocking in key touch path.
- Candidate refresh or fuzzy candidate work during typing.
- Timers or CSV writes in keyboard extension.
- `UIInputViewAudioFeedback` and `UIDevice.current.playInputClick()` integration.
- Animation duration and touch cancellation state.

Required validation:

```bash
scripts/perf_gate.sh
```

If user reports true-device latency after local pass, run device performance mode when available:

```bash
scripts/perf_gate.sh --device
```

## Candidate Interaction Regressions

Symptoms:

- Selecting a candidate leaves expanded candidate view open.
- Long-press candidate delete/confirm does not work.
- Negative feedback/downrank action missing or ineffective.
- Candidate output becomes unstable for `ang/eng/ing/ong`, `zh/ch/sh`, or high-frequency typo keys.

Known areas to inspect:

- Candidate collection/paging view state transitions.
- RIME candidate selection handler.
- Fuzzy-key candidate provider and feature gate.
- User dictionary weight mutation and persistence.

Required validation:

```bash
scripts/perf_gate.sh
```

Add targeted tests or benchmark cases when candidate work touches hot-path generation.

## Typing Correction CSV And Easy-Key Map

Symptoms:

- Correction logging affects typing speed.
- Exported CSV misses coordinates or operation trace.
- Easy-key map changes candidate ranking too aggressively.

Known constraints:

- Collection is enabled by default after the 2026-05-13 all-switches enablement, but it must remain user-disableable.
- Settings must provide enable/disable, export, and clear controls.
- Save path must remain lightweight when enabled and a no-op when disabled.
- Candidate ranking changes must be gated or benchmarked.

Required validation:

```bash
scripts/perf_gate.sh
```
