#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# The Ctrl+r preview runs on every cursor move over history: it may show help, but must never run the entry itself.
# It runs in a child pwsh, as fzf starts it; a temp folder on PATH holds the probes.
Describe 'Ctrl+r history preview' {

    BeforeAll {
        $script = (Resolve-Path "$PSScriptRoot/../../../home/dot_config/fzf/fzf-ctrlr-preview.ps1").Path

        function Invoke-Preview([string]$Line) {
            pwsh -NoLogo -NoProfile -File $script -Line $Line *>&1 | Out-String
        }
    }

    BeforeEach {
        $dir = Join-Path ([IO.Path]::GetTempPath()) "ctrlr-$([guid]::NewGuid())"
        New-Item -ItemType Directory $dir | Out-Null
        $marker = Join-Path $dir 'ran.txt'
        # A batch file ignores --help: if the preview starts it, it leaves the marker
        Set-Content (Join-Path $dir 'deploy.cmd') "@echo ran> `"$marker`""
        Copy-Item (Join-Path $env:SystemRoot 'System32\whoami.exe') (Join-Path $dir 'probe.exe')
        $oldPath = $env:PATH
        $env:PATH = "$dir;$env:PATH"
    }

    AfterEach {
        $env:PATH = $oldPath
        Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'does not run a batch file, shows where it is' {
        $out = Invoke-Preview 'deploy.cmd --force'

        $marker | Should -Not -Exist
        $out | Should -Match ([regex]::Escape((Join-Path $dir 'deploy.cmd')))
    }

    It 'does not run a program given by path, shows where it is' {
        $probe = Join-Path $dir 'probe.exe'

        $out = Invoke-Preview "$probe /all"

        # whoami /all would print its USER INFORMATION section
        $out | Should -Not -Match 'USER INFORMATION'
        $out | Should -Match ([regex]::Escape($probe))
    }

    It 'does not evaluate an expression' {
        # No spaces, so the whole expression is the entry's first word
        $out = Invoke-Preview "`$(ni('$marker'))"

        $marker | Should -Not -Exist
        $out | Should -Match '^\s*$'
    }

    It 'shows the value of an environment variable' {
        $env:CTRLR_PREVIEW_PROBE = 'probe-value'
        try { Invoke-Preview '$env:CTRLR_PREVIEW_PROBE' | Should -Match 'probe-value' }
        finally { Remove-Item Env:CTRLR_PREVIEW_PROBE }
    }

    It 'shows --help of an .exe found on PATH by name' -Skip:(-not (Get-Command bat -ErrorAction Ignore)) {
        Invoke-Preview 'git status' | Should -Match 'usage: git'
    }

    It 'shows nothing for an unknown command' {
        Invoke-Preview 'no-such-command-ctrlr x' | Should -Match '^\s*$'
    }
}
