# Hamster Harness Engineering

This directory is the project-level harness for agent-assisted engineering on Hamster.
It turns repo knowledge, validation commands, device workflows, logs, and product taste into a system of record that future agents can execute instead of rediscovering from chat history.

## Why This Exists

Hamster is an iOS keyboard extension. Small changes can affect startup latency, memory pressure, keyboard rendering, RIME candidate speed, and audio/haptic timing. The correct Software 3.0 workflow is therefore not "ask an agent to code harder". It is to provide the agent with clear constraints, repeatable tools, observable runtime evidence, and acceptance gates.

The framing used here follows two external ideas:

- OpenAI's [harness engineering](https://openai.com/index/harness-engineering/) framing: humans increasingly design environments, specify intent, and build feedback loops that make agents reliable.
- Karpathy's [Software Is Changing (Again)](https://podcasts.apple.com/us/podcast/andrej-karpathy-software-is-changing-again/id1236907421?i=1000713636573) framing: natural language instructions, prompts, and repository context become part of the programmable system, so they must be versioned and tested like code.

## Harness Files

| File | Purpose |
| --- | --- |
| [OPERATING_MODEL.md](OPERATING_MODEL.md) | Defines how humans, agents, repo docs, tools, and feedback loops interact. |
| [ACCEPTANCE_GATES.md](ACCEPTANCE_GATES.md) | Defines required validation for each change class. |
| [MOBILE_DEBUG_HARNESS.md](MOBILE_DEBUG_HARNESS.md) | Defines iOS device, simulator, crash, log, screenshot, and keyboard-extension debugging loops. |
| [PERF_BASELINES.md](PERF_BASELINES.md) | Records performance budgets and baseline metrics that should not regress silently. |
| [XCTEST_INVENTORY.md](XCTEST_INVENTORY.md) | Records Hamster-owned XCTest coverage, ownership/origin, and which tests are part of the default gate. |
| [INCIDENT_PLAYBOOKS.md](INCIDENT_PLAYBOOKS.md) | Captures recurring Hamster incidents and the expected reproduce/fix/verify sequence. |
| [RIME_LOGGING_REPAIR.md](RIME_LOGGING_REPAIR.md) | Defines bounded native diagnostics, safe legacy-log cleanup, and reproducible Lua module validation. |
| [DOC_UPDATE_POLICY.md](DOC_UPDATE_POLICY.md) | Defines when an agent must update harness docs after learning something new. |

## Default Agent Loop

1. Read `AGENTS.md` and this harness index.
2. Classify the task using [ACCEPTANCE_GATES.md](ACCEPTANCE_GATES.md).
3. Gather only the code context needed for the task.
4. Reproduce or create a deterministic observation path when possible.
5. Implement the smallest change that satisfies the acceptance criteria.
6. Run the required gates and capture key output in the final response.
7. If the failure exposed a missing rule, update the harness docs in the same change.

## Non-Negotiables

- Keyboard hot paths must stay fast without requiring manual true-device testing for every change.
- Heavy features must remain behind explicit gates unless the task explicitly measures or enables them.
- Runtime behavior must be made observable through logs, crash reports, metrics, screenshots, or reproducible scripts.
- User-reported regressions must be converted into playbooks or gates whenever they recur.
- Chat history is not the source of truth. The repo is.
