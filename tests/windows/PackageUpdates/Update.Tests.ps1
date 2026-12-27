#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

BeforeDiscovery {
    # InModuleScope below runs at discovery, so the module must be loaded before BeforeAll
    Import-Module PackageUpdates -Force -DisableNameChecking
}

Describe 'update commands' {

    BeforeAll {
        # Mock needs a command to replace, and a stub keeps a test without a mock from updating the host
        function global:scoop { }
        function global:dotnet { }
        function global:dotnetup { }
        function global:uv { }
        function global:ya { }
        function global:code { }
        # Plain output: no live line, so the captured lines are the whole report
        $script:previousCI = $env:CI
        $env:CI = 'true'
    }

    AfterAll {
        Remove-Item function:global:scoop, function:global:dotnet, function:global:dotnetup, function:global:uv,
            function:global:ya, function:global:code -ErrorAction SilentlyContinue
        if ($null -eq $script:previousCI) { Remove-Item Env:CI -ErrorAction SilentlyContinue } else { $env:CI = $script:previousCI }
    }

    InModuleScope PackageUpdates {

        BeforeEach {
            $script:CacheFile = Join-Path $TestDrive 'cache.json'
            $lastRun = [datetime]'2026-11-20T10:00:00'
            $row = { param($name) [pscustomobject]@{ Name = $name; Old = '1.0'; New = '2.0' } }
            Write-PackageUpdatesCache -Cache ([pscustomobject]@{
                LastRun = $lastRun
                Apps = @(& $row 'cached-app')
                Modules = @(& $row 'cached-module')
                DotnetTools = @(& $row 'cached-tool')
            })
            $d = @{ Apps = @('git', 'jq', 'bat'); Modules = @('PSfzf', 'posh-git') }

            Mock Write-Red { }
            # The lines the module printed (information records); anything else is not output of the report
            $lines = { process { if ($_ -is [System.Management.Automation.InformationRecord]) { "$($_.MessageData)" } } }
        }

        Context 'Update-Apps' {
            BeforeEach {
                $script:scoopCalls = [System.Collections.Generic.List[string]]::new()
                Mock scoop {
                    $script:scoopCalls.Add($args -join ' ')
                    $global:LASTEXITCODE = if ($args -contains 'jq') { 1 } else { 0 }
                }
                # First call: before the updates; second call: the state after them
                $script:statusCalls = 0
                Mock Get-ScoopAppUpdates {
                    $script:statusCalls++
                    $names = if ($script:statusCalls -eq 1) { 'git', 'jq', 'bat' } else { $script:stillOutdated }
                    $names | ForEach-Object { & $row $_ }
                }
                $script:stillOutdated = @('jq')
            }

            It 'reports an app Scoop skipped with exit code 0 (running process) and keeps it in the cache' {
                $script:stillOutdated = @('jq', 'git')

                Update-Apps -Declared $d 6>&1 | Out-Null

                Should -Invoke Write-Red -ParameterFilter { $Text -like 'Not updated: git is still outdated*' }
                Should -Invoke Write-Red -Times 0 -Exactly -ParameterFilter { $Text -like 'Not updated: jq*' }
                @((Read-PackageUpdatesCache).Apps).Name | Should -Be @('jq', 'git')
            }

            It 'updates Scoop, then every app, and keeps going after a failure' {
                $out = @(Update-Apps -Declared $d 6>&1 | & $lines)

                $script:scoopCalls | Should -Be @('update', 'update git', 'update jq', 'update bat')
                $out | Should -Contain '✗ jq'
                $out | Should -Contain '✗ 1 failed: jq'
                Should -Invoke Write-Red -Times 0 -Exactly
            }

            It 'prints a done line with the version change for an app that updated' {
                $out = @(Update-Apps -Declared $d 6>&1 | & $lines)

                ($out -join "`n") | Should -Match '(?m)^✓ git\s+1\.0 → 2\.0\s+\S+$'
                $out | Should -Contain '► Updating Apps'
                ($out -join "`n") | Should -Match '(?m)^✓ 2 updated in '
            }

            It 'reports Scoop and buckets as one line without a summary' {
                $out = @(Update-Apps -Declared $d 6>&1 | & $lines)

                $out | Should -Contain '► Updating Scoop and buckets'
                @($out -match '(?m)^✓ Scoop and buckets').Count | Should -Be 1
                # The only summary lines are the ones of the app loop
                @($out -match ' updated in ').Count | Should -Be 1
            }

            It 'computes the list after updating Scoop, with the declared apps' {
                Update-Apps -Declared $d 6>&1 | Out-Null

                Should -Invoke Get-ScoopAppUpdates -Times 2 -Exactly -ParameterFilter { "$Names" -eq 'git jq bat' }
            }

            It 'keeps only the failed app in the cache and leaves the rest of it' {
                Update-Apps -Declared $d 6>&1 | Out-Null

                $cache = Read-PackageUpdatesCache
                @($cache.Apps).Name | Should -Be @('jq')
                $cache.LastRun | Should -Be $lastRun
                @($cache.Modules).Name | Should -Be @('cached-module')
                @($cache.DotnetTools).Name | Should -Be @('cached-tool')
            }

            It 'updates no app when none is outdated' {
                $script:stillOutdated = @()
                Mock Get-ScoopAppUpdates { }

                Update-Apps -Declared $d 6>&1 | Out-Null

                $script:scoopCalls | Should -Be @('update')
                @((Read-PackageUpdatesCache).Apps).Count | Should -Be 0
            }
        }

        Context 'Update-Modules' {
            BeforeEach {
                Mock Get-ModuleUpdates { 'PSfzf', 'posh-git' | ForEach-Object { & $row $_ } }
                Mock Update-Module { if ($Name -eq 'PSfzf') { throw 'locked' } }
            }

            It 'updates every module in the user scope and keeps going after a failure' {
                $out = @(Update-Modules -Declared $d 6>&1 | & $lines)

                Should -Invoke Update-Module -Times 2 -Exactly -ParameterFilter { $Scope -eq 'CurrentUser' }
                $out | Should -Contain '✗ PSfzf'
                ($out -join "`n") | Should -Match '(?m)^✓ posh-git'
            }

            It 'shows why a module failed' {
                $out = @(Update-Modules -Declared $d 6>&1 | & $lines)

                ($out -join "`n") | Should -Match 'locked'
            }

            It 'keeps only the failed module in the cache' {
                Update-Modules -Declared $d 6>&1 | Out-Null

                $cache = Read-PackageUpdatesCache
                @($cache.Modules).Name | Should -Be @('PSfzf')
                @($cache.Apps).Name | Should -Be @('cached-app')
            }
        }

        Context 'Update-DotnetTools' {
            BeforeEach {
                $script:dotnetCalls = [System.Collections.Generic.List[string]]::new()
                Mock Get-DotnetToolUpdates { 'dotnet-ef', 'refitter' | ForEach-Object { & $row $_ } }
                Mock dotnet {
                    $script:dotnetCalls.Add($args -join ' ')
                    $global:LASTEXITCODE = if ($args -contains 'refitter') { 1 } else { 0 }
                }
            }

            It 'updates every tool and keeps going after a failure' {
                $out = @(Update-DotnetTools 6>&1 | & $lines)

                $script:dotnetCalls | Should -Be @('tool update -g dotnet-ef', 'tool update -g refitter')
                $out | Should -Contain '✗ refitter'
                ($out -join "`n") | Should -Match '(?m)^✓ dotnet-ef'
            }

            It 'reports a failed tool even when dotnet writes to stdout' {
                Mock dotnet {
                    "Tool 'refitter' failed to update."
                    $global:LASTEXITCODE = if ($args -contains 'refitter') { 1 } else { 0 }
                }

                $out = @(Update-DotnetTools 6>&1 | & $lines)

                $out | Should -Contain '✗ refitter'
                ($out -join "`n") | Should -Match "failed to update"
                @((Read-PackageUpdatesCache).DotnetTools).Name | Should -Be @('refitter')
            }

            It 'keeps only the failed tool in the cache' {
                Update-DotnetTools 6>&1 | Out-Null

                @((Read-PackageUpdatesCache).DotnetTools).Name | Should -Be @('refitter')
            }
        }

        Context 'Failure flag of the commands that update item by item' {
            BeforeEach {
                $script:UpdateFailed = $false
                Mock scoop { $global:LASTEXITCODE = 0 }
                Mock Get-ScoopAppUpdates { }
            }

            It 'is set when a tool fails' {
                Mock Get-DotnetToolUpdates { & $row 'refitter' }
                Mock dotnet { $global:LASTEXITCODE = 1 }

                Update-DotnetTools 6>&1 | Out-Null

                $script:UpdateFailed | Should -BeTrue
            }

            It 'is set when the update of Scoop and the buckets fails' {
                Mock scoop { $global:LASTEXITCODE = 1 }

                Update-Apps -Declared $d 6>&1 | Out-Null

                $script:UpdateFailed | Should -BeTrue
            }

            It 'is set when Scoop skips an app with exit code 0' {
                Mock Get-ScoopAppUpdates { & $row 'git' }

                Update-Apps -Declared $d 6>&1 | Out-Null

                $script:UpdateFailed | Should -BeTrue
            }

            It 'stays unset when nothing failed' {
                Update-Apps -Declared $d 6>&1 | Out-Null

                $script:UpdateFailed | Should -BeFalse
            }
        }

        Context 'Update-DotnetSdks' {
            BeforeEach {
                $script:UpdateFailed = $false
                $script:dotnetupCalls = [System.Collections.Generic.List[string]]::new()
                Mock dotnetup {
                    $script:dotnetupCalls.Add($args -join ' ')
                    $global:LASTEXITCODE = 0
                }
                Mock Get-DotnetSdkUpdates { & $row 'lts' }
            }

            It 'updates dotnetup, then all SDKs in one call' {
                Update-DotnetSdks 6>&1 | Out-Null

                $script:dotnetupCalls | Should -Be @('self update --no-progress', 'update --no-progress')
                $script:UpdateFailed | Should -BeFalse
            }

            It 'updates the SDKs also when dotnetup cannot update itself' {
                Mock dotnetup {
                    $script:dotnetupCalls.Add($args -join ' ')
                    $global:LASTEXITCODE = if ($args -contains 'self') { 1 } else { 0 }
                }

                Update-DotnetSdks 6>&1 | Out-Null

                $script:dotnetupCalls | Should -Be @('self update --no-progress', 'update --no-progress')
                $script:UpdateFailed | Should -BeTrue
            }

            It 'keeps what is still outdated in the cache' {
                Update-DotnetSdks 6>&1 | Out-Null

                $cache = Read-PackageUpdatesCache
                @($cache.DotnetSdks).Name | Should -Be @('lts')
                @($cache.Apps).Name | Should -Be @('cached-app')
                $cache.LastRun | Should -Be $lastRun
            }

            It 'keeps the previous cache section when the check fails, which is not a failed update' {
                $cache = Read-PackageUpdatesCache
                $cache.DotnetSdks = @(& $row 'cached-sdk')
                Write-PackageUpdatesCache -Cache $cache
                Mock Get-DotnetSdkUpdates { throw 'offline' }

                Update-DotnetSdks 6>&1 | Out-Null

                @((Read-PackageUpdatesCache).DotnetSdks).Name | Should -Be @('cached-sdk')
                $script:UpdateFailed | Should -BeFalse
            }
        }

        Context 'Update-UvTools' {
            BeforeEach {
                Mock uv {
                    $script:uvCall = $args -join ' '
                    $script:uvCerts = $env:UV_SYSTEM_CERTS
                    $global:LASTEXITCODE = 0
                }
                Mock Get-UvToolUpdates { & $row 'ruff' }
            }

            It 'upgrades all uv tools with the Windows certificates' {
                Update-UvTools 6>&1 | Out-Null

                $script:uvCall | Should -Be 'tool upgrade --all'
                $script:uvCerts | Should -Be '1'
                @((Read-PackageUpdatesCache).UvTools).Name | Should -Be @('ruff')
            }
        }

        Context 'Update-YaziPlugins' {
            It 'upgrades yazi plugins' {
                Mock ya { $script:yaCall = $args -join ' ' }

                Update-YaziPlugins 6>&1 | Out-Null

                $script:yaCall | Should -Be 'pkg upgrade'
            }
        }

        Context 'Update-VSCodeExtensions' {
            BeforeEach {
                $previousNodeOptions = $env:NODE_OPTIONS
                $env:NODE_OPTIONS = '--max-old-space-size=4096'
                Mock code {
                    $script:codeCall = $args -join ' '
                    $script:nodeSystemCa = $env:NODE_USE_SYSTEM_CA
                    $script:nodeOptions = $env:NODE_OPTIONS
                }
            }

            AfterEach {
                Set-Item Env:NODE_OPTIONS $previousNodeOptions
            }

            It 'updates VS Code extensions with the Windows certificates' {
                Update-VSCodeExtensions 6>&1 | Out-Null

                $script:codeCall | Should -Be '--update-extensions'
                $script:nodeSystemCa | Should -Be '1'
                $script:nodeOptions | Should -Be '--max-old-space-size=4096 --no-deprecation'
                $env:NODE_OPTIONS | Should -Be '--max-old-space-size=4096'
            }
        }

        Context 'Update-All' {
            BeforeEach {
                $script:updateCalls = [System.Collections.Generic.List[string]]::new()
                Mock Update-Apps { $script:updateCalls.Add("Update-Apps $($Declared.Apps)") }
                Mock Update-Modules { $script:updateCalls.Add("Update-Modules $($Declared.Modules)") }
                Mock Update-DotnetSdks { $script:updateCalls.Add('Update-DotnetSdks') }
                Mock Update-DotnetTools { $script:updateCalls.Add('Update-DotnetTools') }
                Mock Update-UvTools { $script:updateCalls.Add('Update-UvTools') }
                Mock Update-YaziPlugins { $script:updateCalls.Add('Update-YaziPlugins') }
                Mock Update-VSCodeExtensions { $script:updateCalls.Add('Update-VSCodeExtensions') }
                # Not in the update order: the order must not come from here
                $d.Methods = @('vscode_extensions', 'yazi_plugins', 'uv_tools', 'dotnet_tools', 'dotnetup', 'modules', 'scoop')
            }

            It 'runs the selected methods in order' {
                Update-All -Declared $d

                $script:updateCalls | Should -Be @(
                    'Update-Apps git jq bat', 'Update-Modules PSfzf posh-git', 'Update-DotnetSdks', 'Update-DotnetTools',
                    'Update-UvTools', 'Update-YaziPlugins', 'Update-VSCodeExtensions')
            }

            It 'skips a method that is not selected' {
                $d.Methods = @('scoop', 'uv_tools')

                Update-All -Declared $d

                $script:updateCalls | Should -Be @('Update-Apps git jq bat', 'Update-UvTools')
            }

            It 'continues after a command throws and names the method at the end' {
                Mock Update-DotnetSdks { throw 'no such command' }

                Update-All -Declared $d

                $script:updateCalls | Should -Contain 'Update-VSCodeExtensions'
                Should -Invoke Write-Red -Times 1 -Exactly -ParameterFilter { $Text -eq 'no such command' }
                Should -Invoke Write-Red -Times 1 -Exactly -ParameterFilter { $Text -eq 'Not everything was updated: dotnetup' }
            }

            It 'names a method whose item failed without throwing' {
                Mock Update-UvTools { $script:UpdateFailed = $true }

                Update-All -Declared $d

                Should -Invoke Write-Red -Times 1 -Exactly
                Should -Invoke Write-Red -ParameterFilter { $Text -eq 'Not everything was updated: uv_tools' }
            }

            It 'says nothing at the end when all succeeded' {
                # Left over from a command run before this one
                $script:UpdateFailed = $true

                Update-All -Declared $d

                Should -Invoke Write-Red -Times 0 -Exactly
            }

            It 'says why when nothing is declared' {
                Update-All -Declared $null

                $script:updateCalls | Should -BeNullOrEmpty
                Should -Invoke Write-Red -Times 1 -Exactly -ParameterFilter { $Text -like 'Nothing is declared*' }
            }

            It 'returns nothing' {
                Mock Update-Apps { 'output' }

                Update-All -Declared $d | Should -BeNullOrEmpty
            }
        }

        Context 'Update-All with a real command' {
            It 'names the method when its program <reason>' -ForEach @(
                @{ reason = 'exits with an error'; program = { $global:LASTEXITCODE = 1 } }
                @{ reason = 'is missing'; program = { throw 'not recognized' } }
            ) {
                Mock ya $program

                Update-All -Declared @{ Methods = @('yazi_plugins') } 6>$null | Should -BeNullOrEmpty

                Should -Invoke Write-Red -Times 1 -Exactly -ParameterFilter { $Text -eq 'Not everything was updated: yazi_plugins' }
            }
        }
    }
}
