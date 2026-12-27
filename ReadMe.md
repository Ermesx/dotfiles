Dotfiles for Windows & Linux
===========================================================

This repository contains dotfiles and automation scripts to deliver a repeatable, cross-platform setup on Windows and
Linux using chezmoi (templated dotfiles) and Scoop (declarative, user-scope app/module state on Windows). All configuration is
template-driven so the same source adapts per OS and host.

Installation
---------------------------------------------------------------

```powershell
# Windows
iex (irm 'https://getdotfiles.short.gy/install.ps1' | Out-String)
```

```zsh
# Linux / macOS
sh -c "$(curl -fsLS https://getdotfiles.short.gy/install.sh)"
```

Administrator step (Windows)
---------------------------------------------------------------

Install and apply need no admin rights. Developer Mode, the WSL platform and the `ssh-agent` service do: an
administrator (you, or IT on a managed machine) runs `admin-setup.ps1` once. Until then every `chezmoi apply` ends
with a reminder that gives the full command. After a restart, finish as yourself with `Complete-UserSetup` (WSL
distro and SSH key). Details: [ADR-0003](docs/adr/0003-windows-packages-via-scoop.md).

General Architecture
---------------------------------------------------------------

![Windows setup: install.ps1 bootstraps Scoop and chezmoi as a standard user; chezmoi apply installs packages and
dotfiles without elevation and deploys admin scripts that an administrator runs separately](docs/arch.png)

Setup runs without admin rights; the few machine-level steps live in a separate privileged layer. Rationale:
[ADR-0003](docs/adr/0003-windows-packages-via-scoop.md); where each capability lives:
[docs/architecture.md](docs/architecture.md). The diagram's source is [docs/arch.svg](docs/arch.svg).

Daily use
---------------------------------------------------------------

Everything is managed by chezmoi with this repo as the source (`home/`). Change the source, not the files in `$HOME`.
Rationale: [ADR-0002](docs/adr/0002-chezmoi-as-dotfiles-manager.md); source layout and attributes:
[docs/chezmoi.md](docs/chezmoi.md).

| Goal | Command |
|---|---|
| Get changes from the repo | `chezmoi update` (git pull + apply) |
| Preview before applying | `chezmoi status`, `chezmoi diff` |
| Change a config | `chezmoi edit <target>` (opens VS Code), then `chezmoi apply` |
| Pick up a file edited in `$HOME` | `chezmoi re-add` (all tracked) or `chezmoi add <target>` (new file) |
| Add a secret | `chezmoi add --encrypt <target>` |
| Resolve drift or a conflict | `chezmoi merge <target>` |
| Commit and publish | `chezmoi cd`, then `git commit` / `git push` on a branch off `develop` |
| Upgrade apps, modules and .NET tools | `Check-Updates [-Now]`, `Update-Apps`, `Update-Modules`, `Update-DotnetTools` (PowerShell profile; apps and modules declared in `packages.yaml`, every installed .NET tool) |

Things that bite:

- `chezmoi diff` excludes scripts (`[diff] exclude = ["scripts"]`), but `chezmoi apply` and `update` still run them.
  `run_onchange_` scripts (the Scoop install script among them) rerun only when their rendered input changed, for example after a
  `packages.yaml` edit, and they install software.
- `chezmoi re-add` does not update `.tmpl` sources: it skips templates. Change those in the source with
  `chezmoi edit`.
- `chezmoi update` aligns the declared state only. It does not upgrade installed apps or modules; use the update
  commands above (limited to the packages in `packages.yaml`).
- `git.autoCommit` / `git.autoPush` are deliberately off: changes go through a branch off `develop` and Conventional
  Commits, which auto-commit on the current branch would bypass.

## 📦 Installed Applications & Modules

<!-- BEGIN:packages -->
| Name                                                       | Profile    | Install Type | Purpose                               |
|------------------------------------------------------------|------------|--------------|---------------------------------------|
| PowerShell 7 (pwsh)                                        | base       | App          | Modern PowerShell shell               |
| Git (git)                                                  | base       | App          | Git version control                   |
| chezmoi (chezmoi)                                          | base       | App          | Templated dotfiles manager            |
| 7-Zip (7zip)                                               | base       | App          | File archiver                         |
| Windows Terminal (extras/windows-terminal)                 | base       | App          | Terminal emulator                     |
| PowerToys (extras/powertoys)                               | base       | App          | Power utilities for Windows           |
| Caffeine (extras/caffeine)                                 | base       | App          | Keep the screen awake                 |
| Hasklig Nerd Font (nerd-fonts/Hasklig-NF)                  | base       | App          | Programming font with ligatures       |
| Visual Studio Code (extras/vscode)                         | base       | App          | Code editor                           |
| delta (delta)                                              | base       | App          | Syntax-highlighted diffs              |
| less (less)                                                | base       | App          | Pager utility                         |
| jq (jq)                                                    | base       | App          | JSON processor                        |
| uv (uv)                                                    | base       | App          | Python package manager                |
| ms-vscode.powershell                                       | base       | VS Code      | PowerShell language support           |
| ms-vscode-remote.remote-wsl                                | base       | VS Code      | Open folders inside WSL               |
| davidanson.vscode-markdownlint                             | base       | VS Code      | Markdown linting                      |
| esbenp.prettier-vscode                                     | base       | VS Code      | Code formatter                        |
| redhat.vscode-yaml                                         | base       | VS Code      | YAML language support                 |
| mechatroner.rainbow-csv                                    | base       | VS Code      | Colored columns for CSV files         |
| Starship (starship)                                        | shell      | App          | Cross-shell prompt                    |
| zoxide (zoxide)                                            | shell      | App          | Smart directory navigation            |
| yazi (yazi)                                                | shell      | App          | TUI file manager                      |
| scoop-completion (extras/scoop-completion)                 | shell      | App          | Scoop command completion              |
| fzf (fzf)                                                  | shell      | App          | Fuzzy finder                          |
| fd (fd)                                                    | shell      | App          | Fast file search                      |
| ripgrep (ripgrep)                                          | shell      | App          | Fast text search                      |
| eza (eza)                                                  | shell      | App          | Modern ls replacement                 |
| bat (bat)                                                  | shell      | App          | Syntax-highlighting cat               |
| onefetch (extras/onefetch)                                 | shell      | App          | Repo summary in terminal              |
| lazygit (extras/lazygit)                                   | shell      | App          | TUI for Git                           |
| gitql (gitql)                                              | shell      | App          | Query Git repos with SQL-like syntax  |
| GitHub CLI (gh)                                            | shell      | App          | GitHub from the terminal              |
| Gitleaks (gitleaks)                                        | shell      | App          | Secret scanner for Git repos          |
| Terminal-Icons                                             | shell      | Module       | File and folder icons in terminal     |
| PSfzf                                                      | shell      | Module       | PowerShell integration for fzf        |
| posh-git                                                   | shell      | Module       | Git prompt enhancements               |
| yazi-rs/plugins:full-border                                | shell      | Yazi plugin  | Full border for yazi panes            |
| Microsoft .NET SDK (dotnet-sdk)                            | sdk        | App          | .NET SDK, latest release              |
| dotnet-core-uninstall (dotnet-core-uninstall)              | sdk        | App          | Remove old .NET SDKs and runtimes     |
| Node.js (nodejs)                                           | sdk        | App          | JavaScript runtime                    |
| Python (python)                                            | sdk        | App          | Python runtime                        |
| mkcert (extras/mkcert)                                     | sdk        | App          | Locally trusted dev certificates      |
| powershell-yaml                                            | sdk        | Module       | YAML parsing for PowerShell           |
| Pester                                                     | sdk        | Module       | PowerShell testing framework          |
| dotnet-ef (dotnet-ef)                                      | sdk        | Tool         | EF Core migrations CLI                |
| dotnet-reportgenerator (dotnet-reportgenerator-globaltool) | sdk        | Tool         | Coverage report generator             |
| dotnet-outdated (dotnet-outdated-tool)                     | sdk        | Tool         | Check outdated NuGet packages         |
| dotnet-user-secrets (dotnet-user-secrets)                  | sdk        | Tool         | Manage user secrets                   |
| dotnet-dev-certs (dotnet-dev-certs)                        | sdk        | Tool         | Manage dev HTTPS certs                |
| gitversion (gitversion.tool)                               | sdk        | Tool         | Semantic version from git             |
| dotnet-coverage (dotnet-coverage)                          | sdk        | Tool         | Collect code coverage                 |
| dotnet-trace (dotnet-trace)                                | sdk        | Tool         | Performance tracing                   |
| dotnet-counters (dotnet-counters)                          | sdk        | Tool         | Monitor performance counters          |
| dotnet-dump (dotnet-dump)                                  | sdk        | Tool         | Dump process analysis                 |
| dotnet-stack (dotnet-stack)                                | sdk        | Tool         | Managed stack trace tool              |
| refitter                                                   | sdk        | Tool         | Refit client generator from OpenAPI   |
| ms-dotnettools.csdevkit                                    | sdk        | VS Code      | C# Dev Kit for .NET development       |
| ms-python.python                                           | sdk        | VS Code      | Python language support               |
| Ubuntu-24.04                                               | sdk        | WSL distro   | Linux distro for WSL                  |
| Rancher Desktop (extras/rancher-desktop)                   | containers | App          | Container engine (WSL) and docker CLI |
| lazydocker (lazydocker)                                    | containers | App          | TUI for Docker                        |
| DockerCompletion                                           | containers | Module       | Docker command completion             |
| ms-azuretools.vscode-containers                            | containers | VS Code      | Manage containers and images          |
| ms-vscode-remote.remote-containers                         | containers | VS Code      | Develop inside dev containers         |
| JetBrains Rider (extras/rider)                             | apps       | App          | .NET IDE                              |
| Google Chrome (extras/googlechrome)                        | apps       | App          | Web browser                           |
| Postman (extras/postman)                                   | apps       | App          | API client                            |
| NuGet Package Explorer (extras/nuget-package-explorer)     | apps       | App          | Explore and manage NuGet packages     |
| Vagrant (vagrant)                                          | apps       | App          | VM environments for testing           |
| Claude Code (claude-code)                                  | ai         | App          | AI coding assistant CLI               |
| GitHub Copilot CLI (copilot-cli)                           | ai         | App          | GitHub's AI coding agent CLI          |
| Plannotator (plannotator)                                  | ai         | App          | Visual review of AI plans             |
| graphifyy[office]                                          | ai         | uv tool      | Codebase knowledge graph builder      |
| anthropic.claude-code                                      | ai         | VS Code      | Claude Code inside VS Code            |
<!-- END:packages -->

---

See key bindings and shortcuts here: [docs/terminal-bindings.md](docs/terminal-bindings.md)
