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
- **Changed on 2026-12-28, after Tasks 1 to 5:** `02-dotnetup` also sets the user `PATH` and `DOTNET_ROOT` (D1, R6). Task 2 below describes the first version; the code and the spec are current.
- Parallel agents share this worktree: each edits only the files of its task, none commits. The coordinator reviews, runs the tests and commits.
- Managed root: `%LOCALAPPDATA%\dotnetup\dotnet`. Executable: `~\.dotnetup\dotnetup.exe`.
- Baseline on `bc21087`: static 191 passed, unit 143 passed, 0 failed.
- Focused test run: `pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0.0; Invoke-Pester <file> -Output Detailed"`. For files under `tests/windows/PackageUpdates`, first prepend `home/readonly_Documents/PowerShell/Modules` (absolute path) to `$env:PSModulePath`, or the installed copy is tested.

## Review Focus

1. **A shell without a profile** (install scripts, CI steps): the .NET tools script gets its variables from `dotnetup env script`, not from the caller (Task 2).
2. **`dotnetup env set` fails:** the script exits 1, the apply stops and the next one retries (Task 2, through `StepProgress`).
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

### Task 2: Install the SDKs

**Files:**
- Create: `home/.chezmoiscripts/windows/run_onchange_before_02-dotnetup.ps1.tmpl`
- Modify: `run_onchange_before_03-dotnet-tools.ps1.tmpl`
- Test: create `tests/static/Dotnetup.Tests.ps1`; modify `InstallScripts.Tests.ps1`, `tests/windows/Installed-Apps-Modules.Tests.ps1`

**Interfaces:**
- Consumes: view key `dotnetup`.
- Produces, inside the rendered script: `Assert-MicrosoftSignature([string]$Path)`, which throws or returns nothing.

- [ ] **Step 1: Write the failing tests** in `Dotnetup.Tests.ps1`. `BeforeAll` renders the script with `profiles = @('sdk')` and defines the function from it, taken out with the PowerShell parser (`FunctionDefinitionAst`), so the shipped code is what runs.

```powershell
It 'rejects a script without a valid signature' {
    Set-Content "$TestDrive\unsigned.ps1" 'exit 0'
    { Assert-MicrosoftSignature "$TestDrive\unsigned.ps1" } | Should -Throw '*signature*'
}

It 'installs channels without prompts' {
    $rendered | Should -Match 'sdk install \$\w+ --interactive false --no-progress'
}

It 'leaves the environment to dotnetup, in the mode without elevation' {
    $rendered | Should -Match 'env set shell --shell pwsh'
    $rendered | Should -Not -Match 'SetEnvironmentVariable|HKCU|MSBuildSDKsPath|everywhere'
}

It 'gives the .NET tools script the environment of dotnetup' {
    $tools = (Get-RenderedTemplate -Source $root -Path $toolsScript -Data @{ profiles = @('sdk') }) -join "`n"
    $tools | Should -Match 'env script --dotnet --shell pwsh \| Out-String \| Invoke-Expression'
    $tools | Should -Not -Match 'GetEnvironmentVariable'
}

It 'renders empty without a channel' {
    (Get-RenderedTemplate -Source $root -Path $script -Data @{ profiles = @('shell') }) -join '' | Should -Match '^\s*$'
}

It 'runs before the .NET tools script' {
    $scripts = @(Get-ManagedPath -Source $root | Where-Object { $_ -like '.chezmoiscripts/windows/0*' })
    $scripts.IndexOf('.chezmoiscripts/windows/02-dotnetup.ps1') | Should -BeGreaterThan -1
    $scripts.IndexOf('.chezmoiscripts/windows/02-dotnetup.ps1') |
        Should -BeLessThan $scripts.IndexOf('.chezmoiscripts/windows/03-dotnet-tools.ps1')
}
```

  Add the script to both `-ForEach` lists of `InstallScripts.Tests.ps1` (module import and exit line; no absolute path).

- [ ] **Step 2: Run** both files. Expected: the new tests fail because the script does not exist.
- [ ] **Step 3: Write the script**, in the shape of `05-uv-tools`. One `Invoke-ProgressSteps -Title 'Installing .NET SDKs'` with these items, in this order:
  - `dotnetup`: present when its executable exists. The action downloads `https://aka.ms/dotnetup/get-dotnetup.ps1` to a temporary file, calls `Assert-MicrosoftSignature`, runs it, and deletes the file in `finally`.
  - `PowerShell environment`: never present, because the command changes nothing when the mode is already set. The action is `dotnetup env set shell --shell pwsh`.
  - Each channel: present when `dotnetup list --format json --no-verify` has an `installSpecs` entry with `component` `SDK`, `source` `Explicit` and that `versionOrChannel`; without the executable, none is.

  `Assert-MicrosoftSignature` requires `Get-AuthenticodeSignature` status `Valid` and `O=Microsoft Corporation` in the signer's subject. Last line: `exit (Get-ProgressExitCode $result)`.
- [ ] **Step 4: Change `03-dotnet-tools`:** replace the two registry reads and their comment with `& "$HOME\.dotnetup\dotnetup.exe" env script --dotnet --shell pwsh | Out-String | Invoke-Expression`.
- [ ] **Step 5: Run** `Dotnetup`, `InstallScripts`, `Templates` and `NoDecryptInCi` tests. Expected: all pass.
- [ ] **Step 6: Add the post-apply tests** to `Installed-Apps-Modules.Tests.ps1`, in a context `.NET SDKs` that is generated only when the view has channels. They cannot run on the host. `BeforeAll` also loads `dotnetup env script` before `dotnet tool list`.
  - For each channel: `~\.dotnetup\dotnetup.exe list --format json` has it in `installSpecs`, and every entry of `installations` has `isValid` true.
  - `profile.ps1` in the real Documents folder contains `# dotnetup: begin`. In `pwsh -NoProfile -Command`, dot-sourcing it makes `(Get-Command dotnet).Source` the managed `dotnet.exe` and `DOTNET_ROOT` the managed root.
- [ ] **Step 7: Commit** `feat(packages): install the .NET SDKs with dotnetup`

### Task 3: Check for newer SDKs and uv tools

**Files:**
- Create in `home/readonly_Documents/PowerShell/Modules/PackageUpdates/private/`: `Get-DotnetSdkUpdates.ps1`, `Get-UvToolUpdates.ps1`, `Invoke-WithEnvironment.ps1`
- Modify there: `Read-PackageUpdatesCache.ps1`, `Write-PackageUpdatesCache.ps1`; in `public/`: `Update-PackageUpdatesCache.ps1`, `Check-Updates.ps1`
- Test: `tests/windows/PackageUpdates/Checks.Tests.ps1`, `Cache.Tests.ps1`, `CheckUpdates.Tests.ps1`

**Interfaces:**
- Produces:
  - `Get-DotnetSdkUpdates` and `Get-UvToolUpdates`: no parameters, return rows `{ Name; Old; New }`; both throw when their source is unavailable.
  - `Invoke-WithEnvironment([hashtable]$Variables, [scriptblock]$Action)`: sets the process variables, runs the action, and restores or removes them in `finally`.
  - Cache properties `DotnetSdks` and `UvTools`, JSON keys `dotnetSdks` and `uvTools`.

- [ ] **Step 1: Write the failing tests** in `Checks.Tests.ps1`. The mocked index has 12.0 (`preview`, `sts`, `12.0.100-preview.1`), 11.0 (`active`, `sts`, `11.0.101`), 10.0 (`active`, `lts`, `10.0.405`) and 9.0 (`eol`, `sts`, `9.0.321`). `dotnetup` is a stub function like `dotnet` in that file.

| Test | Tracked SDK specs | Installed | Expected rows |
|---|---|---|---|
| `reports lts and latest behind the index` | `lts`, `latest` | 10.0.401, 11.0.100 | `lts` 10.0.401 → 10.0.405; `latest` 11.0.100 → 11.0.101 |
| `reports a new major version for latest` | `latest` | 10.0.405 | `latest` 10.0.405 → 11.0.101 |
| `reports nothing when up to date` | `lts`, `latest` | 10.0.405, 11.0.101 | none |
| `compares a version channel within its version` | `9.0` | 9.0.304, 11.0.101 | `9.0` 9.0.304 → 9.0.321 |
| `never reports an exact version` | `10.0.401` | 10.0.401 | none |
| `reports a feature band only for an SDK in that band` | `9.0.3xx`, `10.0.1xx` | 9.0.304, 10.0.103 | `9.0.3xx` 9.0.304 → 9.0.321 |
| `lists a channel tracked by two repositories once` | `9.0.3xx` twice | 9.0.304 | one row |

  Further tests, by name and assertion:
  - `throws when the release index is unavailable`: `Invoke-RestMethod` throws, and so does `Get-DotnetSdkUpdates`.
  - `reads uv rows and skips entry points`: for the output `cowsay v6.0 [latest: 6.1]`, `- cowsay`, the only row is `cowsay` 6.0 → 6.1.
  - `throws when uv fails`: exit code 2 throws.
  - `restores the environment, also after an error`: a variable that was set gets its old value back, and one that was not set is gone.

  In `Cache.Tests.ps1`: both sections survive a write and a read; a file without the two keys reads as empty sections. In `CheckUpdates.Tests.ps1`: mock both functions, expect the headers `__DOTNET SDKS__` and `__UV TOOLS__` and five tables instead of three, and assert that a throwing `Get-DotnetSdkUpdates` keeps the previous section.

- [ ] **Step 2: Run** the three files. Expected: the new tests fail with unknown commands or empty sections.
- [ ] **Step 3: Implement.** Channel rules for `Get-DotnetSdkUpdates`:
  - Index: `https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json`. For `lts` and `latest` use only entries whose `support-phase` is `active` or `maintenance`.
  - `Old` is the highest installed stable SDK that belongs to the channel: for `lts` one whose major version is `lts` in the index, for `latest` any. No such SDK means no row.
  - `N` and `N.0` mean the same channel. The band of `9.0.321` is `9.0.3xx`.
  - `Get-UvToolUpdates` runs `uv tool list --outdated` inside `Invoke-WithEnvironment @{ UV_SYSTEM_CERTS = '1' }` and matches `^(\S+) v(\S+) \[latest: (\S+)\]`.
- [ ] **Step 4: Run** the three files. Expected: all pass.
- [ ] **Step 5: Commit** `feat(updates): check .NET SDKs and uv tools for updates`

### Task 4: Update commands and `Update-All`

**Files:**
- Create in `public/`: `Update-DotnetSdks.ps1`, `Update-UvTools.ps1`, `Update-YaziPlugins.ps1`, `Update-VSCodeExtensions.ps1`, `Update-All.ps1`; in `private/`: `Get-UpdateCommands.ps1`, `Invoke-BulkUpdate.ps1`
- Modify: `PackageUpdates.psd1` (`FunctionsToExport`, `Description`), `Invoke-PackageUpdateLoop.ps1`, `Update-Apps.ps1`, `home/dot_profile/check-updates.ps1.tmpl`
- Test: `tests/windows/PackageUpdates/Update.Tests.ps1`; create `tests/static/UpdateCoverage.Tests.ps1`

**Interfaces:**
- Consumes: the checks and `Invoke-WithEnvironment` from Task 3.
- Produces:
  - `Get-UpdateCommands -> [ordered]` method name → command name.
  - `Invoke-BulkUpdate([string]$Title, [string[]]$Items, [scriptblock]$Action, [string]$Section, [scriptblock]$Check)`: `Invoke-ProgressSteps -Verb Updated`; with a section, stores the rows `$Check` returns afterwards and leaves the section alone if `$Check` throws.
  - `$script:UpdateFailed`: set to `$true` by `Invoke-BulkUpdate`, `Invoke-PackageUpdateLoop` and `Update-Apps` on any failed or left item.
  - `$Global:PackageUpdatesDeclared.Methods`: the methods with a selected item.
  - `Update-All([hashtable]$Declared = $Global:PackageUpdatesDeclared)`.

- [ ] **Step 1: Write the failing unit tests** in `Update.Tests.ps1`, each asserting the recorded native calls:
  - `updates dotnetup, then all SDKs in one call`: `self update --no-progress`, `update --no-progress`, in this order, and the second also runs when the first fails.
  - `keeps what is still outdated in the cache`: after `Update-DotnetSdks`, `DotnetSdks` holds the rows the check returns.
  - `upgrades all uv tools with the Windows certificates`: `tool upgrade --all`, with `UV_SYSTEM_CERTS` equal to `1` during the call.
  - `upgrades yazi plugins`: `pkg upgrade`.
  - `updates VS Code extensions with the Windows certificates`: `--update-extensions`, with `NODE_USE_SYSTEM_CA` equal to `1` and `NODE_OPTIONS` containing `--no-deprecation` during the call.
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
