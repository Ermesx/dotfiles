function Update-UvTools {
    Invoke-BulkUpdate -Title 'Updating uv tools' -Items 'uv tools' -Action {
        # A TLS-intercepting proxy signs with a root CA that only the Windows store has
        Invoke-WithEnvironment @{ UV_SYSTEM_CERTS = '1' } { uv tool upgrade --all }
    } -Section UvTools -Check { Get-UvToolUpdates }
}
