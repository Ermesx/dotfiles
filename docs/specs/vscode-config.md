# Spec: VS Code user settings and extensions from dotfiles

Issue: [#69](https://github.com/Ermesx/dotfiles/issues/69) · Status: Implemented, acceptance pending (CI, VM) · Date: 2026-11-29 ·
Plan: [`vscode-config.plan.md`](vscode-config.plan.md)

## Problem

Two machines are signed in to different accounts, so Settings Sync never carries VS Code settings or extensions from
one to the other. This repo becomes the only sync: user settings and the installed extensions come from it, with no
account involved.

## Decisions (from the issue)

- Managed: user settings (`settings.json`, `keybindings.json`, `snippets/`) and installed extensions. Everything else
  under `~/scoop/persist/vscode/data` (`globalStorage`, `workspaceStorage`, `History`, caches, `argv.json`,
  `agent-plugins`, the extensions folder itself) is runtime state and stays out.
- The repo is the source of truth. The VS Code account is used only to sign in (Copilot, GitHub); Settings Sync is
  off.
- Settings stay writable by VS Code; changes made in the UI come back with `chezmoi re-add`.
- Extensions are declared in `packages.yaml` and installed with `code --install-extension` from a `run_onchange_`
  script.

## Facts (host, 2026-11-29)

| Fact | Consequence |
|---|---|
| Scoop's `extras/vscode` is portable: `data` is persisted, user settings live in `~/scoop/persist/vscode/data/user-data/User/` | Target path `scoop/persist/vscode/data/user-data/User/settings.json`, next to the Windows Terminal precedent under `home/scoop/persist/` |
| The manifest has no `bin` (no shim), only `env_add_path: bin` | A script in the same apply as the Scoop install must read `PATH` from the user registry first, like `03-dotnet-tools` |
| `code --install-extension <id>`: unknown id exits 1; an installed id exits 0 ("already installed") | The command converges; a failure reaches `Invoke-ProgressSteps` through `$LASTEXITCODE` |
| `code --list-extensions` prints lower-case ids, dependencies included | Ids in the YAML are lower case; the presence check compares against this list |
| Migration done by hand: the old per-user install is gone (no folder, no winget entry), settings and extensions are in `persist`, settings cleaned up, `%APPDATA%\Code` and `~\.vscode` removed by the user | No migration code; this spec records it as done |
| `state.vscdb` in `persist` read `sync.enable = true`; set to `false` with VS Code closed (2026-11-29) | Settings Sync is off on this host; recheck the flag once after the next VS Code start |
| `keybindings.json` does not exist, `snippets/` is empty | `keybindings.json` is managed from the start as `[]` (D11); snippets are added with `chezmoi add` when they appear |

## Decisions added by this spec

| # | Decision | Why |
|---|---|---|
| D1 | New method **`vscode_extensions`**, platform **`windows`**, items are lower-case extension ids. | Linux has no VS Code in the YAML and Linux scripts are out of scope (#12). Ids are portable: moving the lists to `global` later is one edit. |
| D2 | **Each extension sits in the profile of the tool it serves** (user's choice): `base` editor tooling, `sdk` languages, `containers` container tooling, `ai` Claude Code. | A machine without `sdk` does not get the C# and Python stacks (~600 MB). |
| D3 | **Only chosen extensions are declared**, not what VS Code pulls in: `ms-dotnettools.csdevkit` brings `csharp` and `vscode-dotnet-runtime`; `ms-python.python` brings `vscode-pylance`, `debugpy`, `vscode-python-envs`. | Fewer items; VS Code resolves `extensionDependencies` and `extensionPack` itself. |
| D4 | **`ai` is a `pick` profile**, so `anthropic.claude-code` becomes its own pick item (label = the whole id). This host shows the new-picks notice until `chezmoi init --prompt`. | Consequence of D2; accepted. |
| D5 | **Script `run_onchange_before_04-vscode-extensions.ps1.tmpl`**, the shape of `03-dotnet-tools`: renders empty without items, reloads `PATH`, lists installed ids once, `Invoke-ProgressSteps` with `code --install-extension <id>`. No `--force`. | `04` runs after `01-scoop` installed VS Code. Updating extensions is VS Code's job, updating VS Code is Scoop's (`update.mode: none`). |
| D6 | **Removing an id uninstalls nothing**, as for every other method. | Same rule as deselecting a profile (`docs/packages.md`). |
| D7 | **`settings.json` is a plain file**, no `.tmpl`, no `readonly_`. | `re-add` skips templates; VS Code writes the file. Nothing in it differs per machine. |
| D8 | **Settings Sync off is not enforced by code.** It is a state flag in `state.vscdb`, not a setting; on a new machine it stays off unless someone turns it on. Documented in `docs/chezmoi.md`. | No setting exists to pin it; a script editing the SQLite state is not worth its maintenance. |
| D9 | **Extensions are not added to the view's `tools`.** | `tools` gates config by tool; no config depends on an extension. |
| D10 | **CI installs the extensions** (it selects `shell,sdk,ai` with pick `claude-code`: the 6 `base` and 2 `sdk` ids) and checks them in `Installed-Apps-Modules`. No `CI` skip. | It is the only automated end-to-end proof of `04`; the cost is a Marketplace download per run. Revisit if it flakes. |
| D11 | **`keybindings.json` is managed now, as `[]`** (user's choice). Snippets are not: their file names are unknown until written. | A managed file turns the first key binding set in the UI into a `chezmoi status` change; an unmanaged new file shows only in `chezmoi unmanaged`, which nobody runs. chezmoi cannot watch a folder for new files, so each snippet file needs one `chezmoi add`. |

## Issue scope mapping

| Issue item | Here |
|---|---|
| Migration: settings and extensions present in `persist` | Done by hand (Facts) |
| Pull settings that exist only in the Settings Sync cloud | **Dropped** by the user (2026-11-29): the repo replaces Sync; the cloud copy is from 2022 |
| Remove the old install | Done by hand (Facts) |
| `settings.json`, `keybindings.json`, `snippets/` managed, writable, `re-add` | `settings.json`, `keybindings.json`: R6–R7, D11. `snippets/`: **deferred** until a snippet file exists, then `chezmoi add` (R8) |
| Extensions in `packages.yaml`, `run_onchange_` script | R1–R5, D1–D6 |
| Settings Sync disabled | D8 (manual, documented) and the open Facts row |

## Requirements

**Install**
- **R1** `home/.chezmoidata/packages.yaml`, under `windows.profiles`, `vscode_extensions` lists exactly:
  - `base`: `ms-vscode.powershell`, `ms-vscode-remote.remote-wsl`, `davidanson.vscode-markdownlint`,
    `esbenp.prettier-vscode`, `redhat.vscode-yaml`, `mechatroner.rainbow-csv`
  - `sdk`: `ms-dotnettools.csdevkit`, `ms-python.python`
  - `containers`: `ms-azuretools.vscode-containers`, `ms-vscode-remote.remote-containers`
  - `ai`: `anthropic.claude-code`

  The `windows` methods comment in the YAML lists `vscode_extensions (code --install-extension)`.
- **R2** `tests/static/StaticChecks.psm1` allows `vscode_extensions` on `windows`.
- **R3** `home/.chezmoiscripts/windows/run_onchange_before_04-vscode-extensions.ps1.tmpl` per D5, CRLF. Title
  `Installing VS Code extensions`. Renders whitespace-only when the view has no `vscode_extensions`.
- **R4** `docs/packages.md` *Methods* table gains the row
  `| windows | \`vscode_extensions\` | VS Code extension id, lower case, installed with \`code --install-extension\` | the Marketplace page or \`code --install-extension <id>\` |`.
- **R5** `.claude/agents/docs-sync.md`: Install Type `VS Code extension` for `vscode_extensions`; method order
  `scoop`, `modules`, `dotnet_tools`, `yazi_plugins`, `vscode_extensions`, `wsl`; Name for a new extension row is the
  plain id. The `ReadMe.md` rows (11) are generated by running the agent.

**Settings**
- **R6** Under `home/scoop/persist/vscode/data/user-data/User/`: `settings.json`, byte-identical to the host file,
  and `keybindings.json` with the content `[]` and a final newline; both LF. On this host the same `[]` file is
  created first so that it matches the source without an apply.
- **R7** On Windows, `chezmoi --source . managed` lists, under `scoop/persist/vscode`, only these two files and
  their parent directories; `chezmoi --source . status` and `diff` show nothing for them. The non-Windows branch already ignores
  `scoop/`.

**Docs**
- **R8** `docs/chezmoi.md` gets a short *VS Code* section: settings live in the Scoop `persist` folder and come back
  with `chezmoi re-add` (this covers `settings.json` and `keybindings.json`); a new snippet file is found with
  `chezmoi unmanaged ~/scoop/persist/vscode/data/user-data/User/snippets` and added with `chezmoi add`; Settings
  Sync stays off (D8) and runtime state is never added.
- **R9** `docs/architecture.md` *Capabilities* gets a row: VS Code settings and extensions →
  `home/scoop/persist/vscode/`, `vscode_extensions` in `packages.yaml`, the `04-vscode-extensions` script.

**Tests**
- **R10** Static: the schema accepts the repo YAML; the view puts `ms-dotnettools.csdevkit` in `vscode_extensions`
  for `sdk` and not for `shell` alone; `04` renders the `base` ids and not `csdevkit` for `profiles = shell`;
  `anthropic.claude-code` is rendered only when picked in `ai`; `04` renders the same with and without `CI`;
  the new-picks notice fixtures in `NewPicks.Tests.ps1` include the new `ai` label.
- **R11** VM: `tests/windows/Installed-Apps-Modules.Tests.ps1` gets a *VS Code extensions* context that checks every
  view id against `code --list-extensions`.

## Risks and counter-arguments

| Risk | Mitigation / what would change the decision |
|---|---|
| Marketplace outage or rate limit fails an apply (CI included) | The item fails, the script exits 1, the next apply retries (StepProgress). If CI flakes repeatedly, skip `04` under `CI`. |
| VS Code rewrites `settings.json` (new keys from the UI, reordering) | Intended: `status` → `diff` → `re-add`. |
| An extension starts writing machine-specific keys into `settings.json` | Then a `.tmpl` or `modify_` for that key. Not before there is evidence. |
| Extension list drifts: installed by hand, never declared | Not detected (D6, as for Scoop). A report of undeclared extensions is a separate item if it becomes a problem. |
| Settings Sync turned on by mistake on a new machine | Would pull the cloud copy over the managed file; `chezmoi diff` shows it. D8 accepts this. |

## Acceptance criteria

- [ ] R1–R11 implemented as written.
- [ ] Static and unit tests pass (`pwsh tests/run-static-tests.ps1`, `pwsh tests/run-unit-tests.ps1`).
- [ ] On a fresh VM, `chezmoi apply` gives VS Code with these settings and the declared extensions of the selection,
  with no account signed in (R11 green).
- [ ] `chezmoi diff` shows only settings changed in the UI and not yet re-added; nothing from runtime state.
- [ ] Nothing account-specific (tokens, sign-in state) in the repo; `gitleaks detect` clean on the branch.
- [ ] `docs-sync` run; spec status set to Implemented; the last commit carries `Fixes #69`.
