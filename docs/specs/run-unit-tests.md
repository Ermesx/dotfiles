# Spec: One command to run the host-side tests

Issue: [#64](https://github.com/Ermesx/dotfiles/issues/64) · Status: Accepted · Date: 2026-11-28 ·
Plan: [`run-unit-tests.plan.md`](run-unit-tests.plan.md)

## Goal

`pwsh tests/run-unit-tests.ps1` runs every host-side test (static and unit) in one `Invoke-Pester` call, from any
current directory, against the working copy's modules. CI calls the same script.

## Problem

The host-side run is a long hand-written command repeated in `docs/testing.md`, `AGENTS.md` and `ci.yml`. It works
only from the repo root, and every new test folder has to be added to `ci.yml` by hand (`StepProgress` was missed
once). `tests/execute-pester.ps1` is not a substitute: it runs all of `tests/windows` after `apply` and loads the
installed modules.

## Decisions

- **D1 Selection.** `tests/static` plus every subfolder of `tests/windows`, found at run time. The `*.Tests.ps1`
  files directly in `tests/windows` are post-apply checks and are never included. A new folder needs no other edit.
- **D2 Root.** Taken from `$PSScriptRoot`; the current directory is irrelevant.
- **D3 Working copy.** The source module folder (`home/readonly_Documents/PowerShell/Modules`) is prepended to
  `PSModulePath` in the script's own process only.
- **D4 Parameters.** `-Output` (default `Detailed`) and switch `-CI`, both passed to `Invoke-Pester`. Nothing else;
  filtering by name or tag waits until it is needed.
- **D5 Pester.** The script imports Pester 6 and, when it is missing, fails with the `Install-Module` command. It
  installs nothing.
- **D6 Testability.** The selection is a function (`Get-UnitTestPath`) in the script, so a static test can run it
  against a `TestDrive:` fixture. A test never runs the script itself: it would run the suite recursively.

## Changes

| File | Change |
|---|---|
| `tests/run-unit-tests.ps1` | New |
| `tests/static/RunUnitTests.Tests.ps1` | New: selection, parameters, `PSModulePath` prefix |
| `.github/workflows/ci.yml` | "Static and unit tests" step calls the script with `-CI`; the Pester install and "Post-apply tests" stay |
| `docs/testing.md`, `AGENTS.md` | Commands use the script |

## Not in scope

`tests/execute-pester.ps1` and `tests/run-tests.ps1` (the VM flow).

## Acceptance

- Same set of tests and result from the repo root and from `tests/`.
- A new folder under `tests/windows/` is run by the script and by CI with no other edit.
- A failing test still fails the CI step (`-CI`).
- Tests load the modules from the working copy, not `~/Documents`.

## Risks

- The set CI runs is now whatever exists under `tests/windows/*/`; a folder holding post-apply tests would break the
  pre-apply step. Convention (`docs/testing.md`): subfolders are host-side, root files are post-apply.
