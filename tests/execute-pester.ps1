Import-Module Pester -MinimumVersion 6.0.0

# Update the PATH environment variable to make sure all installed programs are accessible
$userPath = [System.Environment]::GetEnvironmentVariable("PATH", "User")
$machinePath = [System.Environment]::GetEnvironmentVariable("PATH", "Machine")
$env:PATH = "$userPath;$machinePath"

# Run tests after the installation script
Invoke-Pester -Path "$PSScriptRoot\windows" -Output Detailed
