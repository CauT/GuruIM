# Harness Doc Update Policy

The harness is allowed to evolve. Update it when the repo teaches a new rule.

## Must Update Docs

Update `docs/harness/` in the same change when:

- A user repeats a bug that was not captured in a playbook.
- A manual debugging sequence becomes necessary more than once.
- A new performance baseline is accepted by the user.
- A new feature gate is introduced for keyboard hot-path safety.
- A tool command becomes the preferred way to observe or validate behavior.
- An agent made a wrong assumption that could be prevented by repo instructions.

## Should Promote To Code Or Scripts

Do not leave a rule only in Markdown if it can be mechanically enforced.

Promote to a test, script, lint, or runtime guard when:

- A doc rule is violated more than once.
- The rule protects performance, memory, privacy, or build correctness.
- The rule is objective enough to detect automatically.

## Keep Docs Executable

A useful harness doc contains exact file paths, commands, expected logs, or acceptance criteria. Avoid vague rules such as "make it robust" unless followed by a concrete check.

## Change Hygiene

When editing harness docs:

- Keep ASCII unless the file already requires non-ASCII.
- Prefer short sections and tables.
- Link related harness files.
- Run `git diff --check`.
- Do not run the full performance gate for docs-only changes unless code also changed.
