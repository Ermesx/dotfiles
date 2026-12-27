#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

# lazygit's AI commit script, run in a child pwsh as lazygit starts it, in a throwaway repo. The claude and copilot found
# on PATH are stubs that record their arguments and stdin and print a canned reply.
Describe 'ai-commit.ps1' {

    BeforeAll {
        $script = (Resolve-Path "$PSScriptRoot/../../../home/readonly_AppData/Local/lazygit/ai-commit.ps1").Path

        function Invoke-AiCommit([string[]]$Arguments) {
            $errorFile = Join-Path $workDir 'stderr.txt'
            $output = pwsh -NoLogo -NoProfile -File $script @Arguments 2>$errorFile
            [pscustomobject]@{
                Output   = @($output)
                Error    = [string](Get-Content -Raw $errorFile)
                ExitCode = $LASTEXITCODE
            }
        }

        function Get-Prompt([string[]]$Arguments = @()) {
            (Invoke-AiCommit (@('-Provider', 'claude', '-DryRun') + $Arguments)).Output -join "`n"
        }

        function Set-Reply([string[]]$Line, [int]$ExitCode = 0) {
            Set-Content (Join-Path $workDir 'reply.txt') $Line
            Set-Content (Join-Path $workDir 'exitcode.txt') $ExitCode
        }

        function Add-Commit([string]$Subject) {
            git add -A
            git commit --quiet --allow-empty -m $Subject
        }
    }

    BeforeEach {
        $workDir = Join-Path ([IO.Path]::GetTempPath()) "ai-commit-$([guid]::NewGuid())"
        $repo = Join-Path $workDir 'repo'
        $stubs = Join-Path $workDir 'stubs'
        New-Item -ItemType Directory $repo, $stubs | Out-Null

        foreach ($name in 'claude', 'copilot') {
            Set-Content (Join-Path $stubs "$name.ps1") @"
`$input | Set-Content '$workDir/stdin.txt'
ConvertTo-Json @('$name') | Set-Content '$workDir/called.txt'
ConvertTo-Json @(`$args) | Set-Content '$workDir/arguments.txt'
Get-Content '$workDir/reply.txt'
exit [int](Get-Content '$workDir/exitcode.txt')
"@
        }

        # The host's git config (signing, hooks, diff settings) must not reach the throwaway repo
        $oldEnvironment = @{ PATH = $env:PATH; GIT_CONFIG_GLOBAL = $env:GIT_CONFIG_GLOBAL }
        $env:PATH = "$stubs;$env:PATH"
        $env:GIT_CONFIG_GLOBAL = Join-Path $workDir 'gitconfig'
        Set-Content $env:GIT_CONFIG_GLOBAL "[user]`n  name = Test`n  email = test@example.invalid`n[core]`n  autocrlf = false`n  safecrlf = false"

        Push-Location $repo
        git init --quiet
        Set-Content old.txt (1..20 | ForEach-Object { "line $_" })
        Add-Commit 'feat(first): add the old file'
    }

    AfterEach {
        Pop-Location
        $env:PATH = $oldEnvironment.PATH
        $env:GIT_CONFIG_GLOBAL = $oldEnvironment.GIT_CONFIG_GLOBAL
        Remove-Item $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    Context 'diff' {

        It 'sends a large diff whole' {
            Set-Content a-big.txt (1..5000 | ForEach-Object { "big line $_" })
            Set-Content z-last.txt 'last file'
            git add -A

            $prompt = Get-Prompt

            $prompt | Should -Match '(?m)^\+big line 5000$'
            $prompt | Should -Match '(?m)^\+last file$'
        }

        It 'drops header lines but keeps the same text inside a hunk' {
            # Removed or added, these lines read '--- ...', '+++ ...': exactly like a file header
            Set-Content query.sql '-- old comment', 'index 1', 'select 1'
            Add-Commit 'feat(sql): add query'
            Set-Content query.sql '++ new comment', 'select 1'
            git add -A

            $prompt = Get-Prompt

            $prompt | Should -Match '(?m)^diff --git query\.sql query\.sql$'
            $prompt | Should -Match '(?m)^--- old comment$'
            $prompt | Should -Match '(?m)^-index 1$'
            $prompt | Should -Match '(?m)^\+\+\+ new comment$'
            $prompt | Should -Not -Match '(?m)^(index |--- query|\+\+\+ query)'
        }

        It 'shows a deletion without the deleted content' {
            Remove-Item old.txt
            git add -A

            $prompt = Get-Prompt

            $prompt | Should -Match '(?m)^diff --git old\.txt old\.txt\ndeleted file$'
            $prompt | Should -Not -Match 'line 10'
        }

        It 'shows a rename as a rename' {
            git mv old.txt new.txt

            $prompt = Get-Prompt

            $prompt | Should -Match '(?m)^rename from old\.txt\nrename to new\.txt$'
            $prompt | Should -Not -Match 'similarity index'
        }

        It 'keeps a mode change, which is the whole change of its file' {
            git update-index --chmod=+x old.txt

            Get-Prompt | Should -Match '(?m)^old mode 100644\nnew mode 100755$'
        }

        It 'keeps the mode of a new <Kind>, but not of an ordinary file' -ForEach @(
            @{ Kind = 'executable'; Mode = '100755' }
            @{ Kind = 'symlink'; Mode = '120000' }
        ) {
            Set-Content plain.txt 'target'
            $blob = git hash-object -w plain.txt
            git add plain.txt
            git update-index --add --cacheinfo "$Mode,$blob,special"

            $prompt = Get-Prompt

            $prompt | Should -Match "(?m)^diff --git special special\nnew file mode $Mode$"
            $prompt | Should -Match '(?m)^diff --git plain\.txt plain\.txt\nnew file$'
        }

        It 'leaves out lockfiles' {
            Set-Content package-lock.json 'locked content'
            Set-Content code.js 'code content'
            git add -A

            $prompt = Get-Prompt

            $prompt | Should -Match 'code content'
            $prompt | Should -Not -Match 'locked content'
        }
    }

    Context 'prompt' {

        BeforeEach {
            Set-Content new.txt 'new'
            git add -A
        }

        It 'describes every type the model may choose' {
            $prompt = Get-Prompt
            $types = (Get-Command $script).Parameters['Type'].Attributes.ValidValues | Where-Object { $_ -ne 'ai-defined' }

            foreach ($type in $types) { $prompt | Should -Match "(?m)^  - ${type}: \S" }
        }

        It 'describes only a forced type' {
            $prompt = Get-Prompt '-Type', 'docs'

            $prompt | Should -Match "must use the type 'docs'"
            $prompt | Should -Match '(?m)^  - docs: \S'
            $prompt | Should -Not -Match '(?m)^  - feat: '
        }
    }

    Context 'reply' {

        BeforeEach {
            Set-Content new.txt 'new'
            git add -A
        }

        It 'prints only valid candidates' {
            Set-Reply 'Here you go:', '1. feat(app): add new file', 'feat: no scope', "fix(app): $('x' * 80)", '- docs(app): describe file'

            $result = Invoke-AiCommit '-Provider', 'claude'

            $result.ExitCode | Should -Be 0
            $result.Output | Should -Be 'feat(app): add new file', 'docs(app): describe file'
        }

        It 'rejects another type than the forced one' {
            Set-Reply 'feat(app): add new file', 'docs(app): describe file'

            (Invoke-AiCommit '-Provider', 'claude', '-Type', 'docs').Output | Should -Be 'docs(app): describe file'
        }

        It 'fails and prints no candidate when nothing is valid' {
            Set-Reply 'I cannot help with that.'

            $result = Invoke-AiCommit '-Provider', 'copilot'

            $result.ExitCode | Should -Be 1
            $result.Output | Should -BeNullOrEmpty
            $result.Error | Should -Match 'I cannot help with that'
        }

        It 'shows the error of a failed <_> and prints no candidate' -ForEach 'claude', 'copilot' {
            Set-Reply 'model is gone' -ExitCode 3

            $result = Invoke-AiCommit '-Provider', $_

            $result.ExitCode | Should -Be 1
            $result.Output | Should -BeNullOrEmpty
            $result.Error | Should -Match "$_ exited with code 3"
            $result.Error | Should -Match 'model is gone'
        }
    }

    Context 'provider' {

        BeforeEach {
            Set-Content new.txt 'new content'
            git add -A
            Set-Reply 'feat(app): add new file'
        }

        It 'runs <Provider> without tools, with the prompt on stdin' -ForEach @(
            @{ Provider = 'claude'; NoTools = '--tools||' }
            @{ Provider = 'copilot'; NoTools = '--available-tools=none|' }
        ) {
            (Invoke-AiCommit '-Provider', $Provider).ExitCode | Should -Be 0

            Get-Content "$workDir/called.txt" -Raw | ConvertFrom-Json | Should -Be $Provider
            $arguments = Get-Content "$workDir/arguments.txt" -Raw | ConvertFrom-Json
            "$($arguments -join '|')|" | Should -Match ([regex]::Escape($NoTools))
            $arguments[[array]::IndexOf($arguments, '--model') + 1] | Should -Not -BeNullOrEmpty
            $arguments -join ' ' | Should -Not -Match 'new content'
            Get-Content "$workDir/stdin.txt" -Raw | Should -Match '\+new content'
        }

        It 'passes a given model instead of the default' {
            Invoke-AiCommit '-Provider', 'copilot', '-Model', 'other-model' | Out-Null

            $arguments = Get-Content "$workDir/arguments.txt" -Raw | ConvertFrom-Json
            $arguments[[array]::IndexOf($arguments, '--model') + 1] | Should -Be 'other-model'
        }

        It 'fails when the CLI is missing' {
            $pwshDir = Split-Path (Get-Process -Id $PID).Path
            $gitDir = Split-Path (Get-Command git -CommandType Application | Select-Object -First 1).Source
            $env:PATH = "$pwshDir;$gitDir;$env:SystemRoot\System32"
            # git and copilot may share a folder (Scoop shims); then the CLI cannot be hidden
            if (Get-Command copilot -ErrorAction Ignore) { Set-ItResult -Skipped -Because 'copilot sits next to git'; return }

            $result = Invoke-AiCommit '-Provider', 'copilot'

            $result.ExitCode | Should -Be 1
            $result.Output | Should -BeNullOrEmpty
            $result.Error | Should -Match 'copilot CLI not found'
        }
    }
}
