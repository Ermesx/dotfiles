# fzf commands in cmd, shared options in one file Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **State (2026-12-15):** Tasks 1–2 done on `fix/91-fzf-shell`; A1–A5 checked live by the owner and on the host.
> Open: VM run. `NewPicks › lists new items per profile` fails on `develop` too, unrelated.

**Goal:** PSFzf Git previews work again, every fzf mode runs in the fastest shell that does the job, and the shared
fzf look is defined once.

**Architecture:** Configuration only. The profile stops setting `SHELL`, so fzf runs commands in cmd; `Ctrl+r`
keeps pwsh through `--with-shell`. fzf reads the shared options itself through `FZF_DEFAULT_OPTS_FILE`, so they also
reach `zi`. Mode files keep only their own lines. A static Pester file pins what a later edit could silently undo.

**Tech Stack:** chezmoi, PowerShell 7 profile, fzf 0.75.0, PSFzf 2.7.9, zoxide 0.10.0, Pester 6.

**Spec:** [`fzf-shell-options.md`](fzf-shell-options.md) (D1–D8, A1–A6, R1–R3).

## Global Constraints

- Branch `fix/91-fzf-shell` off `develop`; Conventional Commits with scope `fzf`; commit only when the owner asks;
  the last commit carries `Fixes #91`.
- Never run `chezmoi apply` or `install.ps1` on the host. Host checks: Pester, `chezmoi --source . managed`, and the
  live session of Task 2, which points env vars at the working copy.
- `*.ps1` CRLF, `*.md` LF; the fzf option files keep their current line endings. No issue numbers in code comments.
- Mode files: no `--style`, no `#` comments (D4).
- Static test command: `pwsh -NoProfile -Command 'Import-Module Pester -MinimumVersion 6.0.0; Invoke-Pester tests/static/FzfConfig.Tests.ps1 -Output Detailed'`.

## Review Focus

1. **`Ctrl+t` binds parsed from env, not CLI** (R1) → each `--bind='…'` must stay one argument. A2 in Task 2.
2. **Awkward file names under cmd** (`a b&c (1).txt`, R2) → label shows the plain path, footer the type. A2 in Task 2.
3. **Defaults file missing** (fresh machine before apply) → fzf still starts. Guard pinned in Task 1; A5 in Task 2.
4. **`--style` re-added to a mode file** → silently resets the shared look. Pinned in Task 1.
5. **`zi` with `FZF_DEFAULT_OPTS_FILE` set** → shared style plus frecency order. Pinned (`--no-sort`) in Task 1; A3
   in Task 2.

---

### Task 1: Profile, option files, static tests (D1–D8)

**Files:** `home/dot_profile/_env-variables_profile.ps1`; `home/dot_config/fzf/fzf-default-opts.tmpl` →
`fzf-default-opts` (`git mv`); `fzf-ctrlt-opts`, `fzf-ctrlr-opts`, `fzf-altc-opts`, `fzf-zi-opts`; new
`tests/static/FzfConfig.Tests.ps1`.

**Produces:** env vars `FZF_DEFAULT_OPTS_FILE` (set only if `~/.config/fzf/fzf-default-opts` exists) and
`FZF_FILE_EXE` (Git's `usr\bin\file.exe`); the profile no longer sets `SHELL` or `FZF_DEFAULT_OPTS`.
`FZF_CTRL_T_OPTS`, `FZF_CTRL_R_OPTS`, `FZF_ALT_C_OPTS`, `_ZO_FZF_OPTS` and the `FZF_*_COMMAND` vars keep their names.

- [x] `FzfConfig.Tests.ps1` (header and `BeforeAll` style as in `ProfileFragments.Tests.ps1`), written first:
  - `Describe 'fzf options'`
    - `keeps the shared options in a plain file`: `fzf-default-opts` exists, `fzf-default-opts.tmpl` does not.
    - `has no --style or comment in a mode file` (`-ForEach` the four mode files): no line matching `^\s*--style`
      or `^\s*#`.
    - `needs no bash in Ctrl+t and zi`: `fzf-ctrlt-opts` does not match `echo '`; `fzf-zi-opts` does not match
      `\$\(|cut `.
    - `keeps zoxide frecency order in zi`: `fzf-zi-opts` matches `--no-sort`.
  - `Describe 'fzf environment'` (on the profile text)
    - `does not set SHELL`: no `\$env:SHELL\s*=`.
    - `does not set FZF_DEFAULT_OPTS`: no `\$env:FZF_DEFAULT_OPTS\s*=`.
    - `sets the defaults file only if it exists`: matches
      `if \(Test-Path[^)]*\)\s*\{\s*\$env:FZF_DEFAULT_OPTS_FILE\s*=`.
    - `gives fzf its own file.exe variable`: matches `\$env:FZF_FILE_EXE\s*=`.
- [x] Run: every `It` fails on the current files.
- [x] Profile (D1, D3, D7): `$fileExe = Join-Path $gitRoot 'usr\bin\file.exe'` used for `$env:YAZI_FILE_ONE` and
  `$env:FZF_FILE_EXE`; `$fzfDefaultOpts = Join-Path $HOME '.config\fzf\fzf-default-opts'` and
  `if (Test-Path $fzfDefaultOpts) { $env:FZF_DEFAULT_OPTS_FILE = $fzfDefaultOpts }` replace the
  `FZF_DEFAULT_OPTS` line, with one comment line on why (fzf reads the file itself, so zoxide gets it too; a missing
  file would fail every fzf call); the `SHELL` line and its comment go.
- [x] Shared file (D5): today's content with `--info="right"` instead of `inline-right`, plus `--highlight-line`
  and `--preview-border="rounded"`; `--style`, `--header-border`, the `bat` preview and all colours stay.
- [x] Mode files, exactly these lines:

```text
fzf-ctrlt-opts:
--border-label=" Pick File "
--footer-border="top"
--footer-label=" File Type "
--footer-label-pos="-1"
--bind='focus:bg-transform-preview-label:for %i in ({}) do @echo  [%~i] '
--bind='focus:+bg-transform-footer:"%FZF_FILE_EXE%" --brief {}'
--color="footer-border:#6699cc,footer-label:#99ccff,footer:#87afaf"

fzf-ctrlr-opts:
--border-label=" Commands History "
--with-shell="pwsh -NoLogo -NoProfile -Command"
--preview="& \"$HOME/.config/fzf/fzf-ctrlr-preview.ps1\" -Line {}"

fzf-altc-opts:
--border-label=" Pick Directory "
--preview="eza -T -a -L 3 --colour=always --icons=always --git-ignore {}"

fzf-zi-opts:
--exact --no-sort --keep-right --exit-0 --cycle --tabstop=1 --bind=ctrl-z:ignore,btab:up,tab:down
--height=40%
--border-label=" Pick Directory "
--preview="eza -T -a -L 3 --colour=always --icons=always --git-ignore {2..}"
```

- [x] Run: `FzfConfig.Tests.ps1` all pass; `pwsh tests/run-static-tests.ps1` 0 failed;
  `chezmoi --source . managed` lists `.config/fzf/fzf-default-opts` once.
- [ ] Commit when asked: `fix(fzf): run fzf commands in cmd and share options through a defaults file`.

### Task 2: Live check (A1–A5)

Fresh `pwsh` session on the host, no `apply`: `$env:SHELL` and `$env:FZF_DEFAULT_OPTS` cleared,
`FZF_DEFAULT_OPTS_FILE` pointed at the repo's `home/dot_config/fzf/fzf-default-opts`, `FZF_FILE_EXE` at Git's
`usr\bin\file.exe`, the four mode vars set from the repo files flattened as `Get-FlatContent` does
(`-replace "[\r\n]+", " "`). Record results in the PR and tick them in the spec.

- [x] A1 Git pickers: previews for `Ctrl+f`, `Ctrl+h`, `Ctrl+b`; `alt-s` / `alt-r`.
- [x] A2 `Ctrl+t` on a temp `a b&c (1).txt`: label, footer, responsive cursor.
- [x] A3 `zi`: style, tree preview, frecency order.
- [x] A4 `Ctrl+r`, `Alt+c`, `Ctrl+s`, Tab completion, plain `fzf`: shared look.
- [x] A5 `FZF_DEFAULT_OPTS_FILE` cleared: `'a','b' | fzf --filter a` prints `a`, exit 0.
- [ ] VM run per `docs/testing.md` with `-BRANCH fix/91-fzf-shell`, or marked pending in the PR.
