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

            It 'asks NuGet about every installed tool' {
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
                Mock Invoke-RestMethod {
                    @{
                        'releases-index' = @(
                            @{ 'support-phase' = 'preview'; 'latest-sdk' = '12.0.100-preview.1' }
                            @{ 'support-phase' = 'active'; 'latest-sdk' = '11.0.101' }
                            @{ 'support-phase' = 'active'; 'latest-sdk' = '10.0.405' }
                        )
                    }
                }
            }

            It 'reports a new major version, but not a preview' {
                Mock dotnet {
                    $global:LASTEXITCODE = 0
                    '9.0.321       .NET 9.0 is out of support.', '10.0.405      Up to date.'
                }

                $rows = @(Get-DotnetSdkUpdates)

                $rows.Count | Should -Be 1
                $rows[0].Name | Should -Be '.NET 11'
                $rows[0].Old | Should -Be '10.0.405'
                $rows[0].New | Should -Be '11.0.101'
            }

            It 'reports only the SDKs with a newer version, in <Language>' -ForEach @(
                @{ Language = 'English'; Patch = 'Patch 10.0.405 is available.'; Current = 'Up to date.'; Unsupported = '.NET 9.0 is out of support.' }
                @{ Language = 'Polish'; Patch = 'Poprawka 10.0.405 jest dostępna.'; Current = 'Aktualne.'; Unsupported = 'Platforma .NET 9.0 nie jest już wspierana.' }
            ) {
                Mock dotnet {
                    $global:LASTEXITCODE = 0
                    '.NET SDKs:', 'Version       Status', '-----------------------'
                    "9.0.321       $Unsupported"
                    "10.0.401      $Patch"
                    "11.0.101      $Current"
                    "Microsoft.NETCore.App      10.0.12      $($Patch -replace '405', '16')"
                }

                $rows = @(Get-DotnetSdkUpdates)

                $rows.Count | Should -Be 1
                $rows[0].Old | Should -Be '10.0.401'
                $rows[0].New | Should -Be '10.0.405'
                Should -Invoke dotnet -ParameterFilter { ($args -join ' ') -eq 'sdk check' }
            }

            It 'leaves out an old SDK whose newer version is installed too' {
                Mock dotnet {
                    $global:LASTEXITCODE = 0
                    '10.0.401      Patch 10.0.405 is available.', '10.0.405      Up to date.', '11.0.101      Up to date.'
                }

                Get-DotnetSdkUpdates | Should -BeNullOrEmpty
            }

            It 'throws when dotnet fails' {
                Mock dotnet { $global:LASTEXITCODE = 1 }

                { Get-DotnetSdkUpdates } | Should -Throw '*exit code 1*'
            }
        }

        Context 'Get-UvToolUpdates' {
            It 'reads uv rows and skips entry points' {
                Mock uv {
                    $global:LASTEXITCODE = 0
                    'cowsay v6.0 [latest: 6.1]'
                    '- cowsay'
                }

                $rows = @(Get-UvToolUpdates)

                $rows.Count | Should -Be 1
                $rows[0].Name | Should -Be 'cowsay'
                $rows[0].Old | Should -Be '6.0'
                $rows[0].New | Should -Be '6.1'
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
    }
}
