# Runs the host-side tests (tests/static and every subfolder of tests/windows) in one Invoke-Pester call, against the
# working copy's modules. The *.Tests.ps1 files directly in tests/windows check a finished install and are left to
# the post-apply run. Works from any current directory.
#   -Output  Pester output verbosity (default Detailed)
#   -CI      exit non-zero when any test fails
param (
    [string]$Output = 'Detailed',
    [switch]$CI
)

$ErrorActionPreference = 'Stop'

try {
    Import-Module Pester -MinimumVersion 6.0.0
}
catch {
    throw 'Pester 6 is required. Install it with: Install-Module Pester -MinimumVersion 6.0.0 -Scope CurrentUser -Force -SkipPublisherCheck'
}

# Without the prefix Import-Module loads the copy installed in ~/Documents, so the tests would exercise installed
# code. Process scope only
$env:PSModulePath = "$PSScriptRoot\..\home\readonly_Documents\PowerShell\Modules;$env:PSModulePath"

# A new test folder under tests/windows is picked up without any other edit
$paths = @("$PSScriptRoot/static") + (Get-ChildItem "$PSScriptRoot/windows" -Directory).FullName

Invoke-Pester -Path $paths -Output $Output -CI:$CI
