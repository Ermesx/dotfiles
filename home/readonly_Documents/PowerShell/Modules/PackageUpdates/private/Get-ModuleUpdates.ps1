function Get-ModuleUpdates {
    param(
        [string[]]$Names = @()
    )

    foreach ($name in $Names) {
        try {
            $installed = Get-InstalledModule -Name $name -ErrorAction Stop
        }
        catch {
            # Not installed: nothing to update
            continue
        }
        # Outside the try: an unavailable Gallery must not read as "up to date"
        $latest = Find-Module -Name $name -ErrorAction Stop
        if ([version]$latest.Version -gt [version]$installed.Version) {
            [pscustomobject]@{
                Name = $installed.Name
                Old = $installed.Version
                New = $latest.Version
            }
        }
    }
}
