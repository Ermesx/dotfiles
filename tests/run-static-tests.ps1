# Static tests: templates render, no decryption in CI, package manifests, doc links. Reads the working copy only.

Import-Module Pester -MinimumVersion 6.0.0
# -CI: exit non-zero on a failed test, so a red test fails the CI step
Invoke-Pester -Path "$PSScriptRoot\static" -Output Detailed -CI
