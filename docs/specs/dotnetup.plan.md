# dotnetup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `packages.yaml` declares the .NET SDK channels, `dotnetup` installs them into one root for the user, and `Update-All` updates everything the file installs on Windows.

**Architecture:** A new global method `dotnetup` flows through the packages view to a new install script that calls only `dotnetup` commands; `dotnetup` itself sets up the PowerShell environment. The `PackageUpdates` module gets four update commands, two checks and `Update-All`, which is driven by one method-to-command map.

**Tech Stack:** chezmoi templates, PowerShell 7, Pester 6, the `StepProgress` module, `dotnetup` 0.3 preview.

**Spec:** [`dotnetup.md`](dotnetup.md); requirement (R), decision (D) and fact (F) numbers below refer to it. Issue [#86](https://github.com/Ermesx/dotfiles/issues/86), part 1.

## Global Constraints

- Branch `feat/86-dotnetup`, worktree `.claude/worktrees/feat-86-dotnetup`. Conventional Commits with a scope, trailer `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`. Never push to `develop`. The pull request says `Part of #86`, never `Fixes`: the issue stays open for part 2.
- Never run `chezmoi apply`, `install.ps1`, `dotnetup env set` or `dotnetup self update`, or any install or update command on the host. Host checks are Pester and template renders. Run chezmoi with `--source .`.
- Nothing decrypts in CI.
- `*.ps1`, `*.ps1.tmpl`, `*.psm1`, `*.psd1`: CRLF. Everything else: LF. Check with `git ls-files --eol <file>`.
- Code comments give the reason in words: no issue, R, D or F numbers. Descriptive variable names.
- No `Get-Command` guards in install scripts. No SDK version numbers in assertions about the real `packages.yaml` or a real install; mocked data may use them.
- **Changed in review on 2026-12-28.** The spec and the code are current; the tasks below are updated only in short:
  - One script `03-dotnet` replaces `02-dotnetup` and `03-dotnet-tools`, and also sets the user `PATH` and `DOTNET_ROOT` (R3 to R7).
  - `dotnet sdk check` replaces our own comparison with the release index, which is now read only for a new major version (R12).
  - Profile fragments set the certificate variables; `Invoke-WithEnvironment` is gone.
- Managed root: `%LOCALAPPDATA%\dotnetup\dotnet`. Executable: `~\.dotnetup\dotnetup.exe`.
- Baseline on `bc21087`: static 191 passed, unit 143 passed, 0 failed.
- Focused test run: `pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0.0; Invoke-Pester <file> -Output Detailed"`. For files under `tests/windows/PackageUpdates`, first prepend `home/readonly_Documents/PowerShell/Modules` (absolute path) to `$env:PSModulePath`, or the installed copy is tested.

## Review Focus

1. **A process started before the install** (the apply itself): the script sets `PATH` and `DOTNET_ROOT` for its own process, not only for the user (Task 2).
2. **`dotnetup env set` fails:** the script throws, the apply stops and the next one retries (Task 2).
3. **A download script that is not signed by Microsoft:** it is not run and the apply stops (Task 2).
4. **Release index or `dotnetup` unavailable:** the check throws, so the previous cache section stays; no false "up to date" (Task 3).
5. **An update command missing from the machine:** `Update-All` reports that method and runs the rest (Task 4).

---

### Task 1: Declare the method

**Files:**
- Modify: `home/.chezmoidata/packages.yaml`, `home/.chezmoitemplates/packages.tmpl`, `tests/static/StaticChecks.psm1` (`$script:AllowedMethods.global`)
- Rename: `home/dot_profile/tools/dotnet-sdk.ps1` → `dotnetup.ps1` (`git mv`, content unchanged)
- Test: `tests/static/View.Tests.ps1`, `InstallScripts.Tests.ps1`, `ProfileFragments.Tests.ps1`

**Interfaces:**
- Produces: view key `dotnetup` (string array of channels); label `dotnetup` in `tools` when that array is not empty.

- [ ] **Step 1: Write the failing test** in `View.Tests.ps1`, and replace the example `dotnet-sdk` with `nodejs` in the three test files (it is also an `sdk`-only Scoop app)

```powershell
It 'lists the .NET SDK channels and labels the tool, not the channels' {
    $sdk = Get-PackagesView -Source $root -Data @{ profiles = @('sdk') }
    $sdk.dotnetup | Should -Be @('lts', 'latest')
    $sdk.tools | Should -Contain 'dotnetup'
    $sdk.tools | Should -Not -Contain 'lts'

    $shell = Get-PackagesView -Source $root -Data @{ profiles = @('shell') }
    $shell.dotnetup | Should -BeNullOrEmpty
    $shell.tools | Should -Not -Contain 'dotnetup'
}

It 'leaves to the SDK what it contains' {
    foreach ($removed in 'dotnet-sdk', 'dotnet-core-uninstall', 'dotnet-dev-certs', 'dotnet-user-secrets') {
        $full.tools | Should -Not -Contain $removed
    }
}
```

- [ ] **Step 2: Run** `tests/static/View.Tests.ps1`. Expected: the two new tests fail.
- [ ] **Step 3: Implement.** In `packages.yaml` add `dotnetup: [lts, latest]` before `dotnet_tools` in `global.profiles.sdk`, remove the four items above, and add `dotnetup (dotnetup sdk install <channel>)` to the `global` methods comment. Allow `dotnetup` in the schema. In `packages.tmpl` append the label and update the comment that explains `tools`.
- [ ] **Step 4: Run** `View`, `Packages`, `InstallScripts` and `ProfileFragments` tests. Expected: all pass.
- [ ] **Step 5: Commit** `feat(packages): declare the .NET SDK channels under dotnetup`

### Task 2: Install the SDKs and the tools

**Files:**
- Create: `home/.chezmoiscripts/windows/run_onchange_before_03-dotnet.ps1.tmpl`, which replaces `03-dotnet-tools`
- Test: create `tests/static/Dotnetup.Tests.ps1`; modify `InstallScripts.Tests.ps1`, `tests/windows/Installed-Apps-Modules.Tests.ps1`

- [x] **Step 1: Write the failing tests:** the download runs only after the signature check; every channel and tool is rendered, SDKs first; the user `DOTNET_ROOT` is set after `dotnetup env set shell`; `PATH` stays unexpanded and the machine scope is never written; empty without `sdk`.
- [x] **Step 2: Write the script** in the flat style of the other numbered scripts (R3 to R7).
- [x] **Step 3: Add the post-apply tests:** channels tracked, installations valid, user variables set, and a new shell finds the managed `dotnet`.

### Task 3: Check for newer SDKs and uv tools

**Files:**
- Create in `home/readonly_Documents/PowerShell/Modules/PackageUpdates/private/`: `Get-DotnetSdkUpdates.ps1`, `Get-UvToolUpdates.ps1`
- Create: `home/dot_profile/tools/vscode.ps1`; modify `uv.ps1` there (the certificate variables)
- Modify in the module: `Read-PackageUpdatesCache.ps1`, `Write-PackageUpdatesCache.ps1`, `Update-PackageUpdatesCache.ps1`, `Check-Updates.ps1`
- Test: `tests/windows/PackageUpdates/Checks.Tests.ps1`, `Cache.Tests.ps1`, `CheckUpdates.Tests.ps1`

**Interfaces:**
- Produces: `Get-DotnetSdkUpdates` and `Get-UvToolUpdates`, without parameters, return rows `{ Name; Old; New }` and throw when their source is unavailable. Cache properties `DotnetSdks` and `UvTools`, JSON keys `dotnetSdks` and `uvTools`.

- [x] **Step 1: Write the failing tests:** SDK rows from `dotnet sdk check` in English and Polish; an old SDK whose newer version is installed gives no row; a new major version gives a row, a preview does not; uv rows; both checks throw when their tool fails; both cache sections survive a write and a read.
- [x] **Step 2: Implement** both checks (R12), the cache sections and the headers `__DOTNET SDKS__` and `__UV TOOLS__`.

### Task 4: Update commands and `Update-All`

**Files:**
- Create in `public/`: `Update-DotnetSdks.ps1`, `Update-UvTools.ps1`, `Update-YaziPlugins.ps1`, `Update-VSCodeExtensions.ps1`, `Update-All.ps1`; in `private/`: `Get-UpdateCommands.ps1`, `Invoke-BulkUpdate.ps1`
- Modify: `PackageUpdates.psd1` (`FunctionsToExport`, `Description`), `Invoke-PackageUpdateLoop.ps1`, `Update-Apps.ps1`, `home/dot_profile/check-updates.ps1.tmpl`
- Test: `tests/windows/PackageUpdates/Update.Tests.ps1`; create `tests/static/UpdateCoverage.Tests.ps1`

**Interfaces:**
- Consumes: the checks from Task 3.
- Produces:
  - `Get-UpdateCommands -> [ordered]` method name → command name.
  - `Invoke-BulkUpdate([string]$Title, [string[]]$Items, [scriptblock]$Action, [string]$Section, [scriptblock]$Check)`: `Invoke-ProgressSteps -Verb Updated`; with a section, stores the rows `$Check` returns afterwards and leaves the section alone if `$Check` throws.
  - `$script:UpdateFailed`: set to `$true` by `Invoke-BulkUpdate`, `Invoke-PackageUpdateLoop` and `Update-Apps` on any failed or left item.
  - `$Global:PackageUpdatesDeclared.Methods`: the methods with a selected item.
  - `Update-All([hashtable]$Declared = $Global:PackageUpdatesDeclared)`.

- [ ] **Step 1: Write the failing unit tests** in `Update.Tests.ps1`, each asserting the recorded native calls:
  - `updates dotnetup, then all SDKs in one call`: `self update --no-progress`, `update --no-progress`, in this order, and the second also runs when the first fails.
  - `keeps what is still outdated in the cache`: after `Update-DotnetSdks`, `DotnetSdks` holds the rows the check returns.
  - `upgrades all uv tools`: `tool upgrade --all`.
  - `upgrades yazi plugins`: `pkg upgrade`.
  - `updates VS Code extensions`: `--update-extensions`.
  - For `Update-All`, with every `Update-*` command mocked: `runs the selected methods in order`, `skips a method that is not selected`, `continues after a command throws and names the method at the end` (`Write-Red` with `Not everything was updated: dotnetup`), `names a method whose item failed without throwing` (the mock sets `$script:UpdateFailed`), `says nothing at the end when all succeeded`.
- [ ] **Step 2: Write the failing static tests** in `UpdateCoverage.Tests.ps1`. Add `Get-AllowedMethod([string]$Platform)` to `StaticChecks.psm1` and export it; dot-source `Get-UpdateCommands.ps1`.

```powershell
It 'has an update command for every method installed on Windows' {
    # A distro name, not a version: its packages are updated inside it
    $exceptions = @('wsl')
    $methods = @(Get-AllowedMethod global) + @(Get-AllowedMethod windows)
    @((Get-UpdateCommands).Keys) + $exceptions | Sort-Object | Should -Be ($methods | Sort-Object)
}

It 'orders apps first and SDKs before the .NET tools' {
    @((Get-UpdateCommands).Keys) |
        Should -Be @('scoop', 'modules', 'dotnetup', 'dotnet_tools', 'uv_tools', 'yazi_plugins', 'vscode_extensions')
}

It 'exports every update command' {
    foreach ($command in (Get-UpdateCommands).Values) { $manifest.FunctionsToExport | Should -Contain $command }
    $manifest.FunctionsToExport | Should -Contain 'Update-All'
}

It 'declares the selected methods for Update-All' {
    # Evaluates only the hashtable of the rendered fragment, not its timer
    @((Get-RenderedDeclaration).Methods | Sort-Object) | Should -Be @((Get-UpdateCommands).Keys | Sort-Object)
    (Get-RenderedDeclaration @{ profiles = @('shell') }).Methods | Should -Not -Contain 'dotnetup'
}
```

  `Get-RenderedDeclaration([hashtable]$Data)` is a helper in this test file: it renders `check-updates.ps1.tmpl`, finds the first `HashtableAst` with the parser and returns its `SafeGetValue()`.

- [ ] **Step 3: Run** both files. Expected: the new tests fail.
- [ ] **Step 4: Implement.** `Update-All` sets `$script:UpdateFailed = $false` before each command, calls it in `try`/`catch`, and prints the text of a caught error with `Write-Red`. It passes `-Declared` only to `Update-Apps` and `Update-Modules`. The fragment renders `Methods` from an explicit list of the seven keys, keeping those whose list in the view is not empty; the static test above catches a missing one.
- [ ] **Step 5: Run** both files, `ProfileFragments` and the rest of `tests/windows/PackageUpdates`. Expected: all pass.
- [ ] **Step 6: Commit** `feat(updates): update everything packages.yaml installs with Update-All`

### Task 5: Decision record and documentation

**Files:**
- Create: `docs/adr/0006-dotnet-sdks-via-dotnetup.md`
- Modify: `docs/packages.md`, `docs/chezmoi.md`, `docs/architecture.md`, `docs/testing.md`, `ReadMe.md`, `AGENTS.md`, `.claude/agents/docs-sync.md`
- Test: `tests/static/Docs.Tests.ps1` (existing link check)

- [ ] **Step 1: Write ADR-0006** in the shape of ADR-0004, short: one root for several SDKs; engine, channels, and mode `shell` with its limit for IDEs started from the Start menu; options (`dotnetup`, several Scoop SDK apps, `dotnet-install.ps1`); trust in the signed download script; accepted preview risk; `dotnetup` updates itself, an exception to ADR-0003.
- [ ] **Step 2: Update the other documents.**
  - `packages.md`: the method row, the view key, the `sdk` glossary row, on-demand SDKs and runtimes, how to start the IDEs (F10), a link to the ADR.
  - `chezmoi.md`: `03-dotnet-tools` takes its environment from `dotnetup env script`; the module's command list.
  - `architecture.md`: six numbered scripts; `Update-All`. `testing.md`: the new mocks.
  - `ReadMe.md` and the rule in `AGENTS.md`: `Update-All` updates installed software; chezmoi still pins nothing.
  - `docs-sync.md`: method `dotnetup` has Install Type `.NET SDK` and comes before `dotnet_tools`.
- [ ] **Step 3: Regenerate the package table** with the `docs-sync` agent. Expected in `ReadMe.md`: four rows removed, `lts` and `latest` added, no other row changed.
- [ ] **Step 4: Run** `tests/static/Docs.Tests.ps1`, and `rg "dotnet-sdk\b|dotnet-core-uninstall" home docs/*.md ReadMe.md AGENTS.md`. Expected: tests pass; no hits.
- [ ] **Step 5: Commit** `docs(packages): record dotnetup and Update-All`

### Task 6: Full verification

- [ ] **Step 1: Run** `pwsh tests/run-static-tests.ps1` and `pwsh tests/run-unit-tests.ps1` in parallel. Expected: 0 failed, both counts above the baseline.
- [ ] **Step 2: Run** `gitleaks detect` and `git ls-files --eol` on the changed files. Expected: no leaks; line endings as in Global Constraints.
- [ ] **Step 3: Push the branch and open a draft pull request** to `develop`: `Part of #86`, and the warning not to run `chezmoi update` on an existing machine before its Scoop SDKs are removed. Expected: `tests` and `ci` pass (A1).
- [ ] **Step 4: VM**, on the pushed branch: `cd tests; vagrant up dotfiles-windows`, then `C:\vagrant\run-tests.ps1 -BRANCH feat/86-dotnetup`. Check A2 to A6 of the spec and record in the pull request what `code --update-extensions` and `ya pkg upgrade` return. The pull request stays a draft until this passes.
