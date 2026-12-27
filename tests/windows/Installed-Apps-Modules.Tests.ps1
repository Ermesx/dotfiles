#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

Describe 'After installing dotfiles' {

    BeforeDiscovery {
        $src = Join-Path $PSScriptRoot '../..'
        $sourceArgs = if (Test-Path (Join-Path $src '.chezmoiroot')) { @('--source', (Resolve-Path $src)) } else { @() }
        # Expectations come from the packages view rendered with the selection stored in the machine's chezmoi config
        $view = '{{ includeTemplate "packages.tmpl" . }}' | chezmoi @sourceArgs execute-template | ConvertFrom-Json
        $apps = @($view.scoop | Where-Object { $_ } | ForEach-Object { ($_ -split '/')[-1] })
        $modules = @($view.modules | Where-Object { $_ })
        $channels = @($view.dotnetup | Where-Object { $_ })
        $tools = @($view.dotnet_tools | Where-Object { $_ })
        $extensions = @($view.vscode_extensions | Where-Object { $_ })
        # uv tool list prints the package name without its extras
        $uvTools = @($view.uv_tools | Where-Object { $_ } | ForEach-Object { ($_ -split '\[')[0] })
    }

    BeforeAll {
        $installedApps = @(try { scoop list | ForEach-Object Name } catch { })
        $installedModules = @(Get-InstalledModule -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
        # The runner's process loads no profile, where dotnetup puts PATH and DOTNET_ROOT
        $installedTools = @(try {
            & "$HOME\.dotnetup\dotnetup.exe" env script --dotnet --shell pwsh | Out-String | Invoke-Expression
            dotnet tool list -g | Select-Object -Skip 2 | ForEach-Object { ($_ -split '\s+')[0] }
        } catch { })
        $installedExtensions = @(try { code --list-extensions } catch { })
        # The Scoop uv manifest puts the tool folder in the user registry, which the runner's process does not see;
        # without it uv lists its default folder, not the one the install script used
        $env:UV_TOOL_DIR = [Environment]::GetEnvironmentVariable('UV_TOOL_DIR', 'User')
        $installedUvTools = @(try { uv tool list 2>$null | Where-Object { $_ -match '^(\S+) v\d' } | ForEach-Object { $Matches[1] } } catch { })
    }

    Context 'Apps' {
        It 'should have installed <_>' -ForEach $apps {
            $installedApps | Should -Contain $_
        }
    }

    Context 'Modules' {
        It 'should have installed <_>' -ForEach $modules {
            $installedModules | Should -Contain $_
        }
    }

    if ($channels) {
        Context '.NET SDKs' {
            BeforeAll {
                $dotnetSdks = & "$HOME\.dotnetup\dotnetup.exe" list --format json | ConvertFrom-Json
                $managedRoot = "$env:LOCALAPPDATA\dotnetup\dotnet"
                $dotnetupProfile = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\profile.ps1'
            }

            It 'should track the channel <_>' -ForEach $channels {
                $dotnetSdks.installSpecs | Where-Object component -EQ 'SDK' | ForEach-Object versionOrChannel | Should -Contain $_
            }

            It 'should have only valid installations' {
                $dotnetSdks.installations | Should -Not -BeNullOrEmpty
                $dotnetSdks.installations | Where-Object { -not $_.isValid } | Should -BeNullOrEmpty
            }

            It 'should give programs started outside PowerShell the managed dotnet' {
                ([Environment]::GetEnvironmentVariable('PATH', 'User') -split ';')[0] | Should -Be $managedRoot
                [Environment]::GetEnvironmentVariable('DOTNET_ROOT', 'User') | Should -Be $managedRoot
            }

            It 'should give a new shell the managed dotnet' {
                $dotnetupProfile | Should -FileContentMatch '# dotnetup: begin'

                # The child inherits this process, which already has the environment of dotnetup: start from the registry instead
                $newShell = {
                    param($profilePath)
                    $env:DOTNET_ROOT = $null
                    $env:PATH = [Environment]::GetEnvironmentVariable('PATH', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('PATH', 'User')
                    . $profilePath
                    (Get-Command dotnet).Source
                    $env:DOTNET_ROOT
                }
                $source, $dotnetRoot = pwsh -NoProfile -Command $newShell -args $dotnetupProfile
                $source | Should -Be "$managedRoot\dotnet.exe"
                $dotnetRoot | Should -Be $managedRoot
            }
        }
    }

    Context '.NET tools' {
        It 'should have installed <_>' -ForEach $tools {
            $installedTools | Should -Contain $_
        }
    }

    Context 'VS Code extensions' {
        It 'should have installed <_>' -ForEach $extensions {
            $installedExtensions | Should -Contain $_
        }
    }

    Context 'uv tools' {
        It 'should have installed <_>' -ForEach $uvTools {
            $installedUvTools | Should -Contain $_
        }
    }
}
