function Update-UvTools {
    Invoke-BulkUpdate -Title 'Updating uv tools' -Items 'uv tools' -Action { uv tool upgrade --all } -Section UvTools -Check { Get-UvToolUpdates }
}
