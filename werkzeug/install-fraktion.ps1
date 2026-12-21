<#
.SYNOPSIS
Install the current bw_fraktion working copy and verify every file.
.EXAMPLE
.\werkzeug\install-fraktion.ps1 -CheckOnly
.EXAMPLE
.\werkzeug\install-fraktion.ps1 -GameDir 'D:\SteamLibrary\steamapps\common\Defilade'
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$GameDir = 'C:\Program Files (x86)\Steam\steamapps\common\Defilade',
    [switch]$CheckOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Assert-PlainPath([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing link or junction: $Path"
    }
}

function Get-ModHashes([string]$Folder) {
    Assert-PlainPath $Folder
    $result = @{}
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($Folder)
    while ($pending.Count) {
        foreach ($item in Get-ChildItem -LiteralPath $pending.Pop() -Force) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Refusing link or junction: $($item.FullName)"
            }
            if ($item.PSIsContainer) {
                $pending.Push($item.FullName)
            } else {
                $name = $item.FullName.Substring($Folder.Length + 1)
                $result[$name] = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
            }
        }
    }
    return $result
}

function Compare-ModHashes($Expected, $Actual) {
    foreach ($key in $Expected.Keys) {
        if ($Expected[$key] -ne $Actual[$key]) { $key }
    }
    foreach ($key in $Actual.Keys) {
        if (!$Expected.ContainsKey($key)) { $key }
    }
}

function Assert-ModCopy([string]$Folder, $Expected) {
    $diff = @(Compare-ModHashes $Expected (Get-ModHashes $Folder))
    if ($diff.Count) { throw "Verification failed in $Folder for $($diff -join ', ')" }
}

function Assert-GameClosed {
    if (Get-Process -Name Defilade -ErrorAction SilentlyContinue) {
        throw 'Close Defilade before installing. Use -CheckOnly for a read-only comparison.'
    }
}

$source = Join-Path (Split-Path -Parent $PSScriptRoot) 'bw_fraktion'
$game = (Get-Item -LiteralPath $GameDir).FullName
if (!(Test-Path -LiteralPath (Join-Path $game 'Defilade.exe') -PathType Leaf)) {
    throw "Defilade.exe missing in $game"
}
$mods = Join-Path $game 'mods'
Assert-PlainPath $mods
$target = Join-Path $mods 'bw_fraktion'
$expected = Get-ModHashes $source
$manifest = Get-Content -LiteralPath "$source\mod.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.id -cne 'bw_fraktion' -or $manifest.entry -cne 'main.gd' -or !$expected.ContainsKey('main.gd')) {
    throw 'Unexpected faction manifest or missing entry script.'
}
foreach ($name in $expected.Keys) {
    if ($name -like '*\mod.json' -or [IO.Path]::GetExtension($name) -notin @(
        '.gd', '.gdshader', '.glb', '.dxt1', '.png', '.wav', '.json', '.txt', '.md'
    )) { throw "Unexpected mod file: $name" }
}
$exists = Test-Path -LiteralPath $target
$current = @{}
if ($exists) {
    $current = Get-ModHashes $target
    $installed = Get-Content -LiteralPath "$target\mod.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($installed.id -cne 'bw_fraktion') { throw "Unexpected mod in $target" }
}
$changes = @(Compare-ModHashes $expected $current)
$summary = "bw_fraktion v$($manifest.version), $($expected.Count) files (SHA-256)"
if (!$changes.Count) { Write-Output "Verified $summary"; return }
Write-Output "$($changes.Count) differences in $target"
$changes | Sort-Object | Select-Object -First 15
if ($CheckOnly) { throw 'Installed files differ from the working copy.' }
if (!$PSCmdlet.ShouldProcess($target, 'Install bw_fraktion and keep previous folder outside mods')) { return }
Assert-GameClosed

# Both renames stay on the game volume. Preserve the entire old folder, including extra files.
$backups = Join-Path $game 'Bundeswehr-Backups'
if (!(Test-Path -LiteralPath $backups)) { [void][IO.Directory]::CreateDirectory($backups) }
Assert-PlainPath $backups
$run = Join-Path $backups ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8))
$stage = Join-Path $run 'staged'
$previous = Join-Path $run 'bw_fraktion'
[void][IO.Directory]::CreateDirectory($stage)
foreach ($name in $expected.Keys) {
    $dest = Join-Path $stage $name
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
    [IO.File]::Copy((Join-Path $source $name), $dest)
}
Assert-ModCopy $stage $expected
Assert-ModCopy $source $expected
if ($exists) { Assert-ModCopy $target $current }
Assert-GameClosed
if ($exists) {
    [IO.Directory]::Move($target, $previous)
    Write-Output "Backup: $previous"
}
$activated = $false
try {
    [IO.Directory]::Move($stage, $target)
    $activated = $true
    Assert-ModCopy $target $expected
} catch {
    if ($activated) { [IO.Directory]::Move($target, $stage) }
    if ($exists) { [IO.Directory]::Move($previous, $target) }
    throw
}
Write-Output "Installed and verified $summary"
