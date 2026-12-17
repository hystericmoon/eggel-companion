# Installs (or updates) Eggel for the current Windows user from the release build.
# Build first: flutter build windows --release (in app/). Then run this script.
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot '..\app\build\windows\x64\runner\Release'
$dst = Join-Path $env:USERPROFILE 'Apps\Eggel'
$exe = Join-Path $dst 'Eggel.exe'

if (-not (Test-Path (Join-Path $src 'Eggel.exe'))) { throw 'No release build found. Run: flutter build windows --release' }
if (Get-Process Eggel -ErrorAction Ignore | Where-Object { $_.Path -eq $exe }) { throw 'Eggel is open. Close it and run this again.' }

New-Item -ItemType Directory -Force $dst | Out-Null
Copy-Item (Join-Path $src '*') $dst -Recurse -Force

$shell = New-Object -ComObject WScript.Shell
foreach ($place in 'Programs', 'Desktop') {
    $link = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath($place)) 'Eggel.lnk'))
    $link.TargetPath = $exe
    $link.WorkingDirectory = $dst
    $link.Description = 'Eggel speaker companion'
    $link.Save()
    "Shortcut: $($link.FullName)"
}
"Installed: $exe"
