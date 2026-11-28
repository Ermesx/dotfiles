#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# install.ps1 is downloaded and run alone (before git, and so before any checkout), so its output helper is tested by
# lifting the function out of the script and running it against a stand-in scoop
BeforeAll {
    $script:installPath = Join-Path (Resolve-Path "$PSScriptRoot/../..") 'install.ps1'
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:installPath, [ref]$null, [ref]$null)
    $function = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Install-BootstrapApp' }, $true)
    if ($function) { . ([scriptblock]::Create($function.Extent.Text)) }

    function scoop {
        $script:scoopCalls += , ($args -join ' ')
        Write-Host 'scoop noise'
        'scoop stdout'
        $global:LASTEXITCODE = $script:scoopExit
    }
}

Describe 'Install-BootstrapApp' {

    BeforeEach {
        $script:scoopCalls = @()
        $script:scoopExit = 0
    }

    It 'is defined in install.ps1' {
        Get-Command Install-BootstrapApp -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'prints one line per installed app and hides scoop output' {
        $out = (& { Install-BootstrapApp 'git' } *>&1 | Out-String).Trim()

        $out | Should -Be "$([char]0x2713) git"
        $script:scoopCalls | Should -Be @('install git')
    }

    It 'ignores an exit code left over from an earlier command in the session' {
        $global:LASTEXITCODE = 1
        function scoop { 'ok' }

        $out = (& { Install-BootstrapApp 'git' } *>&1 | Out-String).Trim()

        $out | Should -Be "$([char]0x2713) git"
    }

    It 'prints the failed app and its captured output indented, then throws' {
        $script:scoopExit = 1
        $script:thrown = $null

        $out = & { try { Install-BootstrapApp 'chezmoi' } catch { $script:thrown = $_ } } *>&1 | Out-String

        $script:thrown.Exception.Message | Should -BeLike '*chezmoi*'
        $out | Should -Match "$([char]0x2717) chezmoi"
        $out | Should -Match '(?m)^    scoop noise'
        $out | Should -Match '(?m)^    scoop stdout'
    }
}

Describe 'install.ps1 stays a self-contained bootstrap' {

    BeforeAll { $script:text = Get-Content -Raw $script:installPath }

    It 'installs one app per scoop call' {
        $text | Should -Not -Match 'scoop install @apps'
        $text | Should -Match 'Install-BootstrapApp'
    }

    It 'imports nothing and never exits the hosting session' {
        $text | Should -Not -Match '(?m)^\s*Import-Module'
        $text | Should -Not -Match '(?mi)^\s*exit\b'
    }
}
