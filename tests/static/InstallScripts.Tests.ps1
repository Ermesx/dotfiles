#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# The install scripts render from the packages view: they install the selection, and a script with nothing to do renders empty
BeforeAll {
    Import-Module "$PSScriptRoot/StaticChecks.psm1" -Force
    $root = Resolve-Path "$PSScriptRoot/../.."

    function Get-RenderedScript([string]$Name, [hashtable]$Data = @{}, [switch]$NoCi) {
        # Joined: the assertions match multi-line text
        (Get-RenderedTemplate -Source $root -Path "home/.chezmoiscripts/windows/$Name" -Data $Data -NoCi:$NoCi) -join "`n"
    }
}

Describe 'install scripts follow the selection' {

    BeforeAll {
        $graphify = @{ profiles = @('ai'); picks = @{ ai = @('graphifyy[office]') } }
    }

    It 'installs base and shell only' {
        $out = Get-RenderedScript 'run_onchange_before_01-scoop.ps1.tmpl' -Data @{ profiles = @('shell') }

        foreach ($app in 'extras/vscode', 'delta', 'less', 'jq', 'starship') {
            $out | Should -Match "(?m)^\s*'$([regex]::Escape($app))'\s*$"
        }
        $out | Should -Not -Match "'nodejs'"
        $out | Should -Not -Match "'extras/rider'"
    }

    It 'installs only picked apps' {
        $out = Get-RenderedScript 'run_onchange_before_01-scoop.ps1.tmpl' -Data @{ profiles = @('apps'); picks = @{ apps = @('postman') } }

        $out | Should -Match "(?m)^\s*'extras/postman'\s*$"
        $out | Should -Not -Match "'extras/rider'"
    }

    It 'ignores CI for the selection' {
        $data = @{ profiles = @('apps'); picks = @{ apps = @('postman') } }

        Get-RenderedScript 'run_onchange_before_01-scoop.ps1.tmpl' -Data $data |
            Should -Be (Get-RenderedScript 'run_onchange_before_01-scoop.ps1.tmpl' -Data $data -NoCi)
    }

    It 'renders no WSL script without a distro' {
        (Get-RenderedScript 'run_once_before_install-wsl.ps1.tmpl' -Data @{ profiles = @('shell') }) | Should -Match '^\s*$'
        Get-RenderedScript 'run_once_before_install-wsl.ps1.tmpl' | Should -Match 'Ubuntu-24\.04'
    }

    It 'renders no yazi script without shell' {
        (Get-RenderedScript 'run_once_after_yazi-plugins.ps1.tmpl' -Data @{ profiles = @('sdk') }) | Should -Match '^\s*$'
        Get-RenderedScript 'run_once_after_yazi-plugins.ps1.tmpl' -Data @{ profiles = @('shell') } | Should -Match 'full-border'
    }

    It 'installs modules and .NET tools of the selection' {
        $data = @{ profiles = @('shell') }

        $modules = Get-RenderedScript 'run_onchange_before_02-modules.ps1.tmpl' -Data $data
        $modules | Should -Match 'PSfzf'
        $modules | Should -Not -Match 'Pester'

        Get-RenderedScript 'run_onchange_before_03-dotnet-tools.ps1.tmpl' -Data $data | Should -Not -Match 'dotnet tool install'
    }

    It 'installs the VS Code extensions of the selection' {
        $out = Get-RenderedScript 'run_onchange_before_04-vscode-extensions.ps1.tmpl' -Data @{ profiles = @('shell') }

        $out | Should -Match "(?m)^\s*'ms-vscode\.powershell'\s*$"
        $out | Should -Not -Match "'ms-dotnettools\.csdevkit'"
        $out | Should -Not -Match "'anthropic\.claude-code'"
        # VS Code installed earlier in the same apply is on the user PATH only
        $out | Should -Match "GetEnvironmentVariable\('PATH', 'User'\)"
        $out | Should -Match 'code --install-extension'
    }

    It 'ignores CI for the VS Code extensions' {
        $data = @{ profiles = @('sdk') }

        Get-RenderedScript 'run_onchange_before_04-vscode-extensions.ps1.tmpl' -Data $data |
            Should -Be (Get-RenderedScript 'run_onchange_before_04-vscode-extensions.ps1.tmpl' -Data $data -NoCi)
    }

    It 'installs the uv tools of the selection' {
        (Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data @{ profiles = @('sdk') }) | Should -Match '^\s*$'

        $out = Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data $graphify
        $out | Should -Match "(?m)^\s*'graphifyy\[office\]'\s*$"
        # Without a chosen Python uv takes the newest one, for which native dependencies may have no wheels yet
        $out | Should -Match 'uv tool install --python 3\.\d+ \$tool'
        $out | Should -Not -Match '--force'
        # Presence by package name: uv tool list does not print the extras by default
        $out | Should -Match ([regex]::Escape("(`$tool -replace '\[.*\]$') -in `$installed"))
        # Tool lines only: entry points start with '- '; 'No tools installed' goes to stderr and must not reach the console
        $out | Should -Match ([regex]::Escape("uv tool list 2>`$null | Where-Object { `$_ -match '^(\S+) v\d' }"))
    }

    It 'reads the uv environment from the user registry' {
        $out = Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data $graphify

        $out | Should -Match "GetEnvironmentVariable\('PATH', 'User'\)"
        foreach ($name in 'UV_CACHE_DIR', 'UV_PYTHON_BIN_DIR', 'UV_PYTHON_INSTALL_DIR', 'UV_TOOL_BIN_DIR', 'UV_TOOL_DIR') {
            $out | Should -Match "'$name'"
        }
        # A TLS-intercepting proxy signs with a root CA that only the Windows store holds
        $out | Should -Match "(?m)^\`$env:UV_SYSTEM_CERTS = '1'\s*$"
    }

    It 'ignores CI for the uv tools' {
        Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data $graphify |
            Should -Be (Get-RenderedScript 'run_onchange_before_05-uv-tools.ps1.tmpl' -Data $graphify -NoCi)
    }

    It 'lets the VS Code CLI trust the Windows certificate store without weakening TLS' {
        $out = Get-RenderedScript 'run_onchange_before_04-vscode-extensions.ps1.tmpl' -Data @{ profiles = @('shell') }

        # A TLS-intercepting proxy signs with a root CA that only the Windows store holds
        $out | Should -Match "(?m)^\`$env:NODE_USE_SYSTEM_CA = '1'\s*$"
        # Appended, so options the user already set are kept
        $out | Should -Match ([regex]::Escape('$env:NODE_OPTIONS = "$env:NODE_OPTIONS --no-deprecation".Trim()'))
        $out | Should -Not -Match 'NODE_TLS_REJECT_UNAUTHORIZED|ignore-certificate-errors'
    }

    It 'renders the VS Code extensions script only when there are extensions' {
        # The repo always selects base extensions, so the empty case is checked on the guard itself
        Get-Content -Raw "$root/home/.chezmoiscripts/windows/run_onchange_before_04-vscode-extensions.ps1.tmpl" |
            Should -Match '^\{\{- \$v := includeTemplate "packages\.tmpl" \. \| fromJson -\}\}\r?\n\{\{- if \$v\.vscode_extensions \}\}'
    }

    It 'passes --no-tty to chezmoi init only when CI is true' {
        # A runner has no TTY, so chezmoi reads prompt answers from stdin there; the work email reaches CI
        # through DOTFILES_GIT_WORK_EMAIL because of this
        $text = Get-Content -Raw (Join-Path $root 'install.ps1')

        $text | Should -Match "\`$initArgs = @\(if \(\`$env:CI -eq 'true'\) \{ '--no-tty' \}\)"
        $text | Should -Match 'chezmoi init --apply \$GITHUB_USERNAME @initArgs'
    }

    It 'deploys enable-wsl only where WSL is needed' {
        Get-ManagedPath -Source $root -Data @{ profiles = @('shell') } | Should -Not -Contain '.config/dotfiles/admin/enable-wsl.ps1'
        Get-ManagedPath -Source $root -Data @{ profiles = @('containers') } | Should -Contain '.config/dotfiles/admin/enable-wsl.ps1'
    }
}

Describe 'install scripts use StepProgress' {

    BeforeAll {
        $importLine = "Import-Module `"`$env:CHEZMOI_SOURCE_DIR/readonly_Documents/PowerShell/Modules/StepProgress/StepProgress.psd1`" -ErrorAction Stop"
    }

    It 'imports the module, calls Invoke-ProgressSteps and exits on failure in <_>' -ForEach @(
        'run_onchange_before_01-scoop.ps1.tmpl', 'run_onchange_before_02-dotnetup.ps1.tmpl', 'run_onchange_before_02-modules.ps1.tmpl',
        'run_onchange_before_03-dotnet-tools.ps1.tmpl', 'run_onchange_before_05-uv-tools.ps1.tmpl',
        'run_once_after_yazi-plugins.ps1.tmpl') {
        $out = Get-RenderedScript $_

        $out | Should -Match ([regex]::Escape($importLine))
        $out | Should -Match 'Invoke-ProgressSteps'
        $out.TrimEnd() | Should -Match '(?:^|\n)exit \(Get-ProgressExitCode \$result\)\z'
    }

    Context 'when the module cannot be loaded' {

        BeforeAll {
            $rendered = (Get-RenderedScript 'run_onchange_before_01-scoop.ps1.tmpl') -split '\r?\n'
            $script:import = $rendered | Where-Object { $_ -like 'Import-Module *' } | Select-Object -First 1
            $script:exitLine = $rendered | Where-Object { $_ -like 'exit *' } | Select-Object -Last 1

            function Invoke-ScriptEnds([string]$SourceDir, [string]$Stub = '') {
                $path = Join-Path $TestDrive "ends-$([guid]::NewGuid().ToString('N')).ps1"
                Set-Content -LiteralPath $path -Value @($script:import, $Stub, $script:exitLine)

                $saved = $env:CHEZMOI_SOURCE_DIR
                try {
                    # An empty SourceDir means the variable is not set at all
                    [Environment]::SetEnvironmentVariable('CHEZMOI_SOURCE_DIR', $(if ($SourceDir) { $SourceDir }))
                    $null = pwsh -NoLogo -NoProfile -File $path 2>&1
                    $LASTEXITCODE
                }
                finally {
                    [Environment]::SetEnvironmentVariable('CHEZMOI_SOURCE_DIR', $saved)
                }
            }
        }

        It 'exits 1 when CHEZMOI_SOURCE_DIR is not set' {
            Invoke-ScriptEnds -SourceDir '' | Should -Be 1
        }

        It 'exits 1 when the module path does not exist' {
            Invoke-ScriptEnds -SourceDir (Join-Path $TestDrive 'no-such-source') | Should -Be 1
        }

        It 'exits 0 when the module loads and nothing failed' {
            Invoke-ScriptEnds -SourceDir "$root/home" -Stub '$result = [pscustomobject]@{ Failed = @() }' | Should -Be 0
        }

        It 'exits 1 when the module loads and an item failed' {
            Invoke-ScriptEnds -SourceDir "$root/home" -Stub '$result = [pscustomobject]@{ Failed = @([pscustomobject]@{ Name = ''x'' }) }' | Should -Be 1
        }
    }

    It 'bakes no absolute path into <_>' -ForEach @(
        'run_onchange_before_01-scoop.ps1.tmpl', 'run_onchange_before_02-dotnetup.ps1.tmpl', 'run_onchange_before_02-modules.ps1.tmpl',
        'run_onchange_before_03-dotnet-tools.ps1.tmpl', 'run_onchange_before_05-uv-tools.ps1.tmpl',
        'run_once_after_yazi-plugins.ps1.tmpl') {
        # A drive letter not preceded by a letter, so that https:// is not one
        Get-RenderedScript $_ | Should -Not -Match '(?<![A-Za-z])[A-Za-z]:[\\/]'
    }

    It 'checks scoop presence by the app name without its bucket' {
        Get-RenderedScript 'run_onchange_before_01-scoop.ps1.tmpl' | Should -Match ([regex]::Escape("(`$app -split '/')[-1] -in `$installed"))
    }

    It 'keeps templates out of the module folder' {
        Get-ChildItem "$root/home/readonly_Documents/PowerShell/Modules/StepProgress" -Recurse -Filter *.tmpl | Should -BeNullOrEmpty
    }

    It 'loads the module with the import line of the scripts' {
        $saved = $env:CHEZMOI_SOURCE_DIR
        try {
            $env:CHEZMOI_SOURCE_DIR = "$root/home"
            $module = Invoke-Expression ($importLine -replace '^Import-Module ', 'Import-Module -Force -PassThru ')
            $module.Name | Should -Be 'StepProgress'
        }
        finally {
            $env:CHEZMOI_SOURCE_DIR = $saved
            Remove-Module StepProgress -Force -ErrorAction SilentlyContinue
        }
    }
}
