# Runs the host-side tests (tests/static and every subfolder of tests/windows) in one Invoke-Pester call, against the
# working copy's modules. The *.Tests.ps1 files directly in tests/windows check a finished install and are left to
# the post-apply run. Works from any current directory.
#   -Output  Pester output verbosity (default Detailed)
#   -CI      exit non-zero when any test fails
param (
    [string]$Output = 'Detailed',
    [switch]$CI
)

# tests/static, then each subfolder of tests/windows: a new test folder is picked up without any other edit
function Get-UnitTestPath([string]$Root) {
    Join-Path $Root 'tests/static'
    Get-ChildItem (Join-Path $Root 'tests/windows') -Directory | Sort-Object Name | ForEach-Object FullName
}

$ErrorActionPreference = 'Stop'

try {
    Import-Module Pester -MinimumVersion 6.0.0
}
catch {
    throw "Pester 6 is required. Install it with: Install-Module Pester -MinimumVersion 6.0.0 -Scope CurrentUser -Force -SkipPublisherCheck"
}

# Without the prefix Import-Module loads the copy installed in ~/Documents, so the tests would exercise installed
# code. Process scope only
$root = Split-Path $PSScriptRoot -Parent
$env:PSModulePath = "$root\home\readonly_Documents\PowerShell\Modules;$env:PSModulePath"

Invoke-Pester -Path (Get-UnitTestPath $root) -Output $Output -CI:$CI
