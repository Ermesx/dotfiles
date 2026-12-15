# Spec: fzf commands in cmd, shared options in one file

Issue: [#91](https://github.com/Ermesx/dotfiles/issues/91) · Status: Accepted · Date: 2026-12-15 ·
Plan: [`fzf-shell-options.plan.md`](fzf-shell-options.plan.md)

## Goal

The PSFzf Git pickers show their previews again, every fzf mode runs its commands in the fastest shell that can do
the job, and the shared fzf look is defined once and reaches every picker, `zi` included.

## Problem

- `home/dot_profile/_env-variables_profile.ps1` sets `$env:SHELL` to Git's `bin\bash.exe`. fzf on Windows runs
  `--preview` / `execute` / `transform` / `reload` through `--with-shell`, else `$SHELL -c`, else `cmd /s/c`, and
  quotes `{}` for the shell it detects from the executable name (cmd, pwsh, otherwise POSIX). PSFzf builds its Git
  commands for cmd with an unquoted Windows path to `bash.exe`; under `bash -c` the backslashes are eaten
  (`C:Users<user>scoop…bash.exe: command not found`). Broken: `Ctrl+g` then `Ctrl+f` / `Ctrl+h` / `Ctrl+b`, and
  `alt-s` / `alt-r` in the Git files picker.
- Every mode file repeats a 13–14 line style block and starts with `--style="default"`, which resets `--info`,
  `--highlight-line`, the header border and the preview border from the default opts.
- zoxide replaces `FZF_DEFAULT_OPTS` with `_ZO_FZF_OPTS`, so `zi` inherits no shared style; setting `_ZO_FZF_OPTS`
  also drops zoxide's defaults (`--exact --no-sort --keep-right --exit-0 --cycle`), so `zi` loses frecency order.
- The `Ctrl+t` preview label `echo ' [{}] '` is broken even under bash (the manual quotes break fzf's quoting:
  `home\dot_config\x.txt` shows as `[homedot_configx.txt]`), and its label and footer binds run synchronously
  (`transform-*`), blocking fzf for ~95 ms on every cursor move.

Measured on the host (median of 20 runs, fzf 0.75.0, PSFzf 2.7.9, zoxide 0.10.0):

| Command | ms |
|---|---|
| `cmd /c echo x` | 12 |
| Git `bin\bash.exe -c "echo x"` | 37 |
| `pwsh -NoLogo -NoProfile -Command echo x` | 248 |
| `Ctrl+t` label + footer: bash, synchronous / cmd, `bg-transform-*` | ~95 blocking / ~60 in background |
| `zi` preview: bash `$(… \| cut -f2)` / cmd `{2..}` | 160 / 85 |

## Decisions

- **D1 No global `SHELL`.** fzf falls back to cmd, which PSFzf's commands are written for and for which fzf quotes
  `{}`. Nothing else on the host reads `SHELL` from this profile: it is not set in User/Machine scope, yazi and
  lazygit/lazydocker run cmd on Windows, chezmoi pins `[cd] command = "pwsh"`, PSFzf resolves bash itself.
- **D2 pwsh only in `Ctrl+r`.** `--with-shell="pwsh -NoLogo -NoProfile -Command"` stays, because the preview shows
  `Get-Help` for cmdlets, functions and aliases in history. The preview is asynchronous, so its ~330 ms delays the
  preview, not typing. Every other mode runs in cmd. This replaces the earlier choice to pin bash with
  `--with-shell` in `Ctrl+t` and `zi`: bash is slower, needed templates (`--with-shell` neither expands variables
  nor allows a path with spaces) and gives no capability cmd lacks there.
- **D3 Shared options in one file, read by fzf.** `~/.config/fzf/fzf-default-opts` (plain file; the `.tmpl` never
  held a template expression) is passed through `FZF_DEFAULT_OPTS_FILE`, which fzf reads before `FZF_DEFAULT_OPTS`
  also when zoxide overwrites the latter. The profile sets it only if the file exists: a missing file makes every
  fzf call exit 2. The profile no longer sets `FZF_DEFAULT_OPTS`.
- **D4 Mode files hold only what differs.** Border label, preview, binds, footer and mode-specific colours. No
  `--style` (it would reset the shared options) and no `#` comments (the profile flattens a mode file into one
  line, so a comment would swallow the rest). The shared file may have comments.
- **D5 Shared look.** `--info="right"`, `--highlight-line` and `--preview-border="rounded"` (fzf's Windows default
  is sharp) move into the shared file and so apply to every picker, including `Ctrl+s`, Tab completion and the Git
  pickers.
- **D6 `Ctrl+t` in cmd, in the background.** Label `for %i in ({}) do @echo  [%~i] ` (strips the quotes fzf adds
  for cmd), footer `"%FZF_FILE_EXE%" --brief {}`, both as `bg-transform-*`. Its own preview line goes: it equals the
  shared `bat` preview.
- **D7 No coupling between tools.** The profile resolves Git's `usr\bin\file.exe` once and exports it separately:
  `YAZI_FILE_ONE` for yazi (unchanged) and `FZF_FILE_EXE` for fzf.
- **D8 `zi` keeps zoxide's behaviour.** `fzf-zi-opts` restores zoxide's defaults: `--exact --no-sort --keep-right
  --exit-0 --cycle --tabstop=1 --bind=ctrl-z:ignore,btab:up,tab:down`;
  the preview uses `{2..}` (zoxide always passes `--delimiter=\t --nth=2`).

## Changes

| File | Change |
|---|---|
| `home/dot_profile/_env-variables_profile.ps1` | Remove `SHELL` and `FZF_DEFAULT_OPTS`; add guarded `FZF_DEFAULT_OPTS_FILE`; one `file.exe` path exported as `YAZI_FILE_ONE` and `FZF_FILE_EXE` |
| `home/dot_config/fzf/fzf-default-opts.tmpl` | Renamed to `fzf-default-opts`; D5 options added |
| `home/dot_config/fzf/fzf-ctrlt-opts`, `fzf-ctrlr-opts`, `fzf-altc-opts`, `fzf-zi-opts` | Reduced to D4; `Ctrl+t` per D6, `zi` per D8 |
| `tests/static/FzfConfig.Tests.ps1` | New: pins D1, D3, D4, D6 (no bash constructs), D7, D8 |

## Not in scope

- The `Invoke-Expression` in `fzf-ctrlr-preview.ps1`: [#93](https://github.com/Ermesx/dotfiles/issues/93).
- Key bindings, the PSFzf module and `docs/terminal-bindings.md` stay unchanged.
- Pickers without their own preview (e.g. PSFzf PR checks) keep getting the shared `bat {}` preview, as today.

## Acceptance

Result (2026-12-15): A1–A4 checked live by the owner, A5 and A6 on the host; all pass. VM run pending.

- **A1** `Ctrl+g` then `Ctrl+f`, `Ctrl+h`, `Ctrl+b` show previews; `alt-s` / `alt-r` stage and reset a file.
- **A2** `Ctrl+t` on a file named `a b&c (1).txt`: the label shows the plain path, the footer the file type; moving
  the cursor stays responsive.
- **A3** `zi` shows the shared style and the tree preview, and lists directories in zoxide's frecency order.
- **A4** `Ctrl+r`, `Alt+c`, `Ctrl+s`, Tab completion and plain `fzf` render with the shared style: counter on the
  right, highlighted line, rounded preview border.
- **A5** With the defaults file missing, `'a','b' | fzf --filter a` prints `a` and exits 0.
- **A6** `pwsh tests/run-static-tests.ps1` passes.

## Risks

- **R1** The single-quoted `--bind='…'` values in `fzf-ctrlt-opts` reach fzf through `FZF_CTRL_T_OPTS` →
  `FZF_DEFAULT_OPTS` (env), while they were tested only as CLI arguments. Covered by A2.
- **R2** The cmd label and footer were verified with synchronous `transform-*` and without a terminal; the
  `bg-transform-*` variants have not been seen on screen. Covered by A2.
- **R3** A file name containing `%` was not tested under cmd.
