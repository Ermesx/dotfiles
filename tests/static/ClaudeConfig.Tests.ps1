#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

BeforeAll {
    Import-Module "$PSScriptRoot/StaticChecks.psm1" -Force
    $root = Resolve-Path "$PSScriptRoot/../.."
}

Describe 'Claude configuration' {

    It 'deploys no Claude config without an AI CLI' {
        $managed = Get-ManagedPath -Source $root -Data @{ profiles = @('shell') }

        $managed | Where-Object { $_ -like '.claude*' } | Should -BeNullOrEmpty
    }

    It 'deploys Claude config with claude-code' {
        $managed = Get-ManagedPath -Source $root -Data @{ profiles = @('ai'); picks = @{ ai = @('claude-code') } }

        $managed | Where-Object { $_ -like '.claude*' } | Should -Not -BeNullOrEmpty
    }

    It 'deploys no Claude config with only copilot-cli' {
        $managed = Get-ManagedPath -Source $root -Data @{ profiles = @('ai'); picks = @{ ai = @('copilot-cli') } }

        $managed | Where-Object { $_ -like '.claude*' } | Should -BeNullOrEmpty
    }
}
