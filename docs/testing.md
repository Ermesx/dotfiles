# Testing

Three layers, from the most to the least frequent. Design and decisions: [`specs/three-layer-testing.md`](specs/three-layer-testing.md).

| Layer | What it proves | Where | When | Command |
|---|---|---|---|---|
| **Static** | Every template renders; no decryption when `CI` is set; `packages.yaml` schema; every Scoop item exists in its bucket; doc links resolve | Host and CI | Every change | `pwsh tests/run-static-tests.ps1` |
| **Unit** | Profile modules and admin scripts, with mocks | Host and CI | Every change to them | `pwsh tests/run-unit-tests.ps1` |
| **CI** (`.github/workflows/tests.yml`, `ci.yml`) | `tests.yml`: static + unit. `ci.yml`, in parallel: a real `chezmoi init --apply` on a clean `windows-latest`, then the post-apply tests | GitHub Actions | PRs to `develop`, pushes to `develop`; `ci.yml` not for changes to `docs/**` or Markdown outside `home/` only | Runs by itself; `workflow_dispatch` to rerun |
| **VM** | `install.ps1` end to end as a **standard user** (no admin), including decryption | Vagrant VM | Before large changes | See *VM* |

## Static layer

`tests/static/StaticChecks.psm1` holds the checks; each `*.Tests.ps1` runs a check against the repo (expects
nothing) and against a `TestDrive:` fixture with a planted fault (expects it reported), so a green run also proves
the check can go red. The Scoop check needs the network (HEAD requests to `raw.githubusercontent.com`, no token);
only HTTP 404 means a missing package, anything else is reported as a network error.

Every chezmoi call in these tests uses a temporary config whose age identity does not exist. The host's own key is
never used, so a check that would decrypt fails on the host exactly as in CI.

## Never decrypt in CI

The repo is public (rule in [`AGENTS.md`](../AGENTS.md)). GitHub sets `CI=true`, and the
`{{ if eq (env "CI") "true" }}` block in `home/.chezmoiignore` drops every target that needs decryption (any other
value keeps them managed, so a stray `CI=1` on a real machine cannot silently drop the identity):

| Target | Why |
|---|---|
| `.ssh` (whole folder) | Holds the encrypted key pair; nothing else under it belongs on a runner |
| `.config/git/user.gitconfig` | Git identity and signing key, decrypted from `.encrypted-data.toml.age`; `.gitconfig` includes it, and git skips the missing file |
| `.config/git/allowed_signers` | The SSH signing key and its email, for local signature checks; built from the same decrypted sources as `user.gitconfig` |
| `.chezmoiscripts/windows/decrypt-private-key.ps1`, `.chezmoiscripts/linux/decrypt-private-key.sh` | Decrypt the age identity with a passphrase |
| `.chezmoiscripts/windows/add-ssh-key.ps1` | Uses the decrypted private key |
| `.chezmoiscripts/windows/install-wsl.ps1` | Not decryption: the hosted runner cannot install a WSL distro |

`tests/static/NoDecryptInCi.Tests.ps1` fails when, with `CI=true`, a managed file is `encrypted_*` or calls
decrypt (`{{ … decrypt … }}` or `chezmoi age decrypt`), when one of chezmoi's own files (config template, data,
externals, ignore files, shared templates) does, or when the set of targets the block drops differs from this table. **Adding a decryption point** (e.g. a new
encrypted file or a template that decrypts): add its target to the block and to the test's expected list, then to this table. The workflow also fails if
an age identity, `~/.ssh/id_ed25519`, `~/.config/git/user.gitconfig`, `~/.config/git/allowed_signers`, a git
`user.signingkey` or a git `user.email` (read with `--includes`) exists on the runner. The one `user.email` it allows
is the test work email the apply step passes (`ci-work@example.invalid`, not a secret): a decrypted real email
differs from it and still fails the step.

## CI

Two workflows on `windows-latest`, running in parallel, no secrets, `contents: read`. Both start by asserting no
identity.

- `tests.yml`: chezmoi (its own installer, no Scoop: the static tests read Scoop manifests over HTTP and the unit
  tests mock `scoop`) and Pester 6 → static and unit tests, on every change. Docs-only changes need it too: the
  static tests check doc links.
- `ci.yml`: Scoop (`irm | iex`; its installer allows the elevated runner when `CI` is set) → chezmoi and Pester 6 →
  the no-decryption guard (`NoDecryptInCi.Tests.ps1` alone, a few seconds, so a bad change is stopped
  before anything is applied even though the full static run is in the other workflow) → apply with `install.ps1` →
  post-apply tests (`Installed-Apps-Modules.Tests.ps1`, `Profile.Tests.ps1`, `GitIdentityApplied.Tests.ps1`) →
  assert nothing was decrypted. Its `paths` filter skips it when a change touches only `docs/**` or Markdown files
  outside `home/` (`home/**` is listed last, so Markdown that apply deploys, such as `home/dot_claude/CLAUDE.md`,
  still triggers it). `develop` has no required checks, so a skipped run blocks nothing; making `ci` a required
  check would need a different skip mechanism, as a path-filtered workflow never reports.

Apply works like the VM: the checkout is copied to `~/.local/share/chezmoi`, then `install.ps1` runs. `chezmoi init`
finds a git repo there and skips the clone, so the PR's commit is applied, not the default branch. Scoop is already
installed, so `install.ps1` skips that part; with `CI=true` it passes `--no-tty` to `chezmoi init` (no TTY on a runner;
answers are read from stdin, so a prompt there would fail with EOF). The apply step sets
`DOTFILES_GIT_WORK_EMAIL=ci-work@example.invalid`, so the runner is a work machine and the work-email path runs end to
end.

Speed:
- Every step runs with `pwsh -NoProfile`, as the built-in `pwsh` shell loads the profile, which apply installs.
- A newer push to a PR cancels that PR's run still in progress (`concurrency`); pushes to `develop` all finish.
- No download cache: measured with a warm `~/scoop/cache` (1.3 GB), apply took as long as without it (4m10s vs
  4m03s), as extraction, not download, takes the time.
- The apply step selects `DOTFILES_PROFILES=shell,sdk,ai` and `DOTFILES_PICKS_AI=claude-code`, so the heavy
  profiles (`apps` alone was ~8 min) are not installed. The static layer still checks their manifests, and the VM
  installs them. The post-apply tests read the view with the stored selection and check only what was selected.

The runner is elevated, so CI does **not** prove that apply works without admin; the VM does.

## VM

- `cd tests; vagrant up dotfiles-windows --provision` (`vagrant reload --provision` on an existing VM). The
  provisioner creates the standard user `dotfiles` (password `dotfiles`, local throwaway VM only) and shares the repo
  root at `C:\dotfiles-src`. Start it from the main checkout, not a worktree: a worktree's `.git` is a file that
  points to a host path.
- Log in to the VM window as `dotfiles` and run
  `powershell -ExecutionPolicy Bypass -File C:\vagrant\run-tests.ps1 -BRANCH <branch>`; answer the key passphrase.
  Select profiles with `-Profiles shell,sdk,ai -Picks 'ai=claude-code'` (passed to `chezmoi init` as
  `DOTFILES_PROFILES` / `DOTFILES_PICKS_<PROFILE>`); without them init prompts. Under `-File` every argument is one string, so
  profiles are separated by `,` (a console array works too), picks as `profile=label,label` parts separated by `;`
  (`-Picks 'ai=claude-code;apps=rider,postman'`). `-WorkEmail <email>` makes the VM a work machine
  (`DOTFILES_GIT_WORK_EMAIL`); without it the VM is private, or keeps the stored answer. The runner clears `DOTFILES_*`
  from the session first, then sets the ones of this run, and also installs Pester for `pwsh`.
  `run-tests.ps1` replaces `~\.local\share\chezmoi` with a fresh copy of `C:\dotfiles-src` on every run (uncommitted
  changes included), so `chezmoi init` skips the clone; for the `vagrant` account the share in its profile is used as before.
- `run-tests.ps1` downloads only `install.ps1` from GitHub (`.../refs/heads/<branch>/install.ps1`), so push changes
  to `install.ps1` before testing them.
- After the run, check: all Pester tests pass, no UAC prompt, `git config user.name` / `user.email` are set and a
  signed commit verifies (never print `user.signingkey`), the apply output ends with the administrator reminder.
  With `-WorkEmail`, also: in a scratch repo `user.email` is the work email for a non-github.com remote and for no
  remote, and the personal email for `https://github.com/…`, `git@github.com:…` and `ssh://git@github.com/…`; a
  signed commit under each email passes `git verify-commit`.
- Run the admin scripts from a second, administrator account, as an IT administrator would.

Tests under `tests/windows/` that check a completed install (`Installed-Apps-Modules.Tests.ps1`,
`Profile.Tests.ps1`) run after apply only: in CI and in the VM.

## Test scripts

One script per job, all in `tests/`, without parameters. The two host-side ones exit non-zero on a failed test
(`Invoke-Pester -CI` is built in), so a red test fails the CI step. All work from any current directory. CI runs the
first two as separate steps of `tests.yml`; the "Post-apply tests" step lists its own files and does not call `execute-pester.ps1`
(a different scope, see below).

| Script | Runs | Where |
|---|---|---|
| `run-static-tests.ps1` | `tests/static` | Host, CI |
| `run-unit-tests.ps1` | Every **subfolder** of `tests/windows` (`Write-Pretty/`, `StepProgress/`, `PackageUpdates/`, `AdminSetup/`, …); a new subfolder needs no other edit | Host, CI |
| `execute-pester.ps1` | All of `tests/windows` (root files and subfolders), after `chezmoi apply`, against the installed modules | VM |

The static and unit scripts find their tests by themselves and CI only calls them, so adding a test file or folder
there needs no other edit. The CI post-apply step runs only the three root files, named in `ci.yml`, so a new
post-apply file is added there by hand.

The unit script prepends the source module directory to `PSModulePath` for its own process, so `Import-Module` loads
the working copy; without it the *installed* copy from `~/Documents` would be tested. Only Pester 6 is supported; the
test files enforce it with `#Requires`. The `*.Tests.ps1` files directly in `tests/windows` check a finished install
and run after apply only.

The `PackageUpdates` tests mock `scoop`, `dotnet`, `dotnetup`, `uv`, `ya`, `code`, the Gallery, NuGet and Microsoft's
.NET release index; real updates are checked in the VM. The admin-setup tests mock `wsl`, `ssh-add`, the service and
the registry, and run the aggregate against stub item scripts; the real admin scripts run only in the VM.
