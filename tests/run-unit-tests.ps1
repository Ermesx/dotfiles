# Unit tests of the profile modules and admin scripts: every subfolder of tests/windows, against the working copy.
# The *.Tests.ps1 files directly in tests/windows check a finished install and belong to execute-pester.ps1.

# Without the prefix Import-Module loads the copy installed in ~/Documents, not the code under test
$env:PSModulePath = "$PSScriptRoot\..\home\readonly_Documents\PowerShell\Modules;$env:PSModulePath"

Import-Module Pester -MinimumVersion 6.0.0
# -CI: exit non-zero on a failed test, so a red test fails the CI step
Invoke-Pester -Path (Get-ChildItem "$PSScriptRoot\windows" -Directory).FullName -Output Detailed -CI
