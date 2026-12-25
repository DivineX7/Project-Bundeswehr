<#
.SYNOPSIS
Install Project Bundeswehr, migrate the previous folder and verify every file.
.EXAMPLE
.\tools\install-faction.ps1 -CheckOnly
.EXAMPLE
.\tools\install-faction.ps1 -GameDir 'D:\SteamLibrary\steamapps\common\Defilade'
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

$modId = 'project_bundeswehr'
$legacyId = 'bw_fraktion'
$source = Join-Path (Split-Path -Parent $PSScriptRoot) $modId
$game = (Get-Item -LiteralPath $GameDir).FullName
Assert-PlainPath $game
if (!(Test-Path -LiteralPath (Join-Path $game 'Defilade.exe') -PathType Leaf)) {
    throw "Defilade.exe missing in $game"
}
$mods = Join-Path $game 'mods'
Assert-PlainPath $mods
$target = Join-Path $mods $modId
$expected = Get-ModHashes $source
$manifest = Get-Content -LiteralPath "$source\mod.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.id -cne $modId -or $manifest.entry -cne 'main.gd' -or !$expected.ContainsKey('main.gd')) {
    throw 'Unexpected faction manifest or missing entry script.'
}
foreach ($name in $expected.Keys) {
    if ($name -like '*\mod.json' -or [IO.Path]::GetExtension($name) -notin @(
        '.gd', '.gdshader', '.glb', '.dxt1', '.png', '.wav', '.json', '.txt', '.md'
    )) { throw "Unexpected mod file: $name" }
}
# Compare against the new folder when both exist, but preserve both before switching.
$existing = @{}
$current = @{}
foreach ($id in @($legacyId, $modId)) {
    $folder = Join-Path $mods $id
    if (!(Test-Path -LiteralPath $folder)) { continue }
    $current = Get-ModHashes $folder
    $installed = Get-Content -LiteralPath "$folder\mod.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($installed.id -cne $id) { throw "Unexpected mod in $folder" }
    $existing[$id] = $current
}
$changes = @(Compare-ModHashes $expected $current)
$summary = "$modId v$($manifest.version), $($expected.Count) files (SHA-256)"
if ($existing.ContainsKey($legacyId)) {
    Write-Output "Migration required: back up $legacyId outside mods and install $modId."
} elseif (!$changes.Count) {
    Write-Output "Verified $summary"
    return
}
Write-Output "$($changes.Count) file differences for $target"
$changes | Sort-Object | Select-Object -First 15
if ($CheckOnly) { throw 'The installed folder or files differ from the working copy.' }
if (!$PSCmdlet.ShouldProcess($target, 'Install Project Bundeswehr and keep previous folders outside mods')) { return }
Assert-GameClosed

# Keep every move on the game volume. Back up entire folders, including extra files.
$backups = Join-Path $game 'Bundeswehr-Backups'
if (!(Test-Path -LiteralPath $backups)) { [void][IO.Directory]::CreateDirectory($backups) }
Assert-PlainPath $backups
$run = Join-Path $backups ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8))
$stage = Join-Path $run 'staged'
if (Test-Path -LiteralPath $run) { throw "Backup directory already exists: $run" }
[void][IO.Directory]::CreateDirectory($stage)
foreach ($name in $expected.Keys) {
    $dest = Join-Path $stage $name
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
    [IO.File]::Copy((Join-Path $source $name), $dest)
}
Assert-ModCopy $stage $expected
Assert-ModCopy $source $expected
foreach ($id in $existing.Keys) { Assert-ModCopy (Join-Path $mods $id) $existing[$id] }
Assert-GameClosed
$moved = @()
$activated = $false
try {
    foreach ($id in $existing.Keys) {
        $previous = Join-Path $run $id
        [IO.Directory]::Move((Join-Path $mods $id), $previous)
        $moved += $id
        Write-Output "Backup: $previous"
    }
    [IO.Directory]::Move($stage, $target)
    $activated = $true
    Assert-ModCopy $target $expected
} catch {
    if ($activated) { [IO.Directory]::Move($target, $stage) }
    foreach ($id in $moved) {
        [IO.Directory]::Move((Join-Path $run $id), (Join-Path $mods $id))
    }
    throw
}
Write-Output "Installed and verified $summary"
if ($existing.ContainsKey($legacyId)) {
    Write-Output 'Check Project Bundeswehr in F9. DefiladeSE tracks the new mod ID separately.'
}
