# Performance Baselines

This file records the baseline that future agents should preserve or intentionally update.

## Current Local Gate

Command:

```bash
PERF_GATE_ALLOW_HEAVY_FEATURES=1 scripts/perf_gate.sh
```

Last known passing baseline from 2026-05-13, after all runtime feature gates were enabled by default:

| Benchmark | Mean ms | P50 ms | P95 ms | P99 ms | Max ms | Gate P95 | Gate P99 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `t9_prefix_lookup` | 0.0085 | 0.0034 | 0.0253 | 0.0260 | 0.0452 | 0.2500 | 0.8000 |
| `typing_correction_save` | 0.0013 | 0.0012 | 0.0013 | 0.0035 | 0.0578 | 0.0800 | 0.2000 |

Feature-impact checks from the same run:

| Benchmark | Mean ms | P50 ms | P95 ms | P99 ms | Max ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| `feature_startup_collection_services` | 0.0693 | 0.0693 | 0.0717 | 0.1000 | 0.1077 |
| `feature_typing_correction_enabled_save_call` | 0.0012 | 0.0012 | 0.0013 | 0.0025 | 0.0040 |

Gate summary at that point:

```text
failures=0 warnings=3
Performance regression gate passed.
```

The warnings were advisory, including the intentional heavy-feature allowance. Runtime benchmarks were the blocking gate.

## Startup Performance Standard

The user accepted keyboard speed as satisfactory before the harness was created. Treat that state as the qualitative baseline:

- Focus into an input field should render the keyboard without visible blank delay.
- Key taps should respond immediately enough that haptic/audio feedback does not feel delayed.
- Candidate generation must not block typing.
- Repeated focus/blur must not stack root keyboard views or duplicate startup work.

## Adding A New Baseline

Only update this file when:

- A benchmark is added or changed.
- A user explicitly accepts a new true-device performance level.
- A regression is intentionally accepted with rationale.

Required update fields:

- Date.
- Device or simulator target.
- Command.
- Metric lines or summary table.
- Reason the baseline changed.
