#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# Documents redirected (OneDrive Known Folder Move): a stub at the real Documents dot-sources the deployed profile.
# The script runs in a child pwsh because it ends with `exit`; DOTFILES_DOCUMENTS stands in for the real Documents.
Describe 'profile redirect after apply' {

    BeforeAll {
        $script = (Resolve-Path "$PSScriptRoot/../../../home/.chezmoiscripts/windows/run_after_profile-redirect.ps1").Path
        $oldValue = $env:DOTFILES_DOCUMENTS

        function Invoke-Redirect([string]$Documents) {
            $env:DOTFILES_DOCUMENTS = $Documents
            pwsh -NoLogo -NoProfile -File $script *>&1 | Out-String
        }
    }

    BeforeEach {
        $documents = Join-Path ([IO.Path]::GetTempPath()) "redirect-$([guid]::NewGuid())"
        New-Item -ItemType Directory $documents | Out-Null
        $stub = Join-Path $documents 'PowerShell\Microsoft.PowerShell_profile.ps1'
    }

    AfterEach {
        Remove-Item $documents -Recurse -Force -ErrorAction SilentlyContinue
    }

    AfterAll {
        $env:DOTFILES_DOCUMENTS = $oldValue
    }

    It 'does nothing when Documents is not redirected' {
        Invoke-Redirect (Join-Path $HOME 'Documents') | Should -BeNullOrEmpty
    }

    It 'writes a stub that dot-sources the deployed profile, once' {
        Invoke-Redirect $documents | Should -Match 'Redirecting the PowerShell profile'
        Get-Content -Raw $stub | Should -Match ([regex]::Escape('"$HOME\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"'))

        Invoke-Redirect $documents | Should -BeNullOrEmpty
    }

    It 'forwards to the deployed profile when it exists and stays silent when it does not' {
        # A fake $HOME keeps the fixture away from the runner's real profile; the stub resolves $HOME when it runs
        $fakeHome = Join-Path $documents 'home'
        Invoke-Redirect $documents | Out-Null
        $load = "Set-Variable HOME '$fakeHome' -Force; . '$stub'; `$global:RedirectProbe"

        pwsh -NoLogo -NoProfile -Command $load 2>&1 | Should -BeNullOrEmpty

        $deployed = Join-Path $fakeHome 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1'
        New-Item -ItemType Directory (Split-Path $deployed) -Force | Out-Null
        Set-Content $deployed '$global:RedirectProbe = "loaded"'
        pwsh -NoLogo -NoProfile -Command $load 2>&1 | Should -Be 'loaded'
    }

    It 'never overwrites a profile that is not its own' {
        New-Item -ItemType Directory (Split-Path $stub) | Out-Null
        Set-Content $stub 'Write-Host "mine"'

        Invoke-Redirect $documents | Should -Match 'not redirected'
        (Get-Content -Raw $stub).Trim() | Should -Be 'Write-Host "mine"'
    }
}
