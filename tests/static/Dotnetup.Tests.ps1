#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# The .NET SDKs come from dotnetup: its download is trusted by signature, and the script makes them the user's default .NET
BeforeAll {
    Import-Module "$PSScriptRoot/StaticChecks.psm1" -Force
    $root = Resolve-Path "$PSScriptRoot/../.."
    $script = 'home/.chezmoiscripts/windows/run_onchange_before_02-dotnetup.ps1.tmpl'
    $toolsScript = 'home/.chezmoiscripts/windows/run_onchange_before_03-dotnet-tools.ps1.tmpl'
    $rendered = (Get-RenderedTemplate -Source $root -Path $script -Data @{ profiles = @('sdk') }) -join "`n"

    # The functions are taken out of the rendered script, so the tests run the shipped code without installing anything
    $syntaxTree = [System.Management.Automation.Language.Parser]::ParseInput($rendered, [ref]$null, [ref]$null)
    $testedFunctions = $syntaxTree.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -in 'Assert-MicrosoftSignature', 'Join-UserPath'
        }, $true)
    . ([scriptblock]::Create($testedFunctions.Extent.Text -join "`n"))
}

Describe 'dotnetup install script' {

    It 'rejects a script without a valid signature' {
        Set-Content "$TestDrive\unsigned.ps1" 'exit 0'
        { Assert-MicrosoftSignature "$TestDrive\unsigned.ps1" } | Should -Throw '*signature*'
    }

    It 'rejects a valid signature of <Subject>' -ForEach @(
        @{ Subject = 'CN=.NET, O=Contoso' }
        @{ Subject = 'CN=.NET, O=Microsoft Corporation Fans' }
    ) {
        Mock Get-AuthenticodeSignature { @{ Status = 'Valid'; SignerCertificate = @{ Subject = $Subject } } }
        { Assert-MicrosoftSignature 'any.ps1' } | Should -Throw "*signature*$Subject"
    }

    It 'accepts a valid signature of Microsoft' {
        Mock Get-AuthenticodeSignature {
            @{ Status = 'Valid'; SignerCertificate = @{ Subject = 'CN=.NET, O=Microsoft Corporation, L=Redmond' } }
        }
        { Assert-MicrosoftSignature 'any.ps1' } | Should -Not -Throw
    }

    It 'checks the signature before it runs the download' {
        $rendered | Should -Match '(?s)Invoke-WebRequest .*Assert-MicrosoftSignature \$downloadScript\s+& \$downloadScript'
    }

    It 'installs every channel of the selection' {
        foreach ($channel in (Get-PackagesView -Source $root -Data @{ profiles = @('sdk') }).dotnetup) {
            $rendered | Should -Match "(?m)^\s*'$([regex]::Escape($channel))'\s*$"
        }
    }

    It 'installs channels without prompts' {
        $rendered | Should -Match 'sdk install \$\w+ --interactive false --no-progress'
    }

    It 'puts the folder first in PATH, once, and keeps the rest unexpanded: <Case>' -ForEach @(
        @{ Case = 'new entry'; Path = '%USERPROFILE%\bin;C:\Tools'; Expected = 'C:\Net;%USERPROFILE%\bin;C:\Tools' }
        @{ Case = 'further back, other case, trailing backslash'; Path = 'C:\Tools;c:\net\;D:\x'; Expected = 'C:\Net;C:\Tools;D:\x' }
        @{ Case = 'already first'; Path = 'C:\Net;C:\Tools'; Expected = 'C:\Net;C:\Tools' }
        @{ Case = 'empty PATH'; Path = ''; Expected = 'C:\Net' }
    ) {
        Join-UserPath -Path $Path -First 'C:\Net' | Should -BeExactly $Expected
    }

    It 'recognizes the folder written with a variable' {
        Join-UserPath -Path '%USERPROFILE%\net;C:\Tools' -First "$env:USERPROFILE\net" | Should -BeExactly "$env:USERPROFILE\net;C:\Tools"
    }

    It 'sets the user variables after dotnetup, which removes DOTNET_ROOT, and only if dotnetup succeeded' {
        $rendered | Should -Match '(?s)env set shell --shell pwsh\s+if \(\$LASTEXITCODE -eq 0\) \{ Set-UserEnvironment \}'
    }

    It 'changes only the user scope and keeps PATH unexpanded' {
        $rendered | Should -Match "'DoNotExpandEnvironmentNames'"
        $rendered | Should -Match "'ExpandString'"
        $rendered | Should -Match "SetEnvironmentVariable\('DOTNET_ROOT', \`$managedRoot, 'User'\)"
        $rendered | Should -Not -Match "LocalMachine|'Machine'|MSBuildSDKsPath|everywhere"
    }

    It 'gives the .NET tools script the environment of dotnetup' {
        $tools = (Get-RenderedTemplate -Source $root -Path $toolsScript -Data @{ profiles = @('sdk') }) -join "`n"
        $tools | Should -Match 'env script --dotnet --shell pwsh \| Out-String \| Invoke-Expression'
        $tools | Should -Not -Match 'GetEnvironmentVariable'
    }

    It 'renders empty without a channel' {
        (Get-RenderedTemplate -Source $root -Path $script -Data @{ profiles = @('shell') }) -join '' | Should -Match '^\s*$'
    }

    It 'runs before the .NET tools script' {
        $scripts = @(Get-ManagedPath -Source $root | Where-Object { $_ -like '.chezmoiscripts/windows/0*' })
        $scripts.IndexOf('.chezmoiscripts/windows/02-dotnetup.ps1') | Should -BeGreaterThan -1
        $scripts.IndexOf('.chezmoiscripts/windows/02-dotnetup.ps1') |
            Should -BeLessThan $scripts.IndexOf('.chezmoiscripts/windows/03-dotnet-tools.ps1')
    }
}