# CLAUDE.md

Persistent project guidance for Claude Code and other coding agents working on Hamster.
Keep this file short, accurate, and operational. Add rules only when they are repeatedly useful.

## Instruction Compatibility

- Codex agents must treat this file as AGENTS-equivalent project guidance and merge it with `AGENTS.md`.
- Before substantial work, read `AGENTS.md`, this file, and `docs/harness/README.md`.
- Use `docs/harness/` as the durable system of record for recurring debugging, validation, performance, and workflow rules.
- If instructions conflict, follow the more specific local rule and the required validation in `docs/harness/ACCEPTANCE_GATES.md`.

## Working Principles

- Make surgical changes.
- Do not refactor unrelated code.
- Do not add features that were not requested.
- Prefer simple, explicit code over clever abstractions.
- Match existing naming, file structure, and style.
- Ask before large architectural changes or unclear product behavior.
- If something cannot be verified, state that clearly.

## Project Context

- Hamster is an iOS keyboard extension and host app based on RIME.
- Current bundle IDs are `com.desgemini.guru` and `com.desgemini.guru.keyboard`.
- Current App Group is `group.com.desgemini.guru`.
- The project must keep both simulator and physical-device build support unless the user explicitly changes that requirement.
- Keyboard hot paths are sensitive: startup, key taps, haptics, audio, candidate refresh, RIME calls, timers, logging, and settings-backed polling must stay cheap.

## Project Commands

Common validation commands:

- Docs-only check: `git diff --check`
- Full performance/build gate: `scripts/perf_gate.sh`
- Fast local gate during iteration: `scripts/perf_gate.sh --fast`
- Trusted physical-device gate: `scripts/perf_gate.sh --device`
- Feature impact matrix: `scripts/perf_feature_matrix.sh`
- HamsterKeyboardKit package XCTest: `bash scripts/test_hamster_keyboard_kit.sh`
- Simulator app build: `xcodebuild -project Hamster.xcodeproj -scheme Hamster -configuration Debug -destination 'platform=iOS Simulator,name=iPhone Air,OS=latest' build`
- Generic iOS build: `xcodebuild -project Hamster.xcodeproj -scheme Hamster -configuration Debug -destination 'generic/platform=iOS' build`

Do not guess commands when a script, Xcode scheme, Swift package manifest, or harness doc already defines the workflow.

## Verification

After meaningful code changes:

1. Run the smallest relevant test or build first when useful.
2. Run `scripts/perf_gate.sh` before final response unless the user explicitly asks to skip validation.
3. Do not treat `--fast` as final validation; it skips the final app build.
4. If the gate fails, fix the issue and rerun it, or report the blocking failure directly.
5. If a check cannot be run, explain why and describe what remains unverified.

For docs-only changes, `git diff --check` is sufficient unless compiled code also changed.

## Change Scope

- Touch only files required for the task.
- Do not reformat unrelated files.
- Do not rename symbols unless necessary.
- Do not remove pre-existing dead code unless asked.
- Remove unused code introduced by your own changes.
- Keep diffs easy to review.
- Every changed line should trace back to the user request.

## Heavy Feature Gates

Keep these behind explicit `HamsterConstants` gates unless a task explicitly enables or measures them:

- Synchronous fuzzy RIME candidate queries.
- Keyboard startup collection work.
- Typing-correction CSV writes.
- Timers or polling inside the keyboard extension.
- Runtime-heavy feature gates default to `false` after the 2026-05-17 all-switches rollback for true-device keyboard lag. Keep fuzzy candidates, startup collection, typing-correction collection, and adaptive touch polygons disabled unless a task explicitly measures or enables them.
- Legacy white selected/pressed key visual state: `HamsterConstants.isWhiteSelectedStateEnabled` defaults to `true`; it is a visual rollback gate, not a runtime-heavy feature.

When enabling a heavy feature, add or update a feature-impact benchmark before treating it as safe.

## Dependencies

- Do not add production dependencies without justification.
- Prefer utilities already present in the repository.
- If adding a dependency, explain why existing code is insufficient and whether it affects bundle size, security, or maintenance.
- Do not change RIME, glog, leveldb, or other precompiled binary artifacts without first recording a scan baseline.

## RIME And Binary Rules

Before changing precompiled `.a` or `.xcframework` artifacts:

- Inspect `Info.plist`, `otool -l`, and `nm` output first.
- Verify simulator and device slices explicitly.
- Verify headers match exported symbols.
- Apply linker flags consistently to all relevant targets and configurations.
- Prefer linker `-alias` for C++ symbol compatibility problems; do not add assembly trampolines.
- Use RIME API version guards when struct fields may not exist in the linked binary.

## Testing Rules

When fixing a bug:

1. Reproduce it with a test, log sequence, screenshot, crash report, or concrete command when feasible.
2. Make the smallest fix.
3. Confirm the failing path is covered after the fix.
4. Run the applicable gate from `docs/harness/ACCEPTANCE_GATES.md`.

When adding a feature:

1. Add or update tests for expected behavior when the behavior is deterministic.
2. Add edge-case tests for validation, permissions, persistence, public APIs, or keyboard hot paths.
3. Keep optional or heavy behavior behind an explicit gate, and measure it before changing the default.

## Planning

For large features, migrations, significant refactors, or multi-file architectural changes:

- Create or update `PLANS.md` if the plan needs to outlive the current turn.
- Include goal, assumptions, affected files, implementation steps, verification steps, and rollback considerations.
- Do not start large implementation work until the plan is clear.

## Code Review

When asked to review code:

- Prioritize correctness, security, regressions, and maintainability.
- Do not focus on style unless it affects readability or violates project conventions.
- Identify risky assumptions.
- Suggest concrete fixes.
- Reference `code_review.md` if present.

## Documentation

Update `docs/harness/` when behavior, public APIs, configuration, validation commands, performance baselines, or recurring debugging knowledge changes.
Do not add documentation for purely internal implementation details unless it prevents likely future confusion.

## Communication

Before non-trivial implementation, briefly state the intended approach and assumptions.
After implementation, summarize what changed, what was verified, what was not verified, and any remaining risks.
