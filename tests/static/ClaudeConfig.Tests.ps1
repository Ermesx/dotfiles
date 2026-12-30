#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# Claude configuration and lazygit's AI commit command only with a CLI it can call
BeforeAll {
    Import-Module "$PSScriptRoot/StaticChecks.psm1" -Force
    $root = Resolve-Path "$PSScriptRoot/../.."
    $lazygitTemplate = 'home/readonly_AppData/Local/lazygit/config.yml.tmpl'
}

Describe 'Claude configuration' {

    It 'deploys no Claude config without an AI CLI' {
        $managed = Get-ManagedPath -Source $root -Data @{ profiles = @('shell') }

        $managed | Where-Object { $_ -like '.claude*' } | Should -BeNullOrEmpty
        $managed | Should -Not -Contain 'AppData/Local/lazygit/ai-commit.ps1'
    }

    It 'deploys Claude config with claude-code' {
        $managed = Get-ManagedPath -Source $root -Data @{ profiles = @('ai'); picks = @{ ai = @('claude-code') } }

        $managed | Where-Object { $_ -like '.claude*' } | Should -Not -BeNullOrEmpty
        $managed | Should -Contain 'AppData/Local/lazygit/ai-commit.ps1'
    }

    It 'deploys the AI commit script but no Claude config with only copilot-cli' {
        $managed = Get-ManagedPath -Source $root -Data @{ profiles = @('ai'); picks = @{ ai = @('copilot-cli') } }

        $managed | Where-Object { $_ -like '.claude*' } | Should -BeNullOrEmpty
        $managed | Should -Contain 'AppData/Local/lazygit/ai-commit.ps1'
    }
}

Describe 'lazygit config' {

    It 'renders the <Provider> command with <Picks>' -ForEach @(
        @{ Picks = @('claude-code'); Provider = 'claude' }
        @{ Picks = @('copilot-cli'); Provider = 'copilot' }
        @{ Picks = @('claude-code', 'copilot-cli'); Provider = 'claude' }
    ) {
        $fixture = (Get-Content -Raw (Join-Path $PSScriptRoot 'fixtures/lazygit-config.yml')) -replace '-Provider claude', "-Provider $Provider"
        $data = @{ profiles = @('ai'); picks = @{ ai = $Picks } }

        ((Get-RenderedTemplate -Source $root -Path $lazygitTemplate -Data $data) -join "`n") -ceq $fixture | Should -BeTrue
    }

    It 'renders no AI command without an AI CLI' {
        $rendered = (Get-RenderedTemplate -Source $root -Path $lazygitTemplate -Data @{ profiles = @('shell') }) -join "`n"

        $rendered | Should -Not -Match '<c-a>'
        $rendered | Should -Not -Match 'customCommands:'
        $rendered | Should -Match "editPreset: 'vscode'"
        $rendered | Should -Match '(?m)^  branchLogs:\r?\n    - customLogCommand: git log .*\r?\n    - \{\}$'
        $rendered | Should -Not -Match '(?m)^  branchLogCmd:'
    }
}
