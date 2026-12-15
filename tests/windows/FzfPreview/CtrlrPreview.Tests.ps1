#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# The Ctrl+r preview runs on every cursor move over history: it may show help, but must never run the entry itself.
# It runs in a child pwsh, as fzf starts it, from a temp folder that is also on PATH and holds the probes. Entries name
# the probes relative to that folder, so a space in the temp path cannot split them.
Describe 'Ctrl+r history preview' {

    BeforeAll {
        $script = (Resolve-Path "$PSScriptRoot/../../../home/dot_config/fzf/fzf-ctrlr-preview.ps1").Path

        function Invoke-Preview([string]$Line) {
            Push-Location $probeDir
            try { (pwsh -NoLogo -NoProfile -File $script -Line $Line *>&1 | Out-String).Trim() }
            finally { Pop-Location }
        }
    }

    BeforeEach {
        $probeDir = Join-Path ([IO.Path]::GetTempPath()) "ctrlr-$([guid]::NewGuid())"
        New-Item -ItemType Directory $probeDir | Out-Null
        $marker = Join-Path $probeDir 'ran.txt'
        # A batch file ignores --help: if the preview starts it, it leaves the marker
        $batchFile = Join-Path $probeDir 'deploy.cmd'
        Set-Content $batchFile '@echo ran> ran.txt'
        # Started with --help, whoami prints an error, so any output other than its path means it ran
        $probe = Join-Path $probeDir 'probe.exe'
        Copy-Item (Join-Path $env:SystemRoot 'System32\whoami.exe') $probe
        $oldPath = $env:PATH
        $env:PATH = "$probeDir;$env:PATH"
    }

    AfterEach {
        $env:PATH = $oldPath
        Remove-Item $probeDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'does not run a batch file, shows where it is' {
        $out = Invoke-Preview 'deploy.cmd --force'

        $marker | Should -Not -Exist
        $out | Should -Be $batchFile
    }

    It 'does not run a program given as <_>, shows where it is' -ForEach '.\probe.exe', 'prob*.exe', 'drive-relative path' {
        $line = if ($_ -eq 'drive-relative path') { "$($probeDir.Substring(0, 2))probe.exe" } else { $_ }

        Invoke-Preview "$line /all" | Should -Be $probe
    }

    # A window app ignores --help and just opens. The probe is whoami marked as a window app in its PE header
    # (Subsystem 2), so it opens no window; PowerShell does not wait for a window app, so it would print nothing.
    It 'does not run a window app found on PATH by name, shows where it is' {
        $windowApp = Join-Path $probeDir 'windowapp.exe'
        $bytes = [IO.File]::ReadAllBytes($probe)
        $subsystemOffset = [BitConverter]::ToInt32($bytes, 0x3C) + 0x5C
        $bytes[$subsystemOffset] = 2
        [IO.File]::WriteAllBytes($windowApp, $bytes)

        Invoke-Preview 'windowapp .' | Should -Be $windowApp
    }

    It 'does not evaluate an expression' {
        # No spaces, so the whole expression is the entry's first word
        $out = Invoke-Preview "`$(ni('ran.txt'))"

        $marker | Should -Not -Exist
        $out | Should -BeNullOrEmpty
    }

    It 'shows the value of an environment variable' {
        $oldProbe = $env:CTRLR_PREVIEW_PROBE
        $env:CTRLR_PREVIEW_PROBE = 'probe-value'
        try { Invoke-Preview '$env:CTRLR_PREVIEW_PROBE' | Should -Be 'probe-value' }
        finally { $env:CTRLR_PREVIEW_PROBE = $oldProbe }
    }

    # The preview pipes help through bat
    It 'shows --help of an .exe found on PATH by name' -Skip:(-not ((Get-Command git -ErrorAction Ignore) -and (Get-Command bat -ErrorAction Ignore))) {
        Invoke-Preview 'git status' | Should -Match 'usage: git'
    }

    It 'shows nothing for an unknown command' {
        Invoke-Preview 'no-such-command-ctrlr x' | Should -BeNullOrEmpty
    }
}
