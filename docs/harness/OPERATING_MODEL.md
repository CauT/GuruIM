# Harness Operating Model

## Definition In This Repo

Harness engineering means building the scaffolding that lets agents modify Hamster safely: instructions, repo maps, scripts, tests, logs, baselines, reproduction playbooks, and review rules.

This is different from normal documentation. A harness document must be directly executable by a future agent. It should answer:

- What should the agent do first?
- Which files and commands matter?
- What evidence proves the change works?
- What must not be changed accidentally?
- When should the agent stop and ask the human?

## Software 3.0 Mapping

| Layer | Hamster Interpretation |
| --- | --- |
| Software 1.0 | Swift, Objective-C, C++, shell scripts, Xcode project files. |
| Software 2.0 | Learned or statistical behavior, generated data, and model artifacts used by optional features. |
| Software 3.0 | Agent instructions, task prompts, evaluation rubrics, playbooks, repo knowledge, and acceptance gates. |

The Software 3.0 layer is part of the product surface. If it is vague, agents will produce vague or risky code. If it is specific, agents can operate with higher autonomy.

## Human Role

The human owns product judgment and observed device truth:

- Define the user-facing problem.
- Confirm whether a real-device behavior is acceptable.
- Provide logs, screenshots, or reproduction details when local automation cannot observe iOS behavior.
- Approve riskier tradeoffs, such as enabling a heavy keyboard runtime feature.

The human should not need to repeat historical context once it is encoded in this harness.

## Agent Role

The agent owns execution quality:

- Convert reported symptoms into concrete acceptance criteria.
- Inspect the current repo state before editing.
- Avoid reverting unrelated work.
- Prefer small, isolated patches.
- Run the relevant gates.
- Update harness docs when a new recurring rule is discovered.

## Repository As System Of Record

Rules should live in this order of authority:

1. Source code and tests.
2. Scripts and performance gates.
3. Harness docs under `docs/harness/`.
4. `AGENTS.md` and `CLAUDE.md` entry-point instructions.
5. Chat history.

If the same rule is needed more than once, promote it upward. A repeated chat instruction should become a doc rule. A repeated doc rule should become a test, script, lint, or runtime guard.

## Good Harness Additions

Good additions are concrete and checkable:

- A command that reproduces a failure.
- A log tag and expected event sequence.
- A metric budget with p95/p99 thresholds.
- A file map for a subsystem.
- A forbidden pattern with a safe replacement.
- A device workflow with exact tools and fallback paths.

Avoid generic advice. The goal is not more text; the goal is fewer ambiguous future decisions.
