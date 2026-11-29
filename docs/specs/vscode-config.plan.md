# VS Code Settings and Extensions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Declare VS Code extensions in `packages.yaml`, install them with a numbered install script, and manage the
user `settings.json` and `keybindings.json` in the Scoop `persist` folder.

**Architecture:** A new Windows method `vscode_extensions` flows through the existing packages view (no view change:
the view picks up any list method). A new script `04-vscode-extensions` installs the selection through
`StepProgress`, the shape of `03-dotnet-tools`. `settings.json` and `keybindings.json` are plain chezmoi targets under
`home/scoop/persist/vscode/`.

**Tech Stack:** chezmoi templates, PowerShell 7, Pester 6, the `StepProgress` module, VS Code CLI (`code`).

**Spec:** [`docs/specs/vscode-config.md`](vscode-config.md) (R1–R11, D1–D9)

## Global Constraints

- Branch `feat/69-vscode-config` off `develop` (already created). Conventional Commits with a scope; the last commit
  carries `Fixes #69`. Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Run chezmoi with `--source .` from the worktree root. Never `chezmoi apply` or `install.ps1` on the host;
  `managed`, `status`, `diff`, `execute-template`, `add` (into this working copy) are allowed.
- Line endings: `*.ps1.tmpl` **CRLF**; `*.md`, `*.yaml`, `*.json` **LF**.
- Extension ids are lower case, exactly as listed in spec R1; no version pins, no `--force`.
- No `Get-Command` guards in scripts: the selection guarantees VS Code (it is in `base`).
- Code comments state reasons in words; no issue or R/D numbers in comments.
- No decryption anywhere; nothing account-specific in committed files.

## Review Focus

1. **Same-apply PATH:** VS Code installed by `01-scoop` in this very apply has `code` only in the user registry
   `PATH`. Without the reload, `04` fails on a fresh machine. Owned by Task 2, Step 1 (assert the reload line).
2. **Pick profile label:** `anthropic.claude-code` must be installed only when picked in `ai`, and its label is the
   whole id (no `/`). Owned by Task 1, Step 1 and Task 2, Step 1.
3. **Empty selection renders nothing:** a view without `vscode_extensions` items must render a whitespace-only
   script, otherwise chezmoi runs an `Invoke-ProgressSteps` with no items. Owned by Task 2, Step 1.
4. **Case of ids:** `code --list-extensions` prints lower case; the presence check (`-in`) is case-insensitive, so a
   mixed-case id would still work, but the YAML, the ReadMe rows and the VM check must all read the same id. Owned
   by Task 1, Step 1 (all ids match `^[a-z0-9-]+\.[a-z0-9-]+$`).
5. **Runtime state leaking into the source:** only `settings.json` and `keybindings.json` may be managed under `scoop/persist/vscode`.
   Owned by Task 3, Step 4.

---

### Task 1: `vscode_extensions` method and the extension lists

**Files:**
- Modify: `home/.chezmoidata/packages.yaml` (windows methods comment; `vscode_extensions` in `base`, `sdk`,
  `containers`, `ai`)
- Modify: `tests/static/StaticChecks.psm1:175-179` (`$script:AllowedMethods.windows`)
- Modify: `docs/packages.md` (*Methods* table, row from spec R4, after the `wsl` row)
- Modify: `.claude/agents/docs-sync.md` (Install Type, method order, Name rule; spec R5)
- Modify (via agent): `ReadMe.md` package table
- Test: `tests/static/View.Tests.ps1`, `tests/static/Packages.Tests.ps1`, `tests/static/NewPicks.Tests.ps1`

**Interfaces:**
- Produces: view key `vscode_extensions` (array of lower-case ids), consumed by Task 2.

- [ ] **Step 1: Write the failing tests** in `tests/static/View.Tests.ps1`:

```powershell
It 'puts extensions in the profile of their tool' {
    (Get-PackagesView -Source $root -Data @{ profiles = @('sdk') }).vscode_extensions |
        Should -Contain 'ms-dotnettools.csdevkit'
    $shell = Get-PackagesView -Source $root -Data @{ profiles = @('shell') }
    $shell.vscode_extensions | Should -Contain 'ms-vscode.powershell'
    $shell.vscode_extensions | Should -Not -Contain 'ms-dotnettools.csdevkit'
}

It 'installs the Claude Code extension only when picked' {
    (Get-PackagesView -Source $root -Data @{ profiles = @('ai'); picks = @{ ai = @('claude-code') } }).vscode_extensions |
        Should -Not -Contain 'anthropic.claude-code'
    (Get-PackagesView -Source $root -Data @{ profiles = @('ai'); picks = @{ ai = @('anthropic.claude-code') } }).vscode_extensions |
        Should -Contain 'anthropic.claude-code'
}
```

  and in `tests/static/Packages.Tests.ps1`, `Describe 'packages.yaml schema'`:

```powershell
It 'writes VS Code extension ids in lower case' {
    $ids = @($packages.windows.profiles.PSObject.Properties.Value | ForEach-Object { $_.vscode_extensions } | Where-Object { $_ })
    $ids.Count | Should -BeGreaterThan 0
    $ids | ForEach-Object { $_ | Should -MatchExactly '^[a-z0-9-]+\.[a-z0-9-]+$' }
}
```

  and update the fixtures in `tests/static/NewPicks.Tests.ps1`, because `ai` gains the label
  `anthropic.claude-code` (pick labels are collected from every method, `home/.chezmoi.toml.tmpl`):
  - *renders nothing when nothing is pending*, second case: `offered.ai = @('claude-code', 'anthropic.claude-code')`.
  - *lists new items per profile*: the `ai` line becomes
    `"(?m)^Write-Host '    ai:   claude-code, anthropic\.claude-code'\s*$"` (labels come in method order, `scoop`
    before `vscode_extensions`).

- [ ] **Step 2: Run to verify they fail.**
  Run: `Invoke-Pester -Path tests/static/View.Tests.ps1, tests/static/Packages.Tests.ps1, tests/static/NewPicks.Tests.ps1 -Output Detailed`
  Expected: the three new tests and the changed `ai` line FAIL; the rest pass, except *lists new items per
  profile*, which already fails on `develop` on the `►` line (console encoding, unrelated; leave it).
- [ ] **Step 3: Add the lists to `packages.yaml`** exactly as spec R1, each as a block list after the profile's
  existing methods (`ai`: flow style `vscode_extensions: [anthropic.claude-code]` like `scoop: [claude-code]`).
  Extend the windows methods comment with `, vscode_extensions (code --install-extension)`.
- [ ] **Step 4: Allow the method** — `windows = @('scoop', 'modules', 'wsl', 'vscode_extensions')`.
- [ ] **Step 5: Run the tests to verify they pass.** Same command as Step 2. Expected: all PASS, including
  `accepts the repo packages`.
- [ ] **Step 6: Docs** — add the spec R4 row to `docs/packages.md`; edit `.claude/agents/docs-sync.md` per R5.
- [ ] **Step 7: Run the `docs-sync` agent.** Expected: 11 new ReadMe rows with Install Type `VS Code extension`,
  Name the plain id, profiles `base` (6), `sdk` (2), `containers` (2), `ai` (1); no other ReadMe diff.
- [ ] **Step 8: Commit** — `feat(packages): declare VS Code extensions per profile (#69)`.

### Task 2: Install script `04-vscode-extensions`

**Files:**
- Create: `home/.chezmoiscripts/windows/run_onchange_before_04-vscode-extensions.ps1.tmpl` (CRLF)
- Modify: `tests/windows/Installed-Apps-Modules.Tests.ps1` (new context)
- Test: `tests/static/InstallScripts.Tests.ps1`

**Interfaces:**
- Consumes: view key `vscode_extensions` (Task 1); `Invoke-ProgressSteps -Title -Items -IsPresent -Action` and
  `Get-ProgressExitCode` from `StepProgress`.

- [ ] **Step 1: Write the failing tests** in `tests/static/InstallScripts.Tests.ps1`,
  `Describe 'install scripts follow the selection'`:

```powershell
It 'installs the VS Code extensions of the selection' {
    $out = Get-RenderedScript 'run_onchange_before_04-vscode-extensions.ps1.tmpl' -Data @{ profiles = @('shell') }

    $out | Should -Match "(?m)^\s*'ms-vscode\.powershell'\s*$"
    $out | Should -Not -Match "'ms-dotnettools\.csdevkit'"
    $out | Should -Not -Match "'anthropic\.claude-code'"
    $out | Should -Match "GetEnvironmentVariable\('PATH', 'User'\)"
    $out | Should -Match 'code --install-extension'
}

It 'ignores CI for the VS Code extensions' {
    $data = @{ profiles = @('sdk') }
    Get-RenderedScript 'run_onchange_before_04-vscode-extensions.ps1.tmpl' -Data $data |
        Should -Be (Get-RenderedScript 'run_onchange_before_04-vscode-extensions.ps1.tmpl' -Data $data -NoCi)
}
```

  plus a fixture-free empty-render check: render the template with `chezmoi execute-template` over an input that
  sets the view to none — simplest form: assert the template starts with
  `{{- $v := includeTemplate "packages.tmpl" . | fromJson -}}` followed by `{{- if $v.vscode_extensions }}`
  (`Get-Content -Raw` of the source file, `Should -Match`). The repo YAML always has `base` items, so an empty view
  cannot be reached through `-Data`.
- [ ] **Step 2: Run to verify they fail.**
  Run: `Invoke-Pester -Path tests/static/InstallScripts.Tests.ps1 -Output Detailed`
  Expected: the new tests FAIL (template not found).
- [ ] **Step 3: Create the script** with the structure of `run_onchange_before_03-dotnet-tools.ps1.tmpl`:
  guard `{{- if $v.vscode_extensions }}`; import `StepProgress` from `$env:CHEZMOI_SOURCE_DIR`; reload
  `$env:PATH` from User + Machine (comment: the Scoop manifest adds VS Code's `bin` to the user `PATH`, which this
  process started before the install does not see); `$installed = @(code --list-extensions)`;
  `Invoke-ProgressSteps -Title 'Installing VS Code extensions'`, items rendered with `| squote`,
  `-IsPresent { param($id) $id -in $installed }`, `-Action { param($id) code --install-extension $id }`;
  `exit (Get-ProgressExitCode $result)`. Save as CRLF.
- [ ] **Step 4: Run the tests to verify they pass.** Same command as Step 2, then
  `chezmoi --source . managed --include=scripts | Select-String vscode-extensions`
  Expected: PASS; one line `.chezmoiscripts/windows/04-vscode-extensions.ps1` (phase parsed, prefixes stripped).
- [ ] **Step 5: VM check** — add to `Installed-Apps-Modules.Tests.ps1`: in `BeforeDiscovery`
  `$extensions = @($view.vscode_extensions | Where-Object { $_ })`; in `BeforeAll`
  `$installedExtensions = @(try { code --list-extensions } catch { })`; and
  `Context 'VS Code extensions' { It 'should have installed <_>' -ForEach $extensions { $installedExtensions | Should -Contain $_ } }`.
  Not run on the host (VM layer, `docs/testing.md`).
- [ ] **Step 6: Commit** — `feat(install): install VS Code extensions from the selection (#69)`.

### Task 3: Managed `settings.json`, `keybindings.json` and docs

**Files:**
- Create: `home/scoop/persist/vscode/data/user-data/User/settings.json`
- Create: `home/scoop/persist/vscode/data/user-data/User/keybindings.json`
- Modify: `docs/chezmoi.md` (new section *VS Code*, after *Encryption*)
- Modify: `docs/architecture.md` (*Capabilities* row)

**Interfaces:**
- Consumes: nothing from Tasks 1–2 besides names used in the docs (`vscode_extensions`, `04-vscode-extensions`).

- [ ] **Step 1: Create the host `keybindings.json`** with VS Code closed (it may rewrite the file on exit):
  `[System.IO.File]::WriteAllText("$HOME/scoop/persist/vscode/data/user-data/User/keybindings.json", "[]`n")`.
  Only if the file does not exist yet; if VS Code created one meanwhile, add that file as it is.
- [ ] **Step 2: Add both files** —
  `chezmoi --source . add $HOME/scoop/persist/vscode/data/user-data/User/settings.json $HOME/scoop/persist/vscode/data/user-data/User/keybindings.json`.
  Expected: both files under `home/scoop/persist/vscode/data/user-data/User/`, no `readonly_`, no `.tmpl`.
- [ ] **Step 3: Verify identity and LF.**
  Run: `chezmoi --source . status; chezmoi --source . diff` → nothing for `scoop/persist/vscode`.
  Run: `(Get-Content -Raw home/scoop/persist/vscode/data/user-data/User/<file>) -match "`r"` → `False` for both.
- [ ] **Step 4: Verify scope.**
  Run: `chezmoi --source . managed | Select-String 'scoop/persist/vscode'`
  Expected: the parent directories and `.../User/settings.json`, `.../User/keybindings.json`; no `argv.json`, `extensions`, `globalStorage`,
  `History`, `workspaceStorage`, `sync`.
- [ ] **Step 5: Docs** — `docs/chezmoi.md` *VS Code* section with the three points of spec R8;
  `docs/architecture.md` row per spec R9. Then `Invoke-Pester -Path tests/static/Docs.Tests.ps1` → PASS (links).
- [ ] **Step 6: Commit** — `feat(chezmoi): manage VS Code settings and key bindings (#69)`.

### Task 4: Full checks and closing

**Files:**
- Modify: `docs/specs/vscode-config.md` (Status → Implemented)

- [ ] **Step 1: Full static and unit suites.**
  Run: `pwsh tests/run-static-tests.ps1; pwsh tests/run-unit-tests.ps1`
  Expected: all PASS, except the known `NewPicks.Tests.ps1:37` failure that is also red on `develop`; record it in
  the PR description, do not fix it here.
- [ ] **Step 2: Secret scan.** `gitleaks detect --source . --log-opts "develop..HEAD"` → no leaks.
- [ ] **Step 3: Scope check.** `git diff develop --stat` lists only files named in this plan plus `ReadMe.md`.
- [ ] **Step 4: Set Status to Implemented, commit** — `docs(specs): VS Code config implemented (Fixes #69)`.
- [ ] **Step 5: VM run (user)** — `cd tests; vagrant up dotfiles-windows`, then in the VM
  `C:\vagrant\run-tests.ps1 -BRANCH feat/69-vscode-config`; the *VS Code extensions* context must be green.
