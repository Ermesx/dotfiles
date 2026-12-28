function Get-DotnetToolUpdates {
    # Every installed global tool, declared in packages.yaml or not: updating a .NET tool affects
    # nothing outside it, unlike an app installed outside the dotfiles
    # A failure must not read as "up to date"
    $ErrorActionPreference = 'Stop'
    $listJson = dotnet tool list -g --format json
    if ($LASTEXITCODE -ne 0) { throw "dotnet tool list failed with exit code $LASTEXITCODE" }
    $installed = ($listJson | ConvertFrom-Json).data

    foreach ($tool in $installed) {
        $latest = Get-NuGetLatestStableVersion -Id $tool.packageId
        # [version] cannot parse a prerelease suffix
        if ($latest -and $latest -gt [version]($tool.version -replace '-.*')) {
            [pscustomobject]@{
                Name = $tool.packageId
                Old = $tool.version
                New = "$latest"
            }
        }
    }
}
