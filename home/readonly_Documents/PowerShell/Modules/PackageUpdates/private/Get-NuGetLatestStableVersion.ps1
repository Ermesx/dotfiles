function Get-NuGetLatestStableVersion {
    param(
        [Parameter(Mandatory)]
        [string]$Id
    )

    try {
        $index = Invoke-RestMethod -Uri "https://api.nuget.org/v3-flatcontainer/$($Id.ToLowerInvariant())/index.json" -ErrorAction Stop
    }
    catch {
        # Not on nuget.org, for example a tool from a private feed. Any other failure must not read as "up to date"
        if ($_.Exception.Response.StatusCode -eq [System.Net.HttpStatusCode]::NotFound) { return }
        throw
    }
    $index.versions |
        Where-Object { $_ -notmatch '-' } |
        ForEach-Object { [version]$_ } |
        Sort-Object -Descending |
        Select-Object -First 1
}
