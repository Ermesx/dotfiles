# Spec: one .NET installation with several SDKs through dotnetup

Issue: [#86](https://github.com/Ermesx/dotfiles/issues/86), part 1 · ADR: ADR-0006 (written with the implementation) ·
Status: Approved 2026-12-27 · Date: 2026-12-27 · Plan: [`dotnetup.plan.md`](dotnetup.plan.md)

## Goal

`packages.yaml` declares the .NET SDK channels; they all live in one root behind one `dotnet`, and `Update-All`
updates them together with everything else the file installs on Windows.

Existing machines are not changed by this work. Their one-off migration scripts live outside this repo.

## Decisions

Decisions 1 to 9 of the issue stand, except that decision 6 (this repo sets the user `PATH` and `DOTNET_ROOT`) is
combined with access mode `shell` instead of `none` (D1).

| # | Question | Agreed | Rejected alternative and why |
|---|---|---|---|
| D1 | Who sets `PATH` and `DOTNET_ROOT` | **Both, in user scope.** `dotnetup env set shell --shell pwsh` for PowerShell, and the install script for the user variables, which programs started from the Start menu read (changed by the owner on 2026-12-28) | `everywhere`: changes the system `PATH`, needs elevation. `shell` alone: IDEs started from the Start menu find no SDK (F10). User variables alone: a machine-wide .NET on the system `PATH` would win in PowerShell too |
| D2 | Updating `dotnetup` itself | **`dotnetup self update`** | Running the download script again: not needed, the command exists in the released build (F5) |
| D3 | Trust in the download script | **Check its Authenticode signature** (valid, signed by Microsoft) before running it | Only the SHA-512 the script checks: the checksum comes from the same place as the binary, and nothing covers the script itself |
| D4 | Apply on a machine that still has a Scoop SDK | **No detection**, as issue decision 4 says | A guard in the install script: a permanent check for a one-off state on two machines |
| D5 | IDEs | **Started in any way:** the user variables reach them (D1) | Starting them only from PowerShell |

## Facts

Verified 2026-12-27 on Windows 11 with `dotnetup` 0.3.0-preview.1.26554.3, in an isolated data directory, unless a
source is named.

| # | Fact |
|---|---|
| F1 | `dotnetup sdk install lts latest --interactive false --no-progress` installed 10.0.405 and 11.0.101 into one root in 38 s, without elevation. A repeat took 0.3 s, installed nothing and exited 0. An unknown channel exits 1. |
| F2 | `dotnetup list --format json --no-verify` returns `installSpecs` (`component`, `versionOrChannel`, `source`, `globalJsonPath`) and `installations` (`component`, `version`). |
| F3 | An interactive install without a stored access mode runs the first-use setup, which proposes `everywhere` (`InstallWorkflow.ShouldRunFirstUseOnboarding`). `env set` stores the mode, so the setup does not start. |
| F4 | Mode `shell` writes a marked block to `profile.ps1` of PowerShell 7 and of Windows PowerShell in the real Documents folder (`PowerShellEnvShellProvider`), and adds `~\.dotnetup` to the user `PATH`. chezmoi manages `Microsoft.PowerShell_profile.ps1`, a different file. The block runs `dotnetup env script`, about 25 ms per shell start. The script puts the managed root before every other `PATH` entry, the system ones included. `env set shell` also removes a user `DOTNET_ROOT` (`EnvSettingsApplier`). |
| F5 | `dotnetup self update` exits 0 when there is nothing newer. `dotnetup update` does not update `dotnetup`. |
| F6 | In a repository with `global.json` 9.0.304, `dotnetup sdk install` tracks `9.0.3xx` and the project builds with 9.0.321. With the `MSBuildSDKsPath` left by Scoop's SDK 11 the same build fails (`MSB4062`). |
| F7 | `dotnet dev-certs` and `dotnet user-secrets` work from the SDK alone. |
| F8 | `uv tool list --outdated` prints `<package> v<version> [latest: <version>]`; it has no JSON format. |
| F9 | `dotnetup env script --dotnet --shell pwsh` prints the assignments of `DOTNET_ROOT` and `PATH` for a process that loads no profile. `[Environment]::SetEnvironmentVariable` writes `PATH` back expanded, so `PATH` goes through the registry as `ExpandString`. |
| F10 | IDEs installed by Scoop, with a project pinned to 9.0.3xx. With the managed root on `PATH` and `DOTNET_ROOT` set for the process, both use the managed SDK 9.0.321. Without them neither finds an SDK (Rider also looked in a runtime-only `C:\Program Files\dotnet`), and Rider downloads its own into `~\.dotnet`. A running Rider keeps its old variables. |

## Requirements

### Packages

- **R1** `packages.yaml`: `global.profiles.sdk.dotnetup: [lts, latest]`. Removed: `dotnet-sdk`,
  `dotnet-core-uninstall`, `dotnet-dev-certs`, `dotnet-user-secrets`. The schema in `StaticChecks.psm1` allows
  `dotnetup` on `global`.
- **R2** The view has the key `dotnetup` (the channels). `tools` gets the one label `dotnetup` when a channel is
  selected; the channels are not labels.

### Installation

- **R3** `run_onchange_before_02-dotnetup.ps1.tmpl` runs before `03-dotnet-tools`, reports through `StepProgress` and
  renders empty without a channel. A failed step exits 1.
- **R4** If `~\.dotnetup\dotnetup.exe` is missing: download `https://aka.ms/dotnetup/get-dotnetup.ps1` to a temporary
  file, check its signature (D3), run it.
- **R5** Install each declared channel that is not tracked yet, with
  `dotnetup sdk install <channel> --interactive false --no-progress`.
- **R6** Before the first SDK, run `dotnetup env set shell --shell pwsh`. If it succeeded, put the managed root first in
  the user `PATH`, once, keeping the other entries and the value unexpanded, and then set the user `DOTNET_ROOT`. The
  system scope and `MSBuildSDKsPath` are never written.
- **R7** `03-dotnet-tools`, which loads no profile, takes its variables from `dotnetup env script --dotnet --shell pwsh` (F9).
- **R8** `home/dot_profile/tools/dotnet-sdk.ps1` becomes `dotnetup.ps1`; its content does not change.

### Updates (module `PackageUpdates`)

- **R9** New commands:

  | Command | Runs |
  |---|---|
  | `Update-DotnetSdks` | `dotnetup self update`, then one `dotnetup update` |
  | `Update-UvTools` | `uv tool upgrade --all` |
  | `Update-YaziPlugins` | `ya pkg upgrade` |
  | `Update-VSCodeExtensions` | `code --update-extensions` |

  The uv and VS Code commands trust the Windows certificate store for the time of the call, as their install scripts
  do; without it they fail behind the proxy at work.
- **R10** `Update-All` runs, in this order, `Update-Apps`, `Update-Modules`, `Update-DotnetSdks`,
  `Update-DotnetTools`, `Update-UvTools`, `Update-YaziPlugins`, `Update-VSCodeExtensions`. A method with no selected
  item is skipped. A failure in one does not stop the next, and the end names the methods that failed.
- **R11** `check-updates.ps1.tmpl` adds the selected methods to `$Global:PackageUpdatesDeclared`; `Update-All` reads
  them there.
- **R12** `Check-Updates` and its cache get two sections, `.NET SDKs` and `uv tools`:
  - SDKs: one row per tracked SDK channel whose newest installed version is older than the newest one in Microsoft's
    release index. `lts` and `latest` compare across major versions, `N.0` within its version. An exact version is
    never a row. A feature band (`9.0.3xx`) is a row only if the index's newest SDK is in that band.
  - uv tools: the rows of `uv tool list --outdated`, for every installed tool, declared or not, as with .NET tools.
  - A cache file written before this change reads as empty new sections.
- **R13** A static test fails when a Windows or global method of the schema has neither a command in `Update-All`
  nor an entry in the list of exceptions. The only exception is `wsl`.

### Documentation

- **R14** ADR-0006 (dotnetup instead of Scoop for .NET SDKs, including the trust in the download script). Updated:
  `docs/packages.md`, `docs/chezmoi.md`, `docs/architecture.md`, `docs/testing.md`, `ReadMe.md`, the update rule in
  `AGENTS.md`, the header of `packages.yaml`, the methods in `docs-sync.md`. `docs/packages.md` says what
  to do when an IDE finds no SDK.

## Tests

- **Static:** schema and view (R1, R2); the rendered script, its order, and that it renders empty without `sdk` (R3 to
  R7); update coverage (R13). Tests that use `dotnet-sdk` as an example move to
  another item.
- **Unit**, with `dotnetup`, `uv`, `ya`, `code` and the release index mocked: every new command, the rows of R12, and
  `Update-All` with its order, skipping, and continuing after a failure.
- **After apply** (CI and VM): the managed root has an SDK for every declared channel, and a PowerShell that loads
  `profile.ps1` finds `dotnet` there, with `DOTNET_ROOT` pointing at it. The user variables point there as well.

## Acceptance

- [ ] **A1** CI passes: static, unit, apply with the `sdk` profile, and the tests after apply.
- [ ] **A2** VM, standard user: in a new shell `dotnet --list-sdks` lists both channels from one root, and every
  declared global tool starts.
- [ ] **A3** VM: a second `chezmoi apply` installs nothing.
- [ ] **A4** VM: `Update-All` goes through every method.
- [ ] **A5** VM: `dotnetup sdk install` typed in a terminal, in a repository pinned to 9.0.3xx, does not start the
  setup, and the project builds.
- [ ] **A6** VM: Rider and VS Code from Scoop, started from the Start menu, build that project.

## Risks

| Risk | Response |
|---|---|
| `dotnetup` is a preview; commands or the configuration format may change | The dependency is limited to two install scripts and one update command. The fallback is Scoop's `dotnet-sdk` |
| A machine-wide .NET on the system `PATH` hides the SDKs from programs started from the Start menu | Documented; the entry is removed by hand |
| `DOTNET_ROOT` applies to every .NET application of the user | 64-bit runtimes they need are added with `dotnetup runtime install`; for 32-bit applications the user sets `DOTNET_ROOT(x86)` |
| The apply runs while Scoop's SDK is still installed | SDK 9 and 10 builds fail while its `MSBuildSDKsPath` exists (F6): uninstall the Scoop SDK |
| `code --update-extensions` and `ya pkg upgrade` were not run; their exit codes on failure are unknown | Checked in A4 |

## Out of scope

Part 2 of the issue (changes on the private and the work machine); the Linux install script (#12); packages inside
the WSL distro; finding .NET installations outside the managed root; runtimes in `Check-Updates` (`dotnetup update`
still updates them).
