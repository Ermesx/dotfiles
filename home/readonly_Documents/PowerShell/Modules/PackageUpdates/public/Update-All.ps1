function Update-All {
    # Runs the update command of every selected method; a failure does not stop the next one
    param(
        [hashtable]$Declared = $Global:PackageUpdatesDeclared
    )

    if (-not $Declared.Methods) {
        Write-Red -Text 'Nothing is declared for updates: run Update-All in a shell that loaded the PowerShell profile'
        return
    }

    $failedMethods = foreach ($updateCommand in (Get-UpdateCommands).GetEnumerator()) {
        $method = $updateCommand.Key
        if ($method -notin $Declared.Methods) { continue }

        # Only these two take the declared names; the others update everything installed
        $arguments = if ($method -in 'scoop', 'modules') { @{ Declared = $Declared } } else { @{} }
        # A command reports a failed item here without throwing
        $script:UpdateFailed = $false
        try {
            $null = & $updateCommand.Value @arguments
        }
        catch {
            Write-Red -Text $_.Exception.Message
            $script:UpdateFailed = $true
        }
        if ($script:UpdateFailed) { $method }
    }

    if ($failedMethods) { Write-Red -Text "Not everything was updated: $($failedMethods -join ', ')" }
}
