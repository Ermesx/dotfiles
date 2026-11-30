$ErrorActionPreference = 'Stop'

# pwsh reads its profile from the real Documents folder (`[Environment]::GetFolderPath('MyDocuments')`), chezmoi deploys
# to ~\Documents. They differ when Documents is redirected, e.g. by OneDrive Known Folder Move, which IT can enforce
# and the user cannot switch off. Then a stub at the real location forwards to the deployed profile and modules.
# Runs on every apply (no run_once/onchange): the redirection can appear later, and the check is cheap.
# DOTFILES_DOCUMENTS replaces the real Documents folder (tests).

$marker = '# dotfiles-profile-redirect'
$deployed = Join-Path $HOME 'Documents\PowerShell'
$documents = if ($env:DOTFILES_DOCUMENTS) { $env:DOTFILES_DOCUMENTS } else { [Environment]::GetFolderPath('MyDocuments') }
$realDir = Join-Path $documents 'PowerShell'

if ([IO.Path]::GetFullPath($realDir).TrimEnd('\') -ieq [IO.Path]::GetFullPath($deployed).TrimEnd('\')) { exit 0 }

$stubPath = Join-Path $realDir 'Microsoft.PowerShell_profile.ps1'
# Single quotes: $HOME and the rest are resolved when the stub runs, so the same file works on every machine
$stub = @'
# dotfiles-profile-redirect: written by chezmoi (run_after_profile-redirect.ps1), replaced on every apply; edit the deployed profile instead
$deployed = Join-Path $HOME 'Documents\PowerShell'
if ($env:PSModulePath -notlike "*$deployed\Modules*") { $env:PSModulePath += [IO.Path]::PathSeparator + "$deployed\Modules" }
$deployedProfile = Join-Path $deployed 'Microsoft.PowerShell_profile.ps1'
if (Test-Path $deployedProfile) { . $deployedProfile }
'@

if (Test-Path $stubPath) {
    $current = Get-Content -Raw $stubPath
    if ($current -notmatch [regex]::Escape($marker)) {
        # Someone else's profile: never overwrite it
        Write-Host "► PowerShell profile not redirected" -ForegroundColor Yellow
        Write-Host "  Documents is redirected to '$documents', where '$stubPath' already exists and is not ours."
        Write-Host "  Move its content into '$(Join-Path $deployed 'Microsoft.PowerShell_profile.ps1')' or delete it, then apply again."
        exit 0
    }
    if ($current.Trim() -eq $stub.Trim()) { exit 0 }
}

Write-Host "► Redirecting the PowerShell profile from '$documents'" -ForegroundColor Cyan
New-Item -ItemType Directory -Force $realDir | Out-Null
Set-Content -Path $stubPath -Value $stub
exit 0
