# Spec: Compact install lines for the bootstrap apps in `install.ps1`

Issue: [#65](https://github.com/Ermesx/dotfiles/issues/65) · Status: Draft · Date: 2026-11-28 ·
Plan: [`install-lines.plan.md`](install-lines.plan.md)

## Intent

`install.ps1` installs `git`, `chezmoi` and `pwsh` with one `scoop install @apps` call, so Scoop's full output opens
the first apply and fills the CI log. The goal is one line per app (`✓ git`) and the tool's full output only when an
app fails.

## Goals, non-goals, anti-goals

| | |
|---|---|
| **Goals** | `► Installing git, chezmoi, pwsh` followed by one `✓ <app>` line per app. A failed app shows `✗ <app>` and Scoop's captured output, then stops the bootstrap |
| **Non-goals** | Progress bar, live line, timing, "already present" counting, summary. The Scoop installer step (`get.scoop.sh`). Changes to `tests/run-tests.ps1` |
| **Anti-goals** | Hiding a failure. Closing the user's window on failure. A module, download or import in `install.ps1` |

## Facts

- The script has no checkout next to it on a first run, and `git` is one of the apps, so the `StepProgress` module of
  #62 cannot be used. The function is inline and only mirrors its plain-mode format, without the timing.
- It runs inside the user's session (`iex`) and must work on Windows PowerShell 5.1: no `exit`, failure is `throw`.
- `scoop install` with several apps exits 0 even if one failed; with one app per call a non-zero exit code is reliable.
  Scoop's errors are `Write-Host`, so they are captured with `*>&1`.
- The static `--no-tty` test matches the `$initArgs` and `chezmoi init --apply` lines; they stay as they are.

## Requirements

- **R1** A function `Install-BootstrapApp [string]$Name` in `install.ps1` runs `scoop install $Name` with all output
  captured. On exit code 0 it prints `✓ <Name>` (green mark). Otherwise it prints `✗ <Name>` (red mark), the captured
  output indented by four spaces, and `throw`s.
- **R2** The apps loop calls it once per app; the header line stays `► Installing git, chezmoi, pwsh`.
- **R3** No `exit` and no `Import-Module` in `install.ps1`. The rest of the script is unchanged.

## Decisions (my calls)

| # | Decision | Why |
|---|---|---|
| D1 | No new automated test (owner decision in the PR review) | A short function whose real behaviour (Scoop output, exit codes) a stub cannot prove. It is verified on the VM and in the CI log; the existing `--no-tty` static test still covers the lines around it |
| D2 | The thrown message names the app: `Installing '<app>' failed (scoop exit code <n>)` | The output above it already carries the reason |
| D3 | The `✓`/`✗` marks are written with `[char]` code points | `install.ps1` is downloaded and run through `iex` on 5.1; a file without BOM would be misread there |

## Verification

On the VM: a first run shows `► Installing git, chezmoi, pwsh` and one `✓` line per app. A temporary, uncommitted edit with a non-existent app name shows `✗ <app>` with Scoop's output and stops before `chezmoi init`; through `iex (irm …)` the console stays open. CI log: the same three lines in the "Apply dotfiles with install.ps1" step. Host: `tests/static` stays green.
