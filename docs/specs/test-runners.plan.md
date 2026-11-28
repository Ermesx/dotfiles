# Test runner scripts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox syntax.

**Goal:** One short script per test job (spec: [`test-runners.md`](test-runners.md)).

## Global Constraints

- Branch `feat/64-run-unit-tests` off `develop`; Conventional Commits with a scope; the last commit carries `Closes #64`.
- `*.ps1` CRLF, `*.md` LF. No helper functions, no error handling, no tool guards. No issue numbers in code comments.

### Task 1: Scripts

**Files:** `tests/run-unit-tests.ps1`, `tests/run-static-tests.ps1`; no parameters, `-Output Detailed -CI` fixed
in the `Invoke-Pester` call. The unit script sets the process-scope `PSModulePath` prefix and runs every subfolder of `tests/windows`;
the static script runs `tests/static`.

- [ ] Run each from the repo root and from `tests/`: same counts. Add a scratch folder under `tests/windows`: the unit script picks it up.

### Task 2: CI and docs

**Files:** `.github/workflows/ci.yml`, `docs/testing.md`, `AGENTS.md`

- [ ] CI: steps "Static tests" and "Unit tests". Docs: one row per script. Run the script for `tests/static` (doc links) green.
