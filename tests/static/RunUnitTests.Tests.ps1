#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# tests/run-unit-tests.ps1 is read, never run (running it here would run this suite again): its selection function
# is taken out of the syntax tree and run against a fixture tree
BeforeAll {
    $path = Resolve-Path "$PSScriptRoot/../run-unit-tests.ps1"
    $script = Get-Content -Raw $path
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
    $function = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-UnitTestPath' }, $true)
    . ([scriptblock]::Create($function.Extent.Text))
}

Describe 'run-unit-tests.ps1 selection' {

    BeforeEach {
        $root = Join-Path $TestDrive (New-Guid)
        foreach ($folder in 'tests/static', 'tests/windows/Write-Pretty', 'tests/windows/AdminSetup') {
            New-Item -ItemType Directory -Force (Join-Path $root $folder) | Out-Null
        }
        New-Item -ItemType File (Join-Path $root 'tests/windows/Profile.Tests.ps1') | Out-Null
    }

    It 'selects tests/static first, then every subfolder of tests/windows' {
        $paths = Get-UnitTestPath $root

        $paths | Should -Be @(
            (Join-Path $root 'tests/static'),
            (Join-Path $root 'tests/windows/AdminSetup'),
            (Join-Path $root 'tests/windows/Write-Pretty')
        )
    }

    It 'does not select the post-apply test files directly in tests/windows' {
        Get-UnitTestPath $root | Should -Not -Contain (Join-Path $root 'tests/windows/Profile.Tests.ps1')
    }

    It 'selects a new subfolder of tests/windows with no other edit' {
        New-Item -ItemType Directory (Join-Path $root 'tests/windows/NewModule') | Out-Null

        Get-UnitTestPath $root | Should -Contain (Join-Path $root 'tests/windows/NewModule')
    }
}

Describe 'run-unit-tests.ps1 parameters' {

    It 'has only -Output (String, default Detailed) and -CI (switch)' {
        $parameters = $ast.ParamBlock.Parameters
        $parameters.Name.VariablePath.UserPath | Should -Be @('Output', 'CI')
        $parameters[0].StaticType.Name | Should -Be 'String'
        $parameters[0].DefaultValue.Value | Should -Be 'Detailed'
        $parameters[1].StaticType.Name | Should -Be 'SwitchParameter'
    }

    It 'prepends the working copy module folder to PSModulePath' {
        $script | Should -Match 'home.readonly_Documents.PowerShell.Modules'
        $script | Should -Match '\$env:PSModulePath = '
    }

    It 'locates the repo from $PSScriptRoot' {
        $script | Should -Match '\$PSScriptRoot'
    }
}
