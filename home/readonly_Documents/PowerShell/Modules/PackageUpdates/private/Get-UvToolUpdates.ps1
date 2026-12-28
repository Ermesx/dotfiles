function Get-UvToolUpdates {
    # Every installed uv tool, declared in packages.yaml or not, as with the .NET tools
    $ErrorActionPreference = 'Stop'

    # 2>$null: the background refresh must not print, and uv reports "No tools installed" there
    $toolLines = uv tool list --outdated 2>$null
    if ($LASTEXITCODE -ne 0) { throw "uv tool list failed with exit code $LASTEXITCODE" }

    # uv has no JSON output here; the other lines are the entry points of each tool
    foreach ($line in $toolLines) {
        if ($line -match '^(\S+) v(\S+) \[latest: (\S+)\]') {
            [pscustomobject]@{
                Name = $Matches[1]
                Old = $Matches[2]
                New = $Matches[3]
            }
        }
    }
}
