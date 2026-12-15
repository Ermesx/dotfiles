function Get-FlatContent {
    param (
        [string]$Path
    )
    $Path = Join-Path $HOME $Path
    if (Test-Path -Path $Path) {
        return ((Get-Content -Path $Path -Raw) -replace "[\r\n]+", " ").Trim()
    }
}

# Git comes from Scoop. This fragment loads first, so general_profile.ps1 reuses $gitRoot.
# Not `scoop prefix git`: spawning scoop at every shell start is slow.
$scoopRoot = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $HOME 'scoop' }
$gitRoot = Join-Path $scoopRoot 'apps\git\current'

# Git's file.exe, exported separately for each tool that needs it
$fileExe = Join-Path $gitRoot 'usr\bin\file.exe'

# Initialize the yazi config env variables
$env:YAZI_FILE_ONE = $fileExe

# Hide the .NET SDK welcome banner (first run after each SDK install)
$env:DOTNET_NOLOGO = '1'

# Initialize the ripgrep config env variable
$env:RIPGREP_CONFIG_PATH = Join-Path $HOME ".config\.rgrc"

# Initialize the fzf config env variables
# fzf reads the shared options file itself, so zoxide gets them too although it overwrites FZF_DEFAULT_OPTS;
# a missing file would make every fzf call fail, so a value left by an earlier load or a parent process is cleared
$fzfDefaultOpts = Join-Path $HOME '.config\fzf\fzf-default-opts'
$env:FZF_DEFAULT_OPTS_FILE = if (Test-Path $fzfDefaultOpts) { $fzfDefaultOpts } else { $null }
$env:FZF_FILE_EXE = $fileExe
$env:FZF_CTRL_T_OPTS = Get-FlatContent ".config\fzf\fzf-ctrlt-opts"
$env:FZF_CTRL_R_OPTS = Get-FlatContent ".config\fzf\fzf-ctrlr-opts"
$env:FZF_ALT_C_OPTS = Get-FlatContent ".config\fzf\fzf-altc-opts"

$env:FZF_DEFAULT_COMMAND = Get-FlatContent ".config\fzf\fzf-default-command"
$env:FZF_CTRL_T_COMMAND = Get-FlatContent ".config\fzf\fzf-default-command"
$env:FZF_ALT_C_COMMAND = (Get-FlatContent ".config\fzf\fzf-default-command").Replace('--type f', '--type d')

# fzf in zoxide
$env:_ZO_FZF_OPTS = Get-FlatContent ".config\fzf\fzf-zi-opts"
