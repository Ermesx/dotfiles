# Script for Ctrl+R: shows help for the command a history entry starts with. It runs on every cursor move, so it
# must never run the entry itself.
param([string] $Line)

$cmd = (($Line -replace "`r?`n", '').TrimStart() -split '\s+')[0]
if ( [string]::IsNullOrWhiteSpace($cmd)) {
    return
}

# An environment variable shows its value; any other expression is code and is not evaluated
if ($cmd -match '^\$env:(\w+)$') {
    return [Environment]::GetEnvironmentVariable($Matches[1])
}
if ($cmd.StartsWith('$')) {
    return
}

$g = Get-Command -Name $cmd -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $g) {
    return
}

if ($g.CommandType -ne 'Application') {
    Get-Help $cmd -ErrorAction SilentlyContinue | bat -l man --style=plain | Out-String
}
# Only an .exe found on PATH by its bare name is started with --help: batch files and programs given by path
# often ignore --help and would just run
elseif ($g.Extension -eq '.exe' -and $cmd -notmatch '[\\/]') {
    & $g.Source --help 2>&1 | bat -l man --style=plain | Out-String
}
else {
    $g.Source
}
