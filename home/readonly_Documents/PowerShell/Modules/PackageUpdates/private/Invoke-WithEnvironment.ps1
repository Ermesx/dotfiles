function Invoke-WithEnvironment {
    # Runs $Action with the environment variables set, then puts the previous values back.
    # $Action sees its caller's variables, except ones named like the variables of this function.
    param(
        [Parameter(Mandatory)]
        [hashtable]$Variables,
        [Parameter(Mandatory)]
        [scriptblock]$Action
    )

    $previousValues = @{}
    foreach ($variableName in $Variables.Keys) {
        $previousValues[$variableName] = [Environment]::GetEnvironmentVariable($variableName)
    }
    try {
        foreach ($variableName in $Variables.Keys) {
            Set-Item -Path "Env:$variableName" -Value $Variables[$variableName]
        }
        & $Action
    }
    finally {
        foreach ($variableName in $previousValues.Keys) {
            # A $null value removes the variable
            Set-Item -Path "Env:$variableName" -Value $previousValues[$variableName]
        }
    }
}
