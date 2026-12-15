# Script for Ctrl+R: shows help for the command a history entry starts with. It runs on every cursor move, so it
# must never run the entry itself.
param([string] $Line)

$commandName = (($Line -replace "`r?`n", '').TrimStart() -split '\s+')[0]
if ( [string]::IsNullOrWhiteSpace($commandName)) {
    return
}

# An environment variable shows its value; any other expression is code and is not evaluated
if ($commandName -match '^\$env:(\w+)$') {
    return [Environment]::GetEnvironmentVariable($Matches[1])
}
if ($commandName.StartsWith('$')) {
    return
}

$command = Get-Command -Name $commandName -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $command) {
    return
}

# Console programs print help for --help; window apps (PE Subsystem 2, e.g. notepad, explorer) ignore it and open.
# Scoop shims carry the subsystem of the app they start.
function Test-ConsoleProgram([string]$Path) {
    try {
        $stream = [IO.File]::OpenRead($Path)
        $reader = [IO.BinaryReader]::new($stream)
        $stream.Position = 0x3C
        $stream.Position = $reader.ReadInt32() + 0x5C
        return $reader.ReadUInt16() -eq 3
    }
    catch {
        return $false
    }
    finally {
        if ($stream) { $stream.Dispose() }
    }
}

if ($command.CommandType -ne 'Application') {
    Get-Help $commandName -ErrorAction SilentlyContinue | bat -l man --style=plain | Out-String
}
# Only a console .exe found on PATH by its bare name is started with --help: batch files, window apps, paths (also
# drive-relative such as C:tool.exe) and wildcards resolve to programs that may ignore --help and just run
elseif ($command.Extension -eq '.exe' -and $commandName -match '^[\w.-]+$' -and (Test-ConsoleProgram $command.Source)) {
    & $command.Source --help 2>&1 | bat -l man --style=plain | Out-String
}
else {
    $command.Source
}
