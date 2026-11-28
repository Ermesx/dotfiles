[CmdletBinding()]
param (
    [string]$GITHUB_USERNAME = 'Ermesx'
)

# Scoop and the profile need scripts to run; a Process-scope policy (e.g. -ExecutionPolicy Bypass)
# makes this report an override, which is expected
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction SilentlyContinue

if (-not (Get-Command -Name scoop -ErrorAction SilentlyContinue)) {

    # Install Scoop (it refuses to run from an elevated shell)
    Write-Host '► Installing Scoop' -ForegroundColor Cyan
    Invoke-RestMethod -Uri 'https://get.scoop.sh' | Invoke-Expression
}

# Required tools to install
$apps = @('git', 'chezmoi', 'pwsh')

# One scoop call per app: with several apps in one call Scoop exits 0 even when one failed. Scoop reports through
# Write-Host, so its output is captured and shown only on failure. This runs inside the user's own session (iex),
# so a failure is a terminating error, never exit, which would close their window. The marks are code points
# because the downloaded text has no BOM and Windows PowerShell 5.1 would misread them.
function Install-BootstrapApp {
    param ([string]$Name)

    $output = scoop install $Name *>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Write-Host "$([char]0x2717) $Name" -ForegroundColor Red
        Write-Host (($output.TrimEnd() -split '\r?\n' | ForEach-Object { "    $_" }) -join [Environment]::NewLine)
        throw "Installing '$Name' failed (scoop exit code $LASTEXITCODE)"
    }
    Write-Host "$([char]0x2713) $Name" -ForegroundColor Green
}

Write-Host "► Installing $($apps -join ', ')" -ForegroundColor Cyan
foreach ($app in $apps) { Install-BootstrapApp $app }

# Refresh PATH without needing to restart the shell
$userPath = [System.Environment]::GetEnvironmentVariable('PATH', 'User')
$machinePath = [System.Environment]::GetEnvironmentVariable('PATH', 'Machine')
$env:PATH = "$userPath;$machinePath"

# Install chezmoi and apply dotfiles. A CI runner has no TTY: chezmoi reads prompt answers from stdin there
$initArgs = @(if ($env:CI -eq 'true') { '--no-tty' })
chezmoi init --apply $GITHUB_USERNAME @initArgs
