# uv (uvx is a separate command with its own completion)
Invoke-Expression (uv generate-shell-completion powershell | Out-String)
Invoke-Expression (uvx --generate-shell-completion powershell | Out-String)

# A TLS-intercepting proxy signs with a root CA that only the Windows store has
$env:UV_SYSTEM_CERTS = '1'
