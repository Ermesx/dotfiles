# The CLI's Node trusts only its bundled CAs; a TLS-intercepting proxy signs with a root CA that only the Windows store has
$env:NODE_USE_SYSTEM_CA = '1'
