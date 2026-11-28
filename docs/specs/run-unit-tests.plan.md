# run-unit-tests.ps1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox syntax.

**Goal:** One script runs all host-side tests.

**Spec:** [`run-unit-tests.md`](run-unit-tests.md)

## Global Constraints

- Branch `feat/64-run-unit-tests` off `develop`; Conventional Commits with a scope; the last commit carries `Closes #64`.
- `*.ps1` CRLF, `*.md` LF. No tool-existence guards. No issue numbers in code comments. Pester 6 only.
- Test command: `pwsh -NoProfile -Command 'Import-Module Pester -MinimumVersion 6.0.0; Invoke-Pester tests/static/RunUnitTests.Tests.ps1 -Output Detailed'`

## Review Focus

1. A root `*.Tests.ps1` in `tests/windows` must not be selected (post-apply checks).
2. A new subfolder must be selected without any edit.
3. The `-Output` default is `Detailed`; `-CI` is a switch.

---

### Task 1: Script

**Files:** Create `tests/run-unit-tests.ps1` (params `[string]$Output = 'Detailed'`, `[switch]$CI`; no helper
function and no test of its own, see D6).

- [ ] Implement it; run it from the repo root and from `tests/`; add a scratch folder under `tests/windows` and see
  it picked up.
- [ ] Commit `feat(tests): run-unit-tests.ps1 runs the host-side tests`.

### Task 2: CI and docs

**Files:** Modify `.github/workflows/ci.yml`, `docs/testing.md`, `AGENTS.md`

- [ ] CI step runs `./tests/run-unit-tests.ps1 -CI`; docs commands use the script.
- [ ] Run `tests/static` (doc links) green. Commit `docs(tests): use run-unit-tests.ps1`.

### Task 3: Verify

- [ ] Run the script from the repo root and from `tests/`: same counts. Add a scratch folder: picked up.
