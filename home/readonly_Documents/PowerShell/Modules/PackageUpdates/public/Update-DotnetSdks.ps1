function Update-DotnetSdks {
    # `dotnetup update` does not update dotnetup itself
    Invoke-BulkUpdate -Title 'Updating .NET SDKs' -Items 'dotnetup', 'SDKs and runtimes' -Action {
        param($item)
        if ($item -eq 'dotnetup') { dotnetup self update --no-progress } else { dotnetup update --no-progress }
    } -Section DotnetSdks -Check { Get-DotnetSdkUpdates }
}
