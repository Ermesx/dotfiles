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
        $rendered | Should -Match '(?s)OutFile \$installer.+Get-AuthenticodeSignature \$installer.+O=Microsoft Corporation,.+throw .+& \$installer'
    }

    It 'installs every channel and tool of the selection, SDKs first' {
        $view = Get-PackagesView -Source $root -Data @{ profiles = @('sdk') }
        foreach ($item in @($view.dotnetup) + @($view.dotnet_tools)) {
            $rendered | Should -Match "(?m)^\s*'$([regex]::Escape($item))'\s*$"
        }
        $rendered.IndexOf('sdk install $channel --interactive false') | Should -BeGreaterThan -1
        $rendered.IndexOf('sdk install $channel --interactive false') | Should -BeLessThan $rendered.IndexOf('dotnet tool install -g')
    }

    It 'sets the user DOTNET_ROOT after dotnetup, which removes it' {
        $rendered | Should -Match "(?s)env set none --dotnetup-on-path false.+SetEnvironmentVariable\('DOTNET_ROOT', \`$dotnetRoot, 'User'\)"
    }

    It 'installs dotnetup as a progress step, which prints its output only on failure' {
        $rendered | Should -Match "Invoke-ProgressSteps -Title 'Installing dotnetup'"
    }

    It 'repeats the step when dotnetup is there without the variables' {
        $rendered | Should -Match "dotnetup\.exe`"\) -and \[Environment\]::GetEnvironmentVariable\('DOTNET_ROOT', 'User'\) -eq \`$dotnetRoot"
    }

    It 'writes only the user variables' {
        $rendered | Should -Not -Match "SetEnvironmentVariable\([^)]*'Machine'|HKLM|MSBuildSDKsPath|everywhere"
    }

    It 'renders empty without the sdk profile' {
        (Get-RenderedTemplate -Source $root -Path $script -Data @{ profiles = @('shell') }) -join '' | Should -Match '^\s*$'
    }
}
