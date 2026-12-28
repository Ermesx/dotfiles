#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# One script installs everything of .NET: dotnetup, trusted by its signature, the SDKs, the user variables and the tools
BeforeAll {
    Import-Module "$PSScriptRoot/StaticChecks.psm1" -Force
    $root = Resolve-Path "$PSScriptRoot/../.."
    $script = 'home/.chezmoiscripts/windows/run_onchange_before_03-dotnet.ps1.tmpl'
    $rendered = (Get-RenderedTemplate -Source $root -Path $script -Data @{ profiles = @('sdk') }) -join "`n"
}

Describe '.NET install script' {

    It 'runs the download only after its Microsoft signature is checked' {
        $rendered | Should -Match '(?s)Get-AuthenticodeSignature \$installer.+O=Microsoft Corporation,.+throw .+& \$installer'
    }

    It 'installs every channel and tool of the selection, SDKs first' {
        $view = Get-PackagesView -Source $root -Data @{ profiles = @('sdk') }
        foreach ($item in @($view.dotnetup) + @($view.dotnet_tools)) {
            $rendered | Should -Match "(?m)^\s*'$([regex]::Escape($item))'\s*$"
        }
        $rendered.IndexOf('sdk install $channel --interactive false') | Should -BeGreaterThan -1
        $rendered.IndexOf('sdk install $channel --interactive false') | Should -BeLessThan $rendered.IndexOf('dotnet tool install -g')
    }

    It 'sets the user DOTNET_ROOT after dotnetup, which removes it, and stops if dotnetup fails' {
        $rendered | Should -Match "(?s)env set none --dotnetup-on-path false\s+#[^\n]+\s+if \(\`$LASTEXITCODE -ne 0\) \{ throw .+SetEnvironmentVariable\('DOTNET_ROOT', \`$dotnetRoot, 'User'\)"
    }

    It 'changes only the user scope and keeps PATH unexpanded' {
        $rendered | Should -Match "'DoNotExpandEnvironmentNames'"
        $rendered | Should -Match '-Type ExpandString'
        $rendered | Should -Not -Match "HKLM|'Machine'|MSBuildSDKsPath|everywhere"
    }

    It 'renders empty without the sdk profile' {
        (Get-RenderedTemplate -Source $root -Path $script -Data @{ profiles = @('shell') }) -join '' | Should -Match '^\s*$'
    }
}
