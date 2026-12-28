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
}
