#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# fzf commands run in cmd, the shared look lives in one file fzf reads itself, mode files hold only what differs
BeforeAll {
    $root = Resolve-Path "$PSScriptRoot/../.."
    $fzfDir = Join-Path $root 'home/dot_config/fzf'
    $envProfile = Join-Path $root 'home/dot_profile/_env-variables_profile.ps1'
}

Describe 'fzf options' {

    It 'keeps the shared options in a plain file' {
        Join-Path $fzfDir 'fzf-default-opts' | Should -Exist
        Join-Path $fzfDir 'fzf-default-opts.tmpl' | Should -Not -Exist
    }

    # The profile flattens a mode file into one line, so a comment would swallow the rest; --style would reset the shared look
    It 'has no --style or comment in <_>' -ForEach 'fzf-ctrlt-opts', 'fzf-ctrlr-opts', 'fzf-altc-opts', 'fzf-zi-opts' {
        $lines = Get-Content (Join-Path $fzfDir $_)

        # Several options may share a line (zi does), so --style counts anywhere it starts an option
        $lines | Should -Not -Match '(^|\s)--style\b'
        $lines | Should -Not -Match '^\s*#'
    }

    It 'needs no bash in Ctrl+t and zi' {
        Get-Content -Raw (Join-Path $fzfDir 'fzf-ctrlt-opts') | Should -Not -Match "echo '"
        Get-Content -Raw (Join-Path $fzfDir 'fzf-zi-opts') | Should -Not -Match '\$\(|cut '
    }

    # A synchronous transform blocks fzf on every cursor move
    It 'updates the Ctrl+t label and footer in the background' {
        $ctrlt = Get-Content -Raw (Join-Path $fzfDir 'fzf-ctrlt-opts')

        $ctrlt | Should -Match 'focus:bg-transform-preview-label:'
        $ctrlt | Should -Match 'bg-transform-footer:"%FZF_FILE_EXE%"'
    }

    It 'keeps zoxide frecency order in zi' {
        Get-Content -Raw (Join-Path $fzfDir 'fzf-zi-opts') | Should -Match '--no-sort'
    }
}

Describe 'fzf environment' {

    BeforeAll { $profileText = Get-Content -Raw $envProfile }

    It 'does not set SHELL' {
        $profileText | Should -Not -Match '\$env:SHELL\s*='
    }

    It 'does not set FZF_DEFAULT_OPTS' {
        $profileText | Should -Not -Match '\$env:FZF_DEFAULT_OPTS\s*='
    }

    # fzf exits 2 on every call when the file is missing; a stale value can come from an earlier load or a parent process
    It 'points fzf at the defaults file only while it exists' {
        function Get-OptsFile([string]$UserHome) {
            pwsh -NoLogo -NoProfile -Command "Set-Variable HOME '$UserHome' -Force -Scope Global
                `$env:FZF_DEFAULT_OPTS_FILE = 'C:\stale\fzf-default-opts'
                . '$envProfile'
                `$env:FZF_DEFAULT_OPTS_FILE"
        }
        $withoutFile = New-Item -ItemType Directory (Join-Path $TestDrive 'without')
        $withFile = New-Item -ItemType Directory (Join-Path $TestDrive 'with')
        $optsFile = New-Item -ItemType File (Join-Path $withFile '.config\fzf\fzf-default-opts') -Force

        Get-OptsFile $withoutFile | Should -BeNullOrEmpty
        Get-OptsFile $withFile | Should -Be $optsFile.FullName
    }

    It 'gives fzf its own file.exe variable' {
        $profileText | Should -Match '\$env:FZF_FILE_EXE\s*='
    }
}
