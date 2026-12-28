function Update-YaziPlugins {
    Invoke-BulkUpdate -Title 'Updating yazi plugins' -Items 'yazi plugins' -Action { ya pkg upgrade }
}
