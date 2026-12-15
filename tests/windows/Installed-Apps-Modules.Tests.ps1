#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

Describe 'After installing dotfiles' {

    BeforeDiscovery {
        $src = Join-Path $PSScriptRoot '../..'
        $sourceArgs = if (Test-Path (Join-Path $src '.chezmoiroot')) { @('--source', (Resolve-Path $src)) } else { @() }
        # Expectations come from the packages view rendered with the selection stored in the machine's chezmoi config
        $view = '{{ includeTemplate "packages.tmpl" . }}' | chezmoi @sourceArgs execute-template | ConvertFrom-Json
        $apps = @($view.scoop | Where-Object { $_ } | ForEach-Object { ($_ -split '/')[-1] })
        $modules = @($view.modules | Where-Object { $_ })
        $tools = @($view.dotnet_tools | Where-Object { $_ })
        $extensions = @($view.vscode_extensions | Where-Object { $_ })
        # uv tool list prints the package name without its extras
        $uvTools = @($view.uv_tools | Where-Object { $_ } | ForEach-Object { ($_ -split '\[')[0] })
    }

    BeforeAll {
        $installedApps = @(try { scoop list | ForEach-Object Name } catch { })
        $installedModules = @(Get-InstalledModule -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
        $installedTools = @(try { dotnet tool list -g | Select-Object -Skip 2 | ForEach-Object { ($_ -split '\s+')[0] } } catch { })
        $installedExtensions = @(try { code --list-extensions } catch { })
        $installedUvTools = @(try { uv tool list | Where-Object { $_ -match '^(\S+) v\d' } | ForEach-Object { $Matches[1] } } catch { })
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
