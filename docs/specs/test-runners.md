# Spec: One script per test job

Issue: [#64](https://github.com/Ermesx/dotfiles/issues/64) · Status: Accepted · Date: 2026-11-28 ·
Plan: [`test-runners.plan.md`](test-runners.plan.md)

## Goal

Each test job has one short script in `tests/`, runnable from any current directory by hand and by CI:

| Script | Job |
|---|---|
| `execute-pester.ps1` (exists, narrowed) | After `apply`: what chezmoi installed still works |
| `run-unit-tests.ps1` (new) | Unit tests of the modules and admin scripts, against the working copy |
| `run-static-tests.ps1` (new) | Static tests in `tests/static` |

## Problem

The host-side run is a long hand-written command repeated in `docs/testing.md`, `AGENTS.md` and `ci.yml`. It works
only from the repo root, and every new test folder has to be added to `ci.yml` by hand (`StepProgress` was missed
once). `execute-pester.ps1` is not a substitute: it runs all of `tests/windows` after `apply` and loads the installed
modules.

## Decisions

- **D1 Three scripts, one responsibility each.** Static and unit tests are different layers with different
  inputs; CI gets one step (one summary, one result) per layer, and a person runs the layer they changed. Combining
  them in one script was rejected by the owner.
- **D2 Unit selection.** Every subfolder of `tests/windows`, found at run time; a new folder needs no other edit. The
  `*.Tests.ps1` files directly in `tests/windows` are post-apply checks and belong to `execute-pester.ps1`.
- **D3 Working copy.** The unit script prepends `home/readonly_Documents/PowerShell/Modules` (found from
  `$PSScriptRoot`) to `PSModulePath` in its own process; without it the installed copy would be tested. The static
  tests load from the source and need no prefix.
- **D4 No parameters.** Nothing in CI or in daily use needs one. `-Output Detailed` and `-CI` are fixed inside the
  scripts: without `-CI` a failed test would exit 0 and leave the CI step green. Filtering by name or tag waits until
  it is needed.
- **D5 Minimal.** Each script is `Import-Module Pester -MinimumVersion 6.0.0` plus one `Invoke-Pester`: no helper
  function, no error handling, no install hint. A missing Pester 6 fails at the import.
- **D6 No test of its own.** A test that runs a runner would run the suite recursively, and a test of its text only
  repeats it; the scripts are verified by running them.
- **D8 No CI edit when tests change.** CI steps contain only the script call; every path lives in the scripts,
  built from `$PSScriptRoot`. Static takes `tests/static` whole, unit takes every subfolder of `tests/windows`, and
  `execute-pester.ps1` takes the `*.Tests.ps1` files directly in `tests/windows` by glob (it replaces the three
  file names that were listed in `ci.yml`) and runs with `-CI`. On the VM it therefore no longer re-runs the unit
  subfolders against the installed modules, which it did when it ran all of `tests/windows`; they are covered by the
  unit script.
- **D7 Independent.** The scripts do not call each other.

## Changes

| File | Change |
|---|---|
| `tests/run-unit-tests.ps1`, `tests/run-static-tests.ps1` | New |
| `.github/workflows/ci.yml` | "Static and unit tests" becomes two steps, "Static tests" and "Unit tests", with no arguments; "Post-apply tests" calls `./tests/execute-pester.ps1` instead of listing files |
| `tests/execute-pester.ps1` | Globs the post-apply files, adds `-CI` |
| `docs/testing.md`, `AGENTS.md` | One row per script |

## Not in scope

`run-tests.ps1` (the VM flow) is unchanged. Having `execute-pester.ps1` also call the unit
script is a possible follow-up, not part of this.

## Acceptance

- Each new script gives the same result from the repo root and from `tests/`.
- A new folder under `tests/windows/` is run by the unit script and by CI with no other edit.
- A failing test gives a non-zero exit, so it fails its CI step.
- Unit tests load the modules from the working copy, not `~/Documents`.

## Risks

- The set CI runs is whatever exists under `tests/windows/*/`; a folder holding post-apply tests would break the
  pre-apply step. Convention (`docs/testing.md`): subfolders are host-side, root files are post-apply.
