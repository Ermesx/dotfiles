# Compact Install Lines Implementation Plan

**Goal:** `install.ps1` prints one line per bootstrap app instead of Scoop's output.
**Spec:** [`install-lines.md`](install-lines.md)

## Global Constraints

- `install.ps1` stays self-contained, 5.1-compatible, no `exit`, no `Import-Module`; `*.ps1` files are CRLF.
- `$initArgs` and `chezmoi init --apply $GITHUB_USERNAME @initArgs` lines unchanged.

## Task 1: `Install-BootstrapApp`

**Files:** modify `install.ps1`.

- [ ] Implement the function and the loop in `install.ps1` (reset `$global:LASTEXITCODE` before the scoop call).
- [ ] Run `tests/static`: all pass (the `--no-tty` test is unchanged).
- [ ] Commit `feat(install): one line per bootstrap app`.

## Review Focus

- A leftover exit code from the user's session must not fail a good install (reset before the call).
- The window must stay open under `iex`: failure is `throw`, never `exit`.
- Verified on the VM, not on the host: Scoop output capture, the failing-app path, the CI log lines (spec, Verification).
