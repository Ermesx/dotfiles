#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# Documents redirected (OneDrive Known Folder Move): a stub at the real Documents forwards to the deployed profile.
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

    It 'writes a stub that forwards to the deployed profile and modules' {
        Invoke-Redirect $documents | Should -Match 'Redirecting the PowerShell profile'

        $content = Get-Content -Raw $stub
        $content | Should -Match 'dotfiles-profile-redirect'
        $content | Should -Match ([regex]::Escape("Join-Path `$HOME 'Documents\PowerShell'"))
        $content | Should -Match 'PSModulePath'
        $content | Should -Match 'Microsoft\.PowerShell_profile\.ps1'
    }

    It 'loads without errors, also when the deployed profile is missing' {
        Invoke-Redirect $documents | Out-Null
        $out = pwsh -NoLogo -NoProfile -Command ". '$stub'" 2>&1
        $errors = @($out | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })

        $LASTEXITCODE | Should -Be 0
        $errors | Should -BeNullOrEmpty -Because ($errors | Out-String)
    }

    It 'is idempotent' {
        Invoke-Redirect $documents | Out-Null
        $first = Get-Content -Raw $stub

        Invoke-Redirect $documents | Should -BeNullOrEmpty
        Get-Content -Raw $stub | Should -Be $first
    }

    It 'replaces an outdated stub of its own' {
        New-Item -ItemType Directory (Split-Path $stub) | Out-Null
        Set-Content $stub '# dotfiles-profile-redirect: old'

        Invoke-Redirect $documents | Should -Match 'Redirecting the PowerShell profile'
        Get-Content -Raw $stub | Should -Not -Match 'old'
    }

    It 'never overwrites a profile that is not its own' {
        New-Item -ItemType Directory (Split-Path $stub) | Out-Null
        Set-Content $stub 'Write-Host "mine"'

        Invoke-Redirect $documents | Should -Match 'not redirected'
        (Get-Content -Raw $stub).Trim() | Should -Be 'Write-Host "mine"'
    }
}
