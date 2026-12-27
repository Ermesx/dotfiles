function Get-DotnetSdkUpdates {
    # Any failure ends the check: rows from incomplete data would read as "up to date"
    $ErrorActionPreference = 'Stop'

    # 2>$null: the background refresh must not print
    $listJson = dotnetup list --format json --no-verify 2>$null
    if ($LASTEXITCODE -ne 0) { throw "dotnetup list failed with exit code $LASTEXITCODE" }
    $list = $listJson | ConvertFrom-Json

    # '9' and '9.0' are the same channel; repositories may track one channel several times
    $channels = $list.installSpecs |
        Where-Object component -eq 'SDK' |
        ForEach-Object { $_.versionOrChannel -replace '^\d+$', '$0.0' } |
        Select-Object -Unique
    # Previews are left out: no channel moves to them, and [version] cannot parse them
    $installed = $list.installations |
        Where-Object { $_.component -eq 'SDK' -and $_.version -notmatch '-' } |
        ForEach-Object { [version]$_.version }

    $index = Invoke-RestMethod -Uri 'https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json'
    $releases = $index.'releases-index' | Where-Object 'latest-sdk' -notmatch '-'
    # A proxy can answer with its own page and a success status
    if (-not $releases) { throw 'The .NET release index has no releases' }
    $supported = $releases | Where-Object 'support-phase' -in 'active', 'maintenance'
    # Out of support ones too: an old LTS SDK is what the lts channel moves away from
    $ltsVersions = ($releases | Where-Object 'release-type' -eq 'lts').'channel-version'

    foreach ($channel in $channels) {
        switch ($channel) {
            'latest' {
                $candidates = $supported.'latest-sdk'
                $installedInChannel = $installed
            }
            'lts' {
                $candidates = ($supported | Where-Object 'release-type' -eq 'lts').'latest-sdk'
                $installedInChannel = $installed | Where-Object { $_.ToString(2) -in $ltsVersions }
            }
            default {
                # 9.0 -> 9.0.*, 9.0.3xx -> 9.0.3??; an exact version matches only itself, so it is never behind
                $pattern = $channel -replace '^\d+\.\d+$', '$0.*' -replace 'xx$', '??'
                $candidates = @($releases.'latest-sdk') -like $pattern
                $installedInChannel = $installed | Where-Object { "$_" -like $pattern }
            }
        }

        $newest = $candidates | ForEach-Object { [version]$_ } | Sort-Object -Descending | Select-Object -First 1
        $current = $installedInChannel | Sort-Object -Descending | Select-Object -First 1
        if ($current -and $newest -gt $current) {
            [pscustomobject]@{
                Name = $channel
                Old = "$current"
                New = "$newest"
            }
        }
    }
}
