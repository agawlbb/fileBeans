# Project instructions

## Development location

All development and image builds use VM-laptop. Follow the canonical VM/build,
checkout and deployment procedure in `/home/dev/projects/AGENTS.md`; older VPS
build commands and former laptop/VPS workspace paths in this repository are
superseded. The VPS only receives prepared artifacts for requested deployments.
Apple builds retain the existing macOS runner exception under that procedure.

## Product copy

Keep the interface concise: controls, names, and essential status only. Do not add
unsolicited disclaimers, explanatory panels, technical notes, or tutorial labels.
Put explanations in documentation or explicitly requested help, not scattered
through the app. Confirmation dialogs should name the action without extra prose.

## GitHub Actions runners

Use only standard GitHub-hosted runners. Never select larger or paid runners,
including `-large`, `-xlarge`, GPU runners, or custom paid runner pools, even
for public repositories. Public repository status does not make larger runners
free. Apply this rule to `runs-on`, matrices, reusable workflows, workflow inputs,
and manual dispatches; do not provide a paid-runner option or fallback. Current
standard examples include `ubuntu-latest`, `windows-latest`, `macos-15`, and
`xcode-27` (without `-xlarge`). Verify unfamiliar labels against GitHub's official
runner and billing documentation before use. If a job cannot complete on a
standard runner, report the limitation instead of switching to a paid runner.
Build and release authorization requirements still apply.
