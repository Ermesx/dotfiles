# ADR-0006: .NET SDKs through dotnetup instead of Scoop

- **Status:** Accepted
- **Date:** 2026-12-28
- **Decider:** repository owner
- **Related:** [ADR-0003](0003-windows-packages-via-scoop.md),
  issue [#86](https://github.com/Ermesx/dotfiles/issues/86), spec [`dotnetup.md`](../specs/dotnetup.md)

## Context

I need several .NET SDKs side by side behind one `dotnet`: a repository pinned to an older SDK must build next to one
that uses the newest. Scoop cannot give me that. Each of its SDK apps is a separate root with its own `dotnet.exe` that
sees only its own SDK, and the manifest sets `MSBuildSDKsPath`, which breaks builds with any other SDK.

## Decision

**[`dotnetup`](https://learn.microsoft.com/dotnet/core/tools/dotnetup/), Microsoft's user-scope SDK manager, installs
all .NET SDKs into one root, `%LOCALAPPDATA%\dotnetup\dotnet`. `packages.yaml` declares the channels.**

- **Channels:** `lts` and `latest`, in the `sdk` profile. Other SDKs are installed on demand from the `global.json` of a
  repository, and extra runtimes per machine; neither goes into `packages.yaml`.
- **Environment, user scope only, in two layers:**
  - `dotnetup`, access mode `shell`: a block in `profile.ps1` that sets `PATH` and `DOTNET_ROOT` in every PowerShell
    session, ahead of a machine-wide .NET. chezmoi manages a different file, `Microsoft.PowerShell_profile.ps1`.
  - The install script: the managed root first in the user `PATH`, and the user `DOTNET_ROOT`, as the Scoop manifest did.
    Programs started from the Start menu, IDEs above all, load no profile and need these. `dotnetup` has no mode for
    the user `PATH`: `everywhere` changes the system `PATH` and needs elevation, against ADR-0003.
- **Trust:** no Scoop bucket used here has `dotnetup`, so the install script downloads Microsoft's `get-dotnetup.ps1`.
  It runs the file only if its Authenticode signature is valid and Microsoft's. That script then checks the SHA-512 of
  the binary; the checksum comes from the same place as the binary, so it would not be enough alone.
- **Updates:** `dotnetup` updates itself (`dotnetup self update`) and its SDKs (`dotnetup update`); `Update-DotnetSdks`
  runs both. This is a deliberate exception to "updates are Scoop's job" (ADR-0003).

## Options considered

| Option | What I install and maintain | Why not |
|---|---|---|
| **`dotnetup`** | one install script, one list of channels | — |
| Several Scoop SDK apps | one app per SDK version | Separate roots: the first on `PATH` hides the others, and `MSBuildSDKsPath` breaks them |
| `dotnet-install.ps1` | a script call per SDK, our own update and removal code | Intended for CI; it cannot uninstall, and this repo would own the updates |

## Consequences

- **A machine-wide .NET on the system `PATH` hides the SDKs from programs started from the Start menu**, because Windows
  puts the system `PATH` before the user's. PowerShell is not affected. See [packages.md](../packages.md).
- **Every .NET application of the user looks for its runtime in the managed root**, because `DOTNET_ROOT` is set. A
  runtime that the channels do not bring is added with `dotnetup runtime install`; a 32-bit application needs a variable of its own
  (see [packages.md](../packages.md)).
- `dotnetup env set` and `dotnetup env clear` remove the user `DOTNET_ROOT`; the install script sets it after its own
  `env set`.
- **`dotnetup` is a public preview.** Its commands and configuration format may change. I accept this because little
  depends on it: two install scripts and the update module. The fallback is Scoop's SDK app, with one SDK at a time.
- A process that loads no profile, such as an install script, takes its variables from `dotnetup env script`.
- `dotnet dev-certs` and `dotnet user-secrets` come with the SDK, so their separate tool packages are not declared.

## When to revisit

- `dotnetup` leaves preview, changes incompatibly or is abandoned.
- A bucket used here gets a `dotnetup` manifest: the tool can then move to the `scoop` list; the channels stay.
- `dotnetup` gets a mode for the user `PATH`: our own code for the variables then goes away.
