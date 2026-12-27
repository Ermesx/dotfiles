function Update-VSCodeExtensions {
    Invoke-BulkUpdate -Title 'Updating VS Code extensions' -Items 'VS Code extensions' -Action {
        $nodeVariables = @{
            # A TLS-intercepting proxy signs with a root CA that only the Windows store has
            NODE_USE_SYSTEM_CA = '1'
            # Behind a proxy the CLI prints a deprecation warning per call, which buries the real errors;
            # appended so options the user already set still reach the CLI
            NODE_OPTIONS = "$env:NODE_OPTIONS --no-deprecation".Trim()
        }
        Invoke-WithEnvironment $nodeVariables { code --update-extensions }
    }
}
