#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.0.0' }

BeforeDiscovery {
    # InModuleScope below runs at discovery, so the module must be loaded before BeforeAll
    Import-Module PackageUpdates -Force -DisableNameChecking
}

Describe 'PackageUpdates checks' {

    BeforeAll {
        # Scoop is not on the host and the others may be missing; Mock needs a command to replace
        function global:scoop { }
        function global:dotnet { }
        function global:dotnetup { }
        function global:uv { }
    }

    AfterAll {
        Remove-Item function:global:scoop, function:global:dotnet, function:global:dotnetup, function:global:uv `
            -ErrorAction SilentlyContinue
    }

    InModuleScope PackageUpdates {

        Context 'Get-ScoopAppUpdates' {
            BeforeAll {
                function New-StatusRow($Name, $Installed, $Latest, $Info = '') {
                    [pscustomobject]@{
                        Name = $Name
                        'Installed Version' = $Installed
                        'Latest Version' = $Latest
                        'Missing Dependencies' = ''
                        Info = $Info
                    }
                }
                Mock scoop {
                    'Scoop is up to date.'
                    New-StatusRow 'git' '2.50' '2.51'
                    New-StatusRow 'hasklig-nf' '3.3' '3.4'
                    New-StatusRow 'jq' '1.7' '1.8' 'Held package'
                    New-StatusRow 'fzf' '0.60' '0.61'
                    New-StatusRow 'bat' '0.25' '' 'Install failed'
                }
            }

            It 'keeps only declared, outdated, not held apps, ignoring name case' {
                $rows = @(Get-ScoopAppUpdates -Names 'git', 'Hasklig-NF', 'jq', 'bat')

                $rows.Name | Should -Be @('git', 'hasklig-nf')
                $rows[0].Old | Should -Be '2.50'
                $rows[0].New | Should -Be '2.51'
            }

            It 'reads the local status' {
                Get-ScoopAppUpdates -Names 'git' | Out-Null

                Should -Invoke scoop -ParameterFilter { $args -contains 'status' -and $args -contains '--local' }
            }
        }

        Context 'Get-ModuleUpdates' {
            BeforeAll {
                Mock Get-InstalledModule {
                    switch ($Name) {
                        'PSfzf' { [pscustomobject]@{ Name = 'PSfzf'; Version = [version]'2.6.0' } }
                        'posh-git' { [pscustomobject]@{ Name = 'posh-git'; Version = [version]'1.1.0' } }
                        default { throw "No match was found for '$Name'" }
                    }
                }
                Mock Find-Module {
                    switch ($Name) {
                        'PSfzf' { [pscustomobject]@{ Name = 'PSfzf'; Version = [version]'2.7.0' } }
                        'posh-git' { [pscustomobject]@{ Name = 'posh-git'; Version = [version]'1.1.0' } }
                    }
                }
            }

            It 'reports a declared module with a newer Gallery version' {
                $rows = @(Get-ModuleUpdates -Names 'PSfzf', 'posh-git', 'Pester')

                $rows.Count | Should -Be 1
                $rows[0].Name | Should -Be 'PSfzf'
                "$($rows[0].Old)" | Should -Be '2.6.0'
                "$($rows[0].New)" | Should -Be '2.7.0'
            }

            It 'throws when the Gallery is unavailable' {
                Mock Find-Module { throw 'Gallery down' }

                { Get-ModuleUpdates -Names 'PSfzf' } | Should -Throw 'Gallery down'
            }

            It 'queries the Gallery only for installed declared modules' {
                Get-ModuleUpdates -Names 'PSfzf', 'posh-git', 'Pester' | Out-Null

                Should -Invoke Find-Module -Times 2 -Exactly
                Should -Invoke Find-Module -Times 0 -Exactly -ParameterFilter { $Name -eq 'Pester' }
            }
        }

        Context 'Get-NuGetLatestStableVersion' {
            It 'returns the highest stable version from the lowercased id' {
                Mock Invoke-RestMethod { @{ versions = @('9.0.10', '10.0.0', '10.0.1-preview.1') } }

                Get-NuGetLatestStableVersion -Id 'Dotnet-EF' | Should -Be ([version]'10.0.0')
                Should -Invoke Invoke-RestMethod -ParameterFilter {
                    $Uri -eq 'https://api.nuget.org/v3-flatcontainer/dotnet-ef/index.json'
                }
            }

            It 'throws when NuGet is unavailable' {
                Mock Invoke-RestMethod { throw 'offline' }

                { Get-NuGetLatestStableVersion -Id 'dotnet-ef' } | Should -Throw 'offline'
            }

            It 'returns nothing for a tool that NuGet does not have' {
                Mock Invoke-RestMethod {
                    throw [Microsoft.PowerShell.Commands.HttpResponseException]::new(
                        'Not Found', [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::NotFound))
                }

                Get-NuGetLatestStableVersion -Id 'my-own-tool' | Should -BeNullOrEmpty
            }
        }

        Context 'Get-DotnetToolUpdates' {
            BeforeAll {
                Mock dotnet {
                    $global:LASTEXITCODE = 0
                    '{"version":1,"data":[{"packageId":"dotnet-ef","version":"9.0.10"},{"packageId":"refitter","version":"1.6.5"},{"packageId":"upgrade-assistant","version":"1.0.518"}]}'
                }
                Mock Get-NuGetLatestStableVersion {
                    switch ($Id) {
                        'dotnet-ef' { [version]'10.0.0' }
                        'upgrade-assistant' { [version]'1.0.600' }
                        default { $null }
                    }
                }
            }

            It 'reports every installed tool with a newer stable version, declared or not' {
                $rows = @(Get-DotnetToolUpdates)

                $rows.Name | Should -Be @('dotnet-ef', 'upgrade-assistant')
                "$($rows[0].Old)" | Should -Be '9.0.10'
                "$($rows[0].New)" | Should -Be '10.0.0'
            }

            It 'still reports the others when NuGet does not have one tool' {
                Get-DotnetToolUpdates | Out-Null

                Should -Invoke Get-NuGetLatestStableVersion -Times 3 -Exactly
            }

            It 'compares a prerelease by its number and still reports the others' {
                Mock dotnet {
                    $global:LASTEXITCODE = 0
                    '{"version":1,"data":[{"packageId":"dotnet-ef","version":"9.0.0-preview.1"},{"packageId":"upgrade-assistant","version":"1.0.518"}]}'
                }

                $rows = @(Get-DotnetToolUpdates)

                $rows.Name | Should -Be @('dotnet-ef', 'upgrade-assistant')
                $rows[0].Old | Should -Be '9.0.0-preview.1'
            }

            It 'throws when dotnet fails' {
                Mock dotnet { $global:LASTEXITCODE = 1 }

                { Get-DotnetToolUpdates } | Should -Throw '*exit code 1*'
            }

            It 'lists the global tools as JSON' {
                Get-DotnetToolUpdates | Out-Null

                Should -Invoke dotnet -ParameterFilter { ($args -join ' ') -eq 'tool list -g --format json' }
            }
        }

        Context 'Get-DotnetSdkUpdates' {
            BeforeAll {
                function Set-DotnetupList([string[]]$Channels, [string[]]$Installed) {
                    $script:dotnetupList = @{
                        installSpecs = @(
                            $Channels | ForEach-Object { @{ component = 'SDK'; versionOrChannel = $_ } }
                            @{ component = 'Runtime'; versionOrChannel = '9.0' }
                        )
                        installations = @(
                            $Installed | ForEach-Object { @{ component = 'SDK'; version = $_ } }
                            @{ component = 'Runtime'; version = '9.0.1' }
                        )
                    } | ConvertTo-Json -Depth 5
                }
                function New-Release($Channel, $Phase, $Type, $LatestSdk) {
                    [pscustomobject]@{
                        'channel-version' = $Channel
                        'support-phase' = $Phase
                        'release-type' = $Type
                        'latest-sdk' = $LatestSdk
                    }
                }
                Mock dotnetup {
                    $global:LASTEXITCODE = 0
                    $script:dotnetupList
                }
                Mock Invoke-RestMethod {
                    [pscustomobject]@{
                        'releases-index' = @(
                            New-Release '12.0' 'preview' 'sts' '12.0.100-preview.1'
                            New-Release '11.0' 'active' 'sts' '11.0.101'
                            New-Release '10.0' 'active' 'lts' '10.0.405'
                            New-Release '9.0' 'eol' 'sts' '9.0.321'
                            New-Release '8.0' 'eol' 'lts' '8.0.428'
                        )
                    }
                }
            }

            It '<Name>' -ForEach @(
                @{
                    Name = 'reports lts and latest behind the index'
                    Channels = 'lts', 'latest'; Installed = '10.0.401', '11.0.100'
                    Expected = 'lts 10.0.401 10.0.405', 'latest 11.0.100 11.0.101'
                }
                @{
                    Name = 'reports a new major version for latest'
                    Channels = 'latest'; Installed = '10.0.405'
                    Expected = 'latest 10.0.405 11.0.101'
                }
                @{
                    Name = 'reports a new major version for lts when the installed one is out of support'
                    Channels = 'lts'; Installed = '8.0.428', '11.0.101'
                    Expected = 'lts 8.0.428 10.0.405'
                }
                @{
                    Name = 'reports nothing when up to date'
                    Channels = 'lts', 'latest'; Installed = '10.0.405', '11.0.101'
                    Expected = @()
                }
                @{
                    Name = 'reports nothing for a channel without an installed stable SDK'
                    Channels = 'lts', 'latest', '9.0'; Installed = '12.0.100-preview.1'
                    Expected = @()
                }
                @{
                    Name = 'compares a version channel within its version'
                    Channels = '9.0'; Installed = '9.0.304', '11.0.101'
                    Expected = '9.0 9.0.304 9.0.321'
                }
                @{
                    Name = 'treats a major version and its .0 channel as one'
                    Channels = '9', '9.0'; Installed = '9.0.304'
                    Expected = '9.0 9.0.304 9.0.321'
                }
                @{
                    Name = 'never reports an exact version'
                    Channels = 'lts', '10.0.401'; Installed = '10.0.401'
                    Expected = 'lts 10.0.401 10.0.405'
                }
                @{
                    Name = 'reports a feature band only for an SDK in that band'
                    Channels = '9.0.3xx', '10.0.1xx'; Installed = '9.0.304', '10.0.103'
                    Expected = '9.0.3xx 9.0.304 9.0.321'
                }
                @{
                    Name = 'lists a channel tracked by two repositories once'
                    Channels = '9.0.3xx', '9.0.3xx'; Installed = '9.0.304'
                    Expected = '9.0.3xx 9.0.304 9.0.321'
                }
            ) {
                Set-DotnetupList -Channels $Channels -Installed $Installed

                $rows = @(Get-DotnetSdkUpdates | ForEach-Object { "$($_.Name) $($_.Old) $($_.New)" })

                $rows | Should -Be @($Expected)
            }

            It 'lists what dotnetup tracks as JSON' {
                Set-DotnetupList -Channels 'lts' -Installed '10.0.405'

                Get-DotnetSdkUpdates | Out-Null

                Should -Invoke dotnetup -ParameterFilter { ($args -join ' ') -eq 'list --format json --no-verify' }
            }

            It 'throws when the release index is unavailable' {
                Set-DotnetupList -Channels 'lts' -Installed '10.0.401'
                Mock Invoke-RestMethod { throw 'offline' }

                { Get-DotnetSdkUpdates } | Should -Throw 'offline'
            }

            It 'throws when the answer is not the release index' {
                Set-DotnetupList -Channels 'lts' -Installed '10.0.401'
                Mock Invoke-RestMethod { '<html>Sign in</html>' }

                { Get-DotnetSdkUpdates } | Should -Throw '*release index*'
            }

            It 'throws when dotnetup fails' {
                Mock dotnetup { $global:LASTEXITCODE = 1 }

                { Get-DotnetSdkUpdates } | Should -Throw '*exit code 1*'
            }

            It 'throws when dotnetup is missing' {
                Mock dotnetup { & 'missing-on-this-machine' }

                { Get-DotnetSdkUpdates } | Should -Throw '*missing-on-this-machine*'
            }
        }

        Context 'Get-UvToolUpdates' {
            It 'reads uv rows and skips entry points' {
                Mock uv {
                    $script:certificatesDuringCall = $env:UV_SYSTEM_CERTS
                    $global:LASTEXITCODE = 0
                    'cowsay v6.0 [latest: 6.1]'
                    '- cowsay'
                }

                $rows = @(Get-UvToolUpdates)

                $rows.Count | Should -Be 1
                $rows[0].Name | Should -Be 'cowsay'
                $rows[0].Old | Should -Be '6.0'
                $rows[0].New | Should -Be '6.1'
                $script:certificatesDuringCall | Should -Be '1'
                Should -Invoke uv -ParameterFilter { ($args -join ' ') -eq 'tool list --outdated' }
            }

            It 'throws when uv fails' {
                Mock uv { $global:LASTEXITCODE = 2 }

                { Get-UvToolUpdates } | Should -Throw '*exit code 2*'
            }

            It 'throws when uv is missing' {
                Mock uv { & 'missing-on-this-machine' }

                { Get-UvToolUpdates } | Should -Throw '*missing-on-this-machine*'
            }
        }

        Context 'Invoke-WithEnvironment' {
            BeforeEach {
                $env:PACKAGE_UPDATES_SET = 'old'
                Remove-Item Env:PACKAGE_UPDATES_UNSET -ErrorAction SilentlyContinue
                $newValues = @{ PACKAGE_UPDATES_SET = 'new'; PACKAGE_UPDATES_UNSET = 'new' }
            }

            AfterAll {
                Remove-Item Env:PACKAGE_UPDATES_SET, Env:PACKAGE_UPDATES_UNSET -ErrorAction SilentlyContinue
            }

            It 'sets the variables for the action, which sees the variables of its caller' {
                $name = 'cowsay'

                Invoke-WithEnvironment $newValues { "$name $env:PACKAGE_UPDATES_SET $env:PACKAGE_UPDATES_UNSET" } |
                    Should -Be 'cowsay new new'
            }

            It 'restores the environment, also after an error' {
                Invoke-WithEnvironment $newValues { }
                $env:PACKAGE_UPDATES_SET | Should -Be 'old'
                Test-Path Env:PACKAGE_UPDATES_UNSET | Should -BeFalse

                { Invoke-WithEnvironment $newValues { throw 'failed' } } | Should -Throw 'failed'
                $env:PACKAGE_UPDATES_SET | Should -Be 'old'
                Test-Path Env:PACKAGE_UPDATES_UNSET | Should -BeFalse
            }
        }
    }
}
