function Get-DotnetSdkUpdates {
    $checkOutput = dotnet sdk check
    if ($LASTEXITCODE -ne 0) { throw "dotnet sdk check failed with exit code $LASTEXITCODE" }

    # An SDK line starts with its version and names the newer one, if any; the text around it depends on the system language
    $sdks = foreach ($line in $checkOutput) {
        if ($line -match '^(\d+\.\d+\.\d\S*)\s+(?:\D.*?(\d+\.\d+\.\d+))?') {
            [pscustomobject]@{ Name = '.NET SDK'; Old = $Matches[1]; New = $Matches[2] }
        }
    }
    # A repository may pin an old SDK whose newer version is installed too
    $sdks | Where-Object { $_.New -and $_.New -notin $sdks.Old }

    # `dotnet sdk check` says nothing about a new major version. The index lists the newest first
    $index = Invoke-RestMethod 'https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json' -ErrorAction Stop
    $newest = ($index.'releases-index' | Where-Object 'support-phase' -In 'active', 'maintenance' | Select-Object -First 1).'latest-sdk'
    $current = $sdks.Old | Sort-Object { [version]($_ -replace '-.*') } | Select-Object -Last 1
    if ($current -and ([version]$newest).Major -gt ([version]($current -replace '-.*')).Major) {
        [pscustomobject]@{ Name = ".NET $(([version]$newest).Major)"; Old = $current; New = $newest }
    }
}
