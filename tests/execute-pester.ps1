# Update the PATH environment variable to make sure all installed programs are accessible
$userPath = [System.Environment]::GetEnvironmentVariable("PATH", "User")
$machinePath = [System.Environment]::GetEnvironmentVariable("PATH", "Machine")
$env:PATH = "$userPath;$machinePath"

# Run the post-apply tests: the *.Tests.ps1 files directly in tests/windows. The subfolders are unit tests, run by
# run-unit-tests.ps1. -CI: exit non-zero on a failed test, so a red test fails the CI step
$testPath = Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath "windows") -Filter "*.Tests.ps1" -File
Invoke-Pester -Path $testPath.FullName -Output Detailed -CI
