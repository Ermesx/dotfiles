function Get-UpdateCommands {
    # Install method in packages.yaml -> its update command, in the order Update-All runs them:
    # apps first, they bring the tools the others call; SDKs before the .NET tools, which run on them
    [ordered]@{
        scoop = 'Update-Apps'
        modules = 'Update-Modules'
        dotnetup = 'Update-DotnetSdks'
        dotnet_tools = 'Update-DotnetTools'
        uv_tools = 'Update-UvTools'
        yazi_plugins = 'Update-YaziPlugins'
        vscode_extensions = 'Update-VSCodeExtensions'
    }
}
