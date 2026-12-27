#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# The .NET SDKs come from dotnetup: its download is trusted by signature, and it alone sets up the environment
BeforeAll {
    Import-Module "$PSScriptRoot/StaticChecks.psm1" -Force
    $root = Resolve-Path "$PSScriptRoot/../.."
    $script = 'home/.chezmoiscripts/windows/run_onchange_before_02-dotnetup.ps1.tmpl'
    $toolsScript = 'home/.chezmoiscripts/windows/run_onchange_before_03-dotnet-tools.ps1.tmpl'
    $rendered = (Get-RenderedTemplate -Source $root -Path $script -Data @{ profiles = @('sdk') }) -join "`n"

    # The function is taken out of the rendered script, so the tests run the shipped code without installing anything
    $syntaxTree = [System.Management.Automation.Language.Parser]::ParseInput($rendered, [ref]$null, [ref]$null)
    $signatureFunction = $syntaxTree.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Assert-MicrosoftSignature'
        }, $true)
    . ([scriptblock]::Create($signatureFunction.Extent.Text))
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

    It 'leaves the environment to dotnetup, in the mode without elevation' {
        $rendered | Should -Match 'env set shell --shell pwsh'
        $rendered | Should -Not -Match 'SetEnvironmentVariable|HKCU|MSBuildSDKsPath|everywhere'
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