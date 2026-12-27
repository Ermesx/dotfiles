function Invoke-BulkUpdate {
    # For tools that update everything they manage in one call, unlike Invoke-PackageUpdateLoop.
    # $Action receives the item; it fails by throwing or by a non-zero exit code of a native command.
    # With a cache section, $Check returns the rows that are still outdated afterwards.
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [Parameter(Mandatory)]
        [string[]]$Items,
        [Parameter(Mandatory)]
        [scriptblock]$Action,
        [ValidateSet('DotnetSdks', 'UvTools')]
        [string]$Section,
        [scriptblock]$Check
    )

    $result = Invoke-ProgressSteps -Title $Title -Items $Items -Verb Updated -Action $Action
    if ($result.Failed) { $script:UpdateFailed = $true }
    if (-not $Section) { return }

    try {
        $rows = @(& $Check)
    }
    catch {
        # The update itself is done; the section stays as it was until the next refresh
        return
    }
    # Read after the slow check, so a background refresh that ended meanwhile is not overwritten
    $cache = Read-PackageUpdatesCache
    $cache.$Section = $rows
    Write-PackageUpdatesCache -Cache $cache
}
