#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# Everything packages.yaml can install on Windows is updated by Update-All or is a named exception
BeforeAll {
    Import-Module "$PSScriptRoot/StaticChecks.psm1" -Force
    $root = Resolve-Path "$PSScriptRoot/../.."
    $module = Join-Path $root 'home/readonly_Documents/PowerShell/Modules/PackageUpdates'
    . (Join-Path $module 'private/Get-UpdateCommands.ps1')
    $manifest = Import-PowerShellDataFile (Join-Path $module 'PackageUpdates.psd1')

    # The hashtable of the rendered fragment, read without running the fragment and its timer
    function Get-RenderedDeclaration([hashtable]$Data) {
        $rendered = (Get-RenderedTemplate -Source $root -Path 'home/dot_profile/check-updates.ps1.tmpl' -Data $Data) -join "`n"
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($rendered, [ref]$null, [ref]$null)
        $ast.Find({ $args[0] -is [System.Management.Automation.Language.HashtableAst] }, $true).SafeGetValue()
    }
}

Describe 'update coverage' {

    It 'has an update command for every method installed on Windows' {
        # A distro name, not a version: its packages are updated inside it
        $exceptions = @('wsl')
        $methods = @(Get-AllowedMethod global) + @(Get-AllowedMethod windows)

        @((Get-UpdateCommands).Keys) + $exceptions | Sort-Object | Should -Be ($methods | Sort-Object)
    }

    It 'orders apps first and SDKs before the .NET tools' {
        @((Get-UpdateCommands).Keys) |
            Should -Be @('scoop', 'modules', 'dotnetup', 'dotnet_tools', 'uv_tools', 'yazi_plugins', 'vscode_extensions')
    }

    It 'exports every update command' {
        foreach ($command in (Get-UpdateCommands).Values) { $manifest.FunctionsToExport | Should -Contain $command }
        $manifest.FunctionsToExport | Should -Contain 'Update-All'
    }

    It 'declares the selected methods for Update-All' {
        @((Get-RenderedDeclaration).Methods | Sort-Object) | Should -Be @((Get-UpdateCommands).Keys | Sort-Object)
        (Get-RenderedDeclaration @{ profiles = @('shell') }).Methods | Should -Not -Contain 'dotnetup'
    }
}
