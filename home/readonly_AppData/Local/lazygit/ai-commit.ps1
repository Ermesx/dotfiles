<#
.SYNOPSIS
    Suggests Conventional Commit messages for the staged changes, one per line.

.DESCRIPTION
    Pipes a prompt plus the whole staged diff (lockfiles and generated files skipped) to the Claude Code or GitHub
    Copilot CLI and prints the valid candidates to stdout. Called by the lazygit <c-a> custom command, but runs
    standalone:

        git add -p; pwsh -NoProfile -File ai-commit.ps1 -Provider claude -Type feat

.PARAMETER Provider
    CLI that writes the messages.

.PARAMETER Type
    Conventional Commit type forced on every candidate, or 'ai-defined' to let the model choose per candidate.

.PARAMETER Count
    How many candidates to ask for.

.PARAMETER Model
    Model alias or id passed to the CLI's --model; without it the provider's default.

.PARAMETER DryRun
    Print the prompt that would be sent instead of calling the CLI.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('claude', 'copilot')]
    [string]$Provider,
    [ValidateSet('ai-defined', 'build', 'chore', 'ci', 'docs', 'feat', 'fix', 'perf', 'refactor', 'revert', 'style', 'test')]
    [string]$Type = 'ai-defined',
    [ValidateRange(1, 20)]
    [int]$Count = 8,
    [string]$Model,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
# Empty-string native arguments (--tools '') are dropped under the legacy mode (default before pwsh 7.3).
$PSNativeCommandArgumentPassing = 'Standard'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$defaultModels = @{ claude = 'haiku'; copilot = 'mai-code-2-flash' }
if (-not $Model) { $Model = $defaultModels[$Provider] }

# Generated or low-signal files: the model gains nothing from their diff, and they dominate its size.
$exclude = @(
    '*.lock', '*lock.json', '*lock.yaml', '*.lockb', 'go.sum', '*.min.js', '*.min.css', '*.map', '*.snap'
) | ForEach-Object { ":(exclude,glob)**/$_" }

$staged = git diff --cached --name-only
if (-not $staged) {
    [Console]::Error.WriteLine('No staged changes. Stage something first.')
    exit 1
}

$stat = (git diff --cached --stat=120 -- .) -join "`n"
# One context line, renames as renames, no content of deleted files
$diffLines = git diff --cached --minimal -U1 -M -D --no-prefix --no-color --no-ext-diff -- . $exclude
# Drop header lines without information. Only between 'diff --git' and the first '@@': inside a hunk a removed
# '-- comment' also starts with '---'. Mode 100644 is an ordinary file; other modes (executable, symlink) stay.
$inHeader = $false
$diff = @(foreach ($line in $diffLines) {
    if ($line.StartsWith('diff --git ')) { $inHeader = $true }
    elseif ($line.StartsWith('@@')) { $inHeader = $false }
    if (-not $inHeader) { $line }
    elseif ($line -match '^(new|deleted) file mode 100644$') { "$($Matches[1]) file" }
    elseif ($line -notmatch '^(index |--- |\+\+\+ |(dis)?similarity index )') { $line }
}) -join "`n"
# Only generated files staged: say so instead of sending an empty section (or the diff we just filtered out).
if (-not $diff.Trim()) { $diff = '(omitted: only lockfiles or generated files are staged; infer the change from the file list)' }

# Conventional Commits 1.0.0 defines only feat and fix; for the other types it points to
# @commitlint/config-conventional, whose list and descriptions these are.
$typeDescriptions = [ordered]@{
    feat     = 'A new feature'
    fix      = 'A bug fix'
    docs     = 'Documentation only changes'
    style    = 'Changes that do not affect the meaning of the code (white-space, formatting, missing semi-colons, etc)'
    refactor = 'A code change that neither fixes a bug nor adds a feature'
    perf     = 'A code change that improves performance'
    test     = 'Adding missing tests or correcting existing tests'
    build    = 'Changes that affect the build system or external dependencies'
    ci       = 'Changes to CI configuration files and scripts'
    chore    = "Other changes that don't modify src or test files"
    revert   = 'Reverts a previous commit'
}
$allowedTypes = if ($Type -eq 'ai-defined') { @($typeDescriptions.Keys) } else { @($Type) }
$typeRule = if ($Type -eq 'ai-defined') {
    'Choose the most suitable type for each message; different messages may use different types.'
} else {
    "Every message must use the type '$Type'."
}
$typeList = ($allowedTypes | ForEach-Object { "  - ${_}: $($typeDescriptions[$_])" }) -join "`n"

$prompt = @"
You write Git commit messages that follow Conventional Commits 1.0.0. Reply with exactly $Count different candidate
messages for the staged changes below, one per line, and nothing else: no numbering, bullets, quotes, markdown or
explanations.

Format: <type>(<scope>): <description>
- $typeRule Types:
$typeList
- Always include a scope naming the affected component or area (for example auth, api, lazygit, packages).
- Use ! after the type/scope only when the changes clearly break a public API.
- Description: lowercase (except proper nouns), imperative mood ("add", not "added"), no trailing period, ideally
  under 50 characters, never over 72 for the whole line.
- Finish the thought: a complete subject, never cut off or ended with an ellipsis.
- Name the important behavior change shown by the diff, not file names.

Staged files (stat):
$stat

Staged diff:
$diff
"@

if ($DryRun) {
    $prompt
    exit 0
}

if (-not (Get-Command $Provider -ErrorAction SilentlyContinue)) {
    [Console]::Error.WriteLine("$Provider CLI not found on PATH.")
    exit 1
}

# A plain completion: run from the temp dir (no project instructions), without tools, custom instructions or built-in MCP
# servers. claude also skips session files, user settings, hooks and plugins: their definitions alone exceed the
# context window of the small models. copilot has no switch for session files.
$cliArguments = switch ($Provider) {
    'claude' {
        '-p', 'Follow the instructions on stdin.', '--model', $Model, '--tools', '', '--no-session-persistence',
        '--disable-slash-commands', '--strict-mcp-config', '--setting-sources', '', '--output-format', 'text'
    }
    # No -p: it would put the prompt on the command line, which Windows limits in length, and expand @path in the diff.
    # 'none' is no tool's name, so nothing is allowed; copilot before 1.0.115 reads an empty list as every tool.
    'copilot' {
        '-s', '--model', $Model, '--available-tools=none', '--disable-builtin-mcps', '--no-custom-instructions',
        '--no-ask-user', '--sync-session=off'
    }
}
Push-Location $env:TEMP
try {
    $raw = $prompt | & $Provider @cliArguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        [Console]::Error.WriteLine("$Provider exited with code ${LASTEXITCODE}:`n$($raw -join "`n")")
        exit 1
    }
}
finally {
    Pop-Location
}

$pattern = $allowedTypes -join '|'
$candidates = $raw -split '\r?\n' |
    ForEach-Object { ($_ -replace '^\s*(?:[-*]|\d+[.)])\s*', '').Trim().Trim('`') } |
    Where-Object { $_.Length -le 72 -and $_ -match "^($pattern)\([^)]+\)!?: \S" } |
    Select-Object -Unique -First $Count

if (-not $candidates) {
    [Console]::Error.WriteLine("No valid Conventional Commit message in the reply:`n$($raw -join "`n")")
    exit 1
}
$candidates
