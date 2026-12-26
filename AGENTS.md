# Hamster Agent Instructions

This repository uses a harness-engineering workflow. Before substantial work, read `CLAUDE.md` as AGENTS-equivalent guidance, read `docs/harness/README.md`, and classify the task with `docs/harness/ACCEPTANCE_GATES.md`. Treat `docs/harness/` as the durable system of record for recurring debugging, validation, performance, and agent-collaboration rules.

When project-level skills are installed in `.codex/skills/`, read `.codex/skills/using-agent-skills/SKILL.md` at the start of non-trivial work and apply the relevant workflow unless it conflicts with higher-priority instructions or the Hamster harness gates.

After any code change in this repository, run the performance regression gate before the final response:

```bash
scripts/perf_gate.sh
```

Do not use `--fast` as final validation. `--fast` still runs the runtime performance benchmarks, but skips the final app build. If the gate fails, fix the regression or report the blocking failure clearly.

The gate must not depend on a physical device or manual typing. It runs local iOS Simulator XCTest benchmarks under `PerformanceGate/` and blocks on measured CPU-time budgets for keyboard hot-path services. Static risk scanning is advisory only; it must not be treated as the performance blocker.

Heavy runtime features such as synchronous fuzzy RIME candidate queries, keyboard startup collection work, and typing-correction CSV writes must remain behind explicit `HamsterConstants` gates unless a task explicitly re-enables them for measurement.

When the user connects a trusted iPhone/iPad and requests hardware validation, run:

```bash
scripts/perf_gate.sh --device
```

Use `PERF_GATE_DEVICE_ID=<UDID>` or `PERF_GATE_DEVICE_DESTINATION='platform=iOS,id=<UDID>'` if automatic device detection is ambiguous.

To measure a disabled feature's isolated impact without a physical device, run:

```bash
scripts/perf_feature_matrix.sh
```

The script temporarily enables one feature gate at a time, runs the local simulator benchmarks, emits a TSV report, and restores `HamsterConstants.swift`.

For the same isolated feature-impact matrix on hardware, run:

```bash
scripts/perf_feature_matrix.sh --device
```
