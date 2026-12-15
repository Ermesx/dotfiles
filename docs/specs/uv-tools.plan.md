# uv Tools (graphifyy) and plannotator Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new machine gets `graphifyy[office]` (a `uv tool`) and `plannotator` from the dotfiles instead of by hand.

**Architecture:** A new global method `uv_tools` flows through the existing packages view (the view picks up any list
method); `packages.tmpl` adds its labels to `tools` with the `[extra]` part stripped. A new script `05-uv-tools`
installs the selection through `StepProgress`, the shape of `03-dotnet-tools`. `plannotator` is a plain Scoop item
in the `ai` pick profile.

**Tech Stack:** chezmoi templates, PowerShell 7, Pester 6, the `StepProgress` module, uv 0.13 (Scoop `main`).

**Spec:** issue [#79](https://github.com/Ermesx/dotfiles/issues/79) (body updated 2026-12-15; no separate spec file).

> **Revised in review (PR #96):** `graphifyy[office]` is a pick of the `ai` profile (`global.profiles.ai`,
> `pick: true`) and `uv` moved from `sdk` to `base`, so a uv tool in any profile has it. The `sdk` placement in the
> tasks below is the original plan; tests and docs follow the revision.

## Global Constraints

- Branch `feat/79-uv-tools` off `develop` `d5d5e7d`, worktree `.claude/worktrees/feat+79-uv-tools`. Conventional
  Commits with a scope; the last commit carries `Fixes #79`. Trailer:
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Never push to `develop`, never force-push.
- Run chezmoi with `--source .` from the worktree root. Never `chezmoi apply`, `install.ps1`, `scoop install` or
  `uv tool install` on the host; host checks are Pester, template renders and grep.
- Line endings: `*.ps1.tmpl` and `*.ps1` **CRLF** (`git ls-files --eol <file>` → `w/crlf`); `*.md`, `*.yaml` **LF**.
- Items: `graphifyy[office]` exactly; `plannotator` (bare name = `main` bucket). No version pins, no `--force`.
- Label of a `uv_tools` item = the text before `[` (`graphifyy[office]` → `graphifyy`).
- No `Get-Command` / exit-code guards in the script: `uv` is guaranteed by `sdk`, where the item lives.
- Code comments state reasons in words; no issue numbers in comments.
- Static test command: `pwsh tests/run-static-tests.ps1`. **Baseline:** 167 passed, 1 failed; the only allowed
  failure is `NewPicks` › *lists new items per profile* (line 37, regex on the `►` header, already failing on
  `develop`). Do not fix or hide it; any other failure is new.

## Review Focus

1. **Extras vs presence:** `uv tool list` prints `graphifyy v<version>`; the declared item is `graphifyy[office]`.
   Without stripping, every run reinstalls. Task 2, Step 1 asserts the stripped comparison.
2. **`uv tool list` noise:** entry-point lines (`- graphify.exe`) and `No tools installed` must not count as tools.
   Task 2, Step 1 asserts the parse pattern.
3. **Same-apply environment:** `uv` installed by `01-scoop` in this apply has `PATH` (`tools\shims`) and five `UV_*`
   variables only in the user registry; without reading them uv installs outside Scoop's persist folder. Task 2.
4. **TLS-intercepting proxy:** uv uses its bundled roots by default and fails behind the corporate proxy;
   `UV_SYSTEM_CERTS` makes it use the Windows store (verified in `uv help environment`, uv 0.13.10). Task 2.
5. **Pick profile on an existing machine:** with a stored `offered`, `plannotator` shows as *pending* in the
   new-picks notice and is not installed until `chezmoi init --prompt`; a fresh machine installs it. Task 1 tests
   the notice; Task 3 documents it.

---

### Task 1: `uv_tools` method, items and view labels

**Files:**
- Modify: `home/.chezmoidata/packages.yaml` (line 10 methods comment; `uv_tools: ['graphifyy[office]']` under
  `global.profiles.sdk` after `dotnet_tools`; `plannotator` in `windows.profiles.ai.scoop` after `claude-code`)
- Modify: `home/.chezmoitemplates/packages.tmpl:63-66` (comment + `uv_tools` labels)
- Modify: `tests/static/StaticChecks.psm1:176` (`global = @('dotnet_tools', 'yazi_plugins', 'uv_tools')`)
- Test: `tests/static/View.Tests.ps1`, `tests/static/NewPicks.Tests.ps1`

**Interfaces:**
- Produces: view key `uv_tools` ([string], items as declared, e.g. `graphifyy[office]`); `tools` contains
  `graphifyy` and `plannotator`. Consumed by Task 2.

- [ ] **Step 1: Write the failing tests** in `View.Tests.ps1`:

```powershell
It 'lists uv tools with their extras only with sdk' {
    (Get-PackagesView -Source $root -Data @{ profiles = @('sdk') }).uv_tools | Should -Contain 'graphifyy[office]'
    (Get-PackagesView -Source $root -Data @{ profiles = @('shell') }).uv_tools | Should -BeNullOrEmpty
}

It 'strips extras in tools' {
    $full.tools | Should -Contain 'graphifyy'
    $full.tools | Should -Not -Contain 'graphifyy[office]'
    $full.tools | Should -Contain 'plannotator'
}
```

  In `NewPicks.Tests.ps1`: line 26 `offered.ai` gets `'plannotator'` (so *no notice when everything was offered*
  stays green); line 38 expects `ai:   claude-code, plannotator, anthropic.claude-code` (pending order = method
  keys alphabetically, then YAML order).
- [ ] **Step 2: Run to verify they fail.** `pwsh tests/run-static-tests.ps1` → the two new `View` tests fail; the
  schema test fails once `uv_tools` is in the YAML but not in `AllowedMethods`.
- [ ] **Step 3: Implement.** YAML items as in *Files*; `AllowedMethods`; in `packages.tmpl` after line 66:
  `{{- range dig "uv_tools" (list) $view }}{{ $tools = append $tools (splitList "[" . | first) }}{{ end -}}`, and
  extend the line-63 comment with "uv tool without its extras".
- [ ] **Step 4: Run to verify they pass.** `pwsh tests/run-static-tests.ps1` → only the baseline failure.
- [ ] **Step 5: Commit** — `feat(packages): declare uv tools and plannotator`.

### Task 2: Install script `05-uv-tools`

**Files:**
- Create: `home/.chezmoiscripts/windows/run_onchange_before_05-uv-tools.ps1.tmpl` (CRLF)
- Modify: `tests/windows/Installed-Apps-Modules.Tests.ps1` (new context)
- Test: `tests/static/InstallScripts.Tests.ps1`

**Interfaces:**
- Consumes: view key `uv_tools` (Task 1); `Invoke-ProgressSteps -Title -Items -IsPresent -Action` and
  `Get-ProgressExitCode` from `StepProgress`.

- [ ] **Step 1: Write the failing tests** in `InstallScripts.Tests.ps1`, `Describe 'install scripts follow the selection'`:

```powershell
It 'installs the uv tools of the selection' {
    (Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data @{ profiles = @('shell') }) | Should -Match '^\s*$'

    $out = Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data @{ profiles = @('sdk') }
    $out | Should -Match "(?m)^\s*'graphifyy\[office\]'\s*$"
    $out | Should -Match 'uv tool install \$tool'
    $out | Should -Not -Match '--force'
    # Presence by package name: uv tool list never prints the extra
    $out | Should -Match ([regex]::Escape("(`$tool -replace '\[.*\]$') -in `$installed"))
    # Tool lines only: entry points start with '- ', and 'No tools installed' has no version
    $out | Should -Match ([regex]::Escape("-match '^(\S+) v\d'"))
}

It 'reads the uv environment from the user registry' {
    $out = Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data @{ profiles = @('sdk') }
    $out | Should -Match "GetEnvironmentVariable\('PATH', 'User'\)"
    foreach ($name in 'UV_CACHE_DIR', 'UV_PYTHON_BIN_DIR', 'UV_PYTHON_INSTALL_DIR', 'UV_TOOL_BIN_DIR', 'UV_TOOL_DIR') {
        $out | Should -Match "'$name'"
    }
    $out | Should -Match "(?m)^\`$env:UV_SYSTEM_CERTS = '1'\s*$"
}

It 'ignores CI for the uv tools' {
    $data = @{ profiles = @('sdk') }
    Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data $data |
        Should -Be (Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data $data -NoCi)
}
```

  Add `'run_onchange_before_05-uv-tools.ps1.tmpl'` to both `-ForEach` lists in `Describe 'install scripts use
  StepProgress'` (lines 115–117 and 166–168).
- [ ] **Step 2: Run to verify they fail.** `pwsh tests/run-static-tests.ps1` → the new tests fail (template not found).
- [ ] **Step 3: Create the script** with the structure of `run_onchange_before_03-dotnet-tools.ps1.tmpl`:
  guard `{{- if $v.uv_tools }}`; import `StepProgress`; reload `$env:PATH` from User + Machine and
  `foreach ($name in 'UV_CACHE_DIR', …, 'UV_TOOL_DIR') { Set-Item "env:$name" ([Environment]::GetEnvironmentVariable($name, 'User')) }`
  (comment: the Scoop `uv` manifest writes its shims path and these variables to the user registry, which this
  process started before the install does not see; without them uv installs outside Scoop's persist folder);
  `$env:UV_SYSTEM_CERTS = '1'` (comment: a TLS-intercepting proxy signs with a root CA that only the Windows store
  holds); `$installed = @(uv tool list | Where-Object { $_ -match '^(\S+) v\d' } | ForEach-Object { $Matches[1] })`;
  `Invoke-ProgressSteps -Title 'Installing uv tools'`, items rendered with `| squote`,
  `-IsPresent { param($tool) ($tool -replace '\[.*\]$') -in $installed }`,
  `-Action { param($tool) uv tool install $tool }`; `exit (Get-ProgressExitCode $result)`. Save as CRLF.
- [ ] **Step 4: Run to verify they pass.** `pwsh tests/run-static-tests.ps1` → only the baseline failure; then
  `chezmoi --source . managed --include=scripts | Select-String uv-tools` → one line
  `.chezmoiscripts/windows/05-uv-tools.ps1`; `git ls-files --eol home/.chezmoiscripts/windows/*05*` → `w/crlf`.
- [ ] **Step 5: VM check** — in `Installed-Apps-Modules.Tests.ps1`: `BeforeDiscovery`
  `$uvTools = @($view.uv_tools | Where-Object { $_ } | ForEach-Object { ($_ -split '\[')[0] })`; `BeforeAll`
  `$installedUvTools = @(try { uv tool list | Where-Object { $_ -match '^(\S+) v\d' } | ForEach-Object { $Matches[1] } } catch { })`;
  `Context 'uv tools' { It 'should have installed <_>' -ForEach $uvTools { $installedUvTools | Should -Contain $_ } }`.
  Not run on the host (VM layer).
- [ ] **Step 6: Commit** — `feat(install): install uv tools from the selection`.

### Task 3: Docs

**Files:**
- Modify: `docs/packages.md` (*Methods* table, row after `yazi_plugins`; view table line 94; `tools` row; known limitation)
- Modify: `docs/architecture.md:25`, `docs/chezmoi.md:17-18`
- Modify: `.claude/agents/docs-sync.md:45-50`
- Modify (via the `docs-sync` agent): `ReadMe.md` package table

**Interfaces:**
- Consumes: names `uv_tools`, `05-uv-tools`, `UV_SYSTEM_CERTS` from Tasks 1–2.

- [ ] **Step 1: `docs/packages.md`.** Methods row:
  `| global | \`uv_tools\` | PyPI package, optionally with extras (\`<pkg>[<extra>,...]\`), installed with \`uv tool install\` | \`https://pypi.org/project/<pkg>/\` |`.
  Add `uv_tools` to the view row at line 94; `tools` row: "… dotnet tool, yazi plugin and uv tool (without its
  extras)". Under the methods bullets: presence is checked by package name, so adding an extra to an installed tool
  needs `uv tool install --force '<pkg>[<extra>]'` by hand; updates are `uv tool upgrade --all`, not chezmoi's job.
  One line: a new item in a pick profile (`plannotator` in `ai`) is offered by `chezmoi init --prompt` on a machine
  that already chose, and installed at once on a fresh one.
- [ ] **Step 2: `architecture.md:25`** lists `05-uv-tools` and says "five numbered scripts"; **`chezmoi.md:18`**
  adds "and `05-uv-tools` for `uv`".
- [ ] **Step 3: `docs-sync.md`.** Install Type: `uv_tools` is `uv tool`; method order: `scoop`, `modules`,
  `dotnet_tools`, `uv_tools`, `yazi_plugins`, `vscode_extensions`, `wsl`.
- [ ] **Step 4: Run the `docs-sync` agent**, then check `ReadMe.md` has rows `graphifyy[office]` (sdk, uv tool) and
  `plannotator` (ai, App) and no other row changed (`git diff ReadMe.md`).
- [ ] **Step 5: Verify.** `pwsh tests/run-static-tests.ps1` → only the baseline failure.
- [ ] **Step 6: Commit** — `docs(packages): document uv tools` with `Fixes #79` in the body.

## Not covered here

- VM acceptance (first apply installs both, second reports them present): run on the VM after the branch is pushed,
  `cd tests; vagrant up dotfiles-windows`, then `C:\vagrant\run-tests.ps1 -BRANCH feat/79-uv-tools`.
- A machine that has `plannotator` from the console installer (`%LOCALAPPDATA%\plannotator`): run
  `plannotator uninstall` by hand before picking it, or two copies end up on `PATH`.
- `plannotator` agent setup (skills/hooks) and whether `Update-Apps`/`Check-Updates` cover uv tools: separate
  decisions, out of scope per the issue.
