# uv (uvx is a separate command with its own completion)
Invoke-Expression (uv generate-shell-completion powershell | Out-String)
Invoke-Expression (uvx --generate-shell-completion powershell | Out-String)
