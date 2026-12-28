# Packages

- `home/.chezmoidata/packages.yaml` is the source of truth for what gets installed: Scoop apps, PowerShell modules,
  .NET SDKs, dotnet tools, uv tools, yazi plugins, VS Code extensions, WSL distro, Linux packages. Templates, install
  scripts, profile `Import-Module` lines, and tests all derive from it — never add a package anywhere else.
- Schema: `packages.<platform>.profiles.<profile>.<method>: [items]`. Platform is `global` (added to every
  platform), `windows` or `linux`. Profiles are listed in the glossary below; a profile may be missing on a
  platform. `pick: true` marks a profile whose items are offered one by one at init (see *Profiles and selection*).
- Consumers do not read the tree: they read the view, `home/.chezmoitemplates/packages.tmpl`, which filters it by
  the stored selection (see *Profiles and selection*). The WSL distro has two consumers:
  `run_once_before_install-wsl.ps1.tmpl` and the profile function `Complete-UserSetup`
  (`home/dot_profile/user-setup_profile.ps1.tmpl`).
- Everything installed on Windows lands in user scope and needs no admin rights. What does need admin (Developer
  Mode, the WSL platform, the `ssh-agent` service) is in admin scripts that chezmoi deploys to
  `~/.config/dotfiles/admin/` and never runs; `admin-setup.ps1` runs all three, and every apply ends with a reminder
  (`run_after_zz-admin-reminder.ps1.tmpl`) while any of them is missing; the reminder and `admin-setup.ps1.tmpl`
  mention WSL only when a WSL distro or `rancher-desktop` is selected. They change only the machine and point the user
  at `Complete-UserSetup` (installs the WSL distro, loads the SSH key), which the user runs without admin.
- A change to `packages.yaml` reruns the install scripts on the next apply (see `docs/chezmoi.md`). Check what a
  script will run by rendering it (command in `AGENTS.md`).
- Updating installed software is the job of `Update-All` (see *Updates*), not the YAML's: no version pins.

## Methods

| Platform | Method | Item | Verify with |
|---|---|---|---|
| windows | `scoop` | `[bucket/]app`; a bare name is the `main` bucket | `scoop info <entry>` on a machine with Scoop |
| windows | `modules` | PowerShell Gallery module, installed `-Scope CurrentUser` | `Find-Module <name>` |
| windows | `wsl` | one WSL distro name (a scalar, not a list) | `wsl --list --online` |
| windows | `vscode_extensions` | VS Code extension id, lower case, installed with `code --install-extension` | the Marketplace page or `code --install-extension <id>` |
| global | `dotnetup` | .NET SDK channel (`lts`, `latest`), installed with `dotnetup sdk install` | `dotnetup sdk install <channel>` (an unknown channel fails) |
| global | `dotnet_tools` | .NET global tool package id | `dotnet tool search <id>` |
| global | `uv_tools` | PyPI package, optionally with extras (`<pkg>[<extra>,...]`), installed with `uv tool install` | `https://pypi.org/project/<pkg>/` |
| global | `yazi_plugins` | `owner/repo:plugin`, installed with `ya pkg add` | the plugin repository |
| linux | `brew` | Homebrew formula | `brew info <name>` |
| linux | `zsh_plugins` | zsh plugin name | the plugin repository |

- The bucket is taken from the `bucket/` prefix. An entry with a new bucket adds that bucket to the machine: a trust
  decision, because a bucket is third-party code that runs on install. Prefer `main`, `extras` and `nerd-fonts`;
  add another bucket only on purpose.
- Every module under `modules` is imported in every PowerShell session. Add only modules that are cheap to
  import.
- `uv` is in `base`, so a `uv_tools` item can sit in any profile (`graphifyy` is a pick of `ai`). Presence is checked by package name, because `uv tool list`
  does not print the extras by default (`--show-extras` does): adding an extra to a tool that is already installed needs
  `uv tool install --force '<pkg>[<extra>]'` by hand. Updating is the job of `Update-UvTools`
  (`uv tool upgrade --all`), not chezmoi's.
- Every uv tool runs on the Python minor version set in `run_onchange_before_05-uv-tools.ps1.tmpl` (`--python`), not
  on the default `python`. Native dependencies often have no wheels for a new Python yet, and uv ignores the upper bound
  of a tool's `requires-python`, so on the newest Python it would build them from source, which needs a C++ compiler.
  uv downloads that Python if it is missing and `uv tool upgrade --all` keeps it.
- Raise it about once a year, to the release before the newest one, when the tools support it. The script skips tools
  that are already installed; move them by hand with `uv tool upgrade --all --python <version>`. If that fails, the
  tool is left broken: `uv tool uninstall <pkg>`, then install it again with `--python <old version>`.
- Linux content is data only; no Linux script reads it yet (#12).

## .NET SDKs

`dotnetup` keeps all SDKs in one root, `%LOCALAPPDATA%\dotnetup\dotnet`, behind one `dotnet`. Rationale and limits:
[ADR-0006](adr/0006-dotnet-sdks-via-dotnetup.md).

- `packages.yaml` declares only the channels every machine with the `sdk` profile gets. `dotnetup` itself is not
  an item: the install script gets it when a channel is selected.
- An SDK that a repository pins: run `dotnetup sdk install` in the repository. It reads `global.json` and tracks that
  SDK, so updates keep it.
- A runtime that an application needs is added per machine, for example
  `dotnetup runtime install runtime@9.0 windowsdesktop@9.0`. It does not go into `packages.yaml`.
- A 32-bit application also follows `DOTNET_ROOT`, to a root that has only 64-bit runtimes. If one reports a missing
  .NET, set the user variable `DOTNET_ROOT(x86)` to `C:\Program Files (x86)\dotnet`.
- `PATH` and `DOTNET_ROOT` come from two places: `dotnetup` sets them in PowerShell sessions (`profile.ps1`), and the
  install script sets them for the user, for programs started from the Start menu.
- An IDE started from the Start menu finds no SDK: a .NET installer has put `C:\Program Files\dotnet` on the system
  `PATH`, which comes before the user's. Remove that entry (administrator), or start the IDE from PowerShell
  (`code .`, `rider .`). Rider must be closed first, because a running instance keeps its old variables.
- `dotnetup env set` and `dotnetup env clear` remove the user `DOTNET_ROOT`. Set it again with
  `[Environment]::SetEnvironmentVariable('DOTNET_ROOT', "$env:LOCALAPPDATA\dotnetup\dotnet", 'User')`.

## Updates

`Update-All` (module `PackageUpdates`) runs one command per method, in this order:

| Method | Command | Updates |
|---|---|---|
| `scoop` | `Update-Apps` | Declared apps |
| `modules` | `Update-Modules` | Declared modules |
| `dotnetup` | `Update-DotnetSdks` | `dotnetup` itself, then every SDK and runtime it tracks |
| `dotnet_tools` | `Update-DotnetTools` | Every installed .NET global tool |
| `uv_tools` | `Update-UvTools` | Every installed uv tool |
| `yazi_plugins` | `Update-YaziPlugins` | Every installed yazi plugin |
| `vscode_extensions` | `Update-VSCodeExtensions` | Every installed VS Code extension |

- A method with no selected item is skipped. A failure does not stop the next method; the end names the methods that
  failed.
- `wsl` has no command: the item names a distro, and its packages are updated inside it.
- `Check-Updates` lists outdated apps, modules, .NET SDKs, .NET tools and uv tools. SDKs come from `dotnet sdk check`,
  which reports a newer patch, not a new major version; `Update-All` installs both. Runtimes, yazi plugins and VS Code
  extensions are not listed: `ya` and `code` can update them but cannot say what is outdated.
- A new Windows or global method needs a command in `Update-All`; a static test fails without one.

## Profiles

A profile groups items by purpose. Its name is the *Profile* value of the package table in `ReadMe.md`, which is
generated from the YAML by the `docs-sync` agent (`.claude/agents/docs-sync.md`): ids and profiles come from the
YAML, names and purposes are kept from the existing rows. Do not edit the table by hand; see
`docs/conventions.md`. Comments inside the YAML are free-form notes and carry no meaning for tooling.

| Profile | What belongs there |
|---|---|
| `base` | What every machine needs: PowerShell, git, chezmoi, archiver, terminal, font, basic utilities, `uv` |
| `shell` | Shell experience: prompt, navigation, fuzzy finding and search tools, git helpers, shell modules, file manager |
| `sdk` | Development runtimes and tooling: .NET SDKs (`dotnetup`), Node.js, Python, WSL distro, .NET global tools |
| `containers` | Container engine and tools: Rancher Desktop (also the only docker CLI, see ADR-0004), lazydocker |
| `apps` | Optional GUI applications: editors and IDEs, browsers, API clients, VM tooling |
| `ai` | AI coding assistants and their CLIs |

## Profiles and selection

`chezmoi init` asks which profiles to install (`base` is always on), then for every selected profile with
`pick: true` which of its items. `home/.chezmoi.toml.tmpl` stores the answers in the chezmoi config:

| Key | Holds |
|---|---|
| `profiles` | Selected profiles |
| `picks.<profile>` | Selected items of a `pick` profile; an item is identified by its label: the name after the last `/` |
| `offered.<profile>` | Labels already decided on, for every `pick` profile on the platform, selected or not; an item not in it is new |

- Plain `chezmoi apply` never asks. Change the selection with `chezmoi init --apply --prompt` (or `chezmoi init
  --prompt`, then `chezmoi apply`): the defaults are the stored
  answers, and items not yet in `offered` are preselected. An apply that finds such items ends with a notice from
  `run_after_zz-new-picks.ps1.tmpl`.
- `offered.<profile>` becomes every current label when the items were actually decided: on an init with `--prompt`,
  on the first init, in environment mode, and for a profile that is not selected. An init without `--prompt` (for
  example `install.ps1` run again) asks nothing, so a selected profile keeps its stored `offered` and the notice
  stays until `chezmoi init --prompt`.
- A stored profile or item that `packages.yaml` no longer declares is dropped at the next init.
- Non-interactive (CI, scripts): `DOTFILES_PROFILES` (comma-separated; `base` alone means only base) and
  `DOTFILES_PICKS_<PROFILE>` (comma-separated labels). Env mode never prompts; a missing picks variable selects all
  items of that profile; an unknown profile or item name fails init.
- Without a stored selection (a template rendered before any init) every profile and every item counts as selected.
- Deselecting uninstalls nothing, and files already deployed for a deselected tool stay in `$HOME`: chezmoi
  leaves targets it now ignores. The profile only stops loading them.

### The view

Every consumer (install scripts, profile template, tests, the admin step) reads
`includeTemplate "packages.tmpl" . | fromJson`; none ranges over `.packages` itself. Keys:

| Key | Holds |
|---|---|
| `profiles` | Selected profile names, `base` included |
| `scoop`, `modules`, `dotnet_tools`, `uv_tools`, `yazi_plugins`, `vscode_extensions` | Items of the selected profiles and picks, global and the current OS merged |
| `dotnetup` | The .NET SDK channels, or an empty list without `sdk` |
| `wsl` | The WSL distro, or an empty string |
| `wsl_platform` | `true` when the Windows WSL platform (the admin step) is needed: a distro is set or `rancher-desktop` is selected. The Ubuntu distro itself still comes only with `sdk` |
| `tools` | Labels of every selected item: Scoop app name (no bucket), module, dotnet tool, uv tool (no extras) and yazi plugin; the SDK channels give the one label `dotnetup` |
| `pending` | Per `pick` profile, the items not yet in `offered` |

### Config follows the tool, not the profile

Config that needs a tool from another profile is conditioned on the tool name in `tools` (for example
`has "claude-code" $v.tools`), never on a profile name: the profile that holds a tool can change, the tool name
cannot. `base` config must not rely on tools outside `base`; that is why `vscode`, `delta`, `less` and `jq` are in
`base`.

### Add a profile or an item

- A profile: add `<name>:` under its platform in `packages.yaml`, a row to the glossary above, and its name to the
  profile order in `.claude/agents/docs-sync.md`. The init prompt lists it by itself, but an existing machine gets
  it only through `chezmoi init --prompt`, and nothing announces it (the new-picks notice covers items, not
  profiles).
- An item: add it to the method list. In a `pick` profile it is offered at the next `chezmoi init --prompt` and
  announced by the new-picks notice on apply.
- Tool-specific profile code: `home/dot_profile/tools/[zz-]<tool>.ps1`, where `<tool>` is exactly the label in
  `tools`, plus nothing else: the profile template finds it in the folder and loads fragments in file-name order, so
  a `zz-` prefix makes one load after the others. `.chezmoiignore` deploys the file only when the tool is selected.
