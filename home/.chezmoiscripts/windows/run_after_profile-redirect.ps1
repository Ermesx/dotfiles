$ErrorActionPreference = 'Stop'

# pwsh reads its profile from the real Documents folder, chezmoi deploys to ~\Documents. They differ when Documents is
# redirected (OneDrive Known Folder Move, which IT can enforce); then a one-line stub there dot-sources the deployed
# profile, which adds its own Modules to PSModulePath. Runs on every apply: the redirection can appear later.
# DOTFILES_DOCUMENTS replaces the real Documents folder (tests).

$documents = if ($env:DOTFILES_DOCUMENTS) { $env:DOTFILES_DOCUMENTS } else { [Environment]::GetFolderPath('MyDocuments') }
if ([IO.Path]::GetFullPath($documents).TrimEnd('\') -ieq (Join-Path $HOME 'Documents')) { exit 0 }

$stubPath = Join-Path $documents 'PowerShell\Microsoft.PowerShell_profile.ps1'
# Single quotes: $HOME is resolved when the stub runs, so the same file works on every machine. The guard keeps pwsh
# quiet on a machine OneDrive synced the stub to before dotfiles were applied there.
$stub = @'
$p = "$HOME\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"; if (Test-Path $p) { . $p }
'@

if (Test-Path $stubPath) {
    if ((Get-Content -Raw $stubPath).Trim() -ne $stub) {
        # Someone else's profile: never overwrite it
        Write-Host "► PowerShell profile not redirected" -ForegroundColor Yellow
        Write-Host "  '$stubPath' already exists. Move its content into ~\Documents\PowerShell\Microsoft.PowerShell_profile.ps1 or delete it, then apply again."
    }
    exit 0
}

Write-Host "► Redirecting the PowerShell profile from '$documents'" -ForegroundColor Cyan
New-Item -ItemType Directory -Force (Split-Path $stubPath) | Out-Null
Set-Content -Path $stubPath -Value $stub
