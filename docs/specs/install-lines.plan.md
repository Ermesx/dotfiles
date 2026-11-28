# Compact Install Lines Implementation Plan

**Goal:** `install.ps1` prints one line per bootstrap app instead of Scoop's output.
**Spec:** [`install-lines.md`](install-lines.md)

## Global Constraints

- `install.ps1` stays self-contained, 5.1-compatible, no `exit`, no `Import-Module`; `*.ps1` files are CRLF.
- `$initArgs` and `chezmoi init --apply $GITHUB_USERNAME @initArgs` lines unchanged.

## Task 1: `Install-BootstrapApp`

**Files:** modify `install.ps1`; create `tests/static/InstallBootstrap.Tests.ps1`.

- [ ] Write failing tests: success prints `✓ git` and no Scoop output; failure (stub sets `$global:LASTEXITCODE = 1`)
  throws, prints `✗ git` and the indented output; one `scoop install` call per app; no `exit`/`Import-Module` in the
  script.
- [ ] Run: `Invoke-Pester tests/static/InstallBootstrap.Tests.ps1` fails (function not found).
- [ ] Implement the function and the loop in `install.ps1`.
- [ ] Run the new file, then the whole `tests/static` suite: all pass.
- [ ] Commit `feat(install): one line per bootstrap app`.

## Review Focus

- Failure output must reach the user (tested: indented output on `✗`).
- Window must stay open under `iex` (tested: no `exit`, failure is `throw`).
- VM-only, not testable on the host: real Scoop output capture and a first run on a clean machine.
