function Update-VSCodeExtensions {
    Invoke-BulkUpdate -Title 'Updating VS Code extensions' -Items 'VS Code extensions' -Action { code --update-extensions }
}
