<#
.SYNOPSIS
  On a CI runner: install a Sanduhr packed under the old title, update it to one packed under a new title, and
  report what happens to the shortcuts and the uninstall entry.

.DESCRIPTION
  Velopack's pack title is the name on the Start menu shortcut, the desktop shortcut, the uninstall entry and the
  notifications. Changing it (the 4.x title to the short name) must not leave a person who installed from GitHub
  with two shortcuts, or one that points nowhere. This runs both ways an existing install meets the new title:

    A. The update the app applies itself: Update.exe apply --package <new full nupkg>, the step UpdateManager runs
       for a downloaded update.
    B. The new Setup.exe run over the old install (INSTALL.md: "run the newer Setup.exe over the existing install").

  After each, and after the final uninstall, it lists every Sanduhr shortcut on the Start menu and the desktop and
  the uninstall entry's name. It fails when a shortcut points at nothing, when there is more than one Start menu
  shortcut, or when an uninstall leaves a shortcut behind. A shortcut that keeps the old name is reported as a
  warning, not a failure: that is the answer the check exists to give.

  CI RUNNERS ONLY, and enforced. It installs, updates and uninstalls Sanduhr and stops running copies. Before it
  stops, installs or writes anything it refuses unless GITHUB_ACTIONS is 'true', then refuses again if a Velopack
  install is already present.

.EXAMPLE
  pwsh windows-dotnet/scripts/check-title-rename.ps1 -OldSetup dist/title-old/626Labs.Sanduhr-win-Setup.exe -NewSetup dist/title-new/626Labs.Sanduhr-win-Setup.exe -NewPackage dist/title-new/626Labs.Sanduhr-0.9.1-full.nupkg -OldTitle '<the 4.x title>' -NewTitle 'Sanduhr'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OldSetup,
    [Parameter(Mandatory)][string]$NewSetup,
    [Parameter(Mandatory)][string]$NewPackage,
    [Parameter(Mandatory)][string]$OldTitle,
    [Parameter(Mandatory)][string]$NewTitle
)

$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') {
    throw 'This script installs, updates and uninstalls Sanduhr. It runs on CI runners only (GITHUB_ACTIONS is not true here); nothing was stopped, installed or changed.'
}
$OldSetup = (Resolve-Path -LiteralPath $OldSetup).Path
$NewSetup = (Resolve-Path -LiteralPath $NewSetup).Path
$NewPackage = (Resolve-Path -LiteralPath $NewPackage).Path

$installRoot = Join-Path $env:LOCALAPPDATA '626Labs.Sanduhr'
$exe = Join-Path $installRoot 'current\Sanduhr.exe'
$updateExe = Join-Path $installRoot 'Update.exe'
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\626Labs.Sanduhr'
$shortcutRoots = @(
    [Environment]::GetFolderPath('Programs'),          # this user's Start menu programs
    [Environment]::GetFolderPath('CommonPrograms'),    # every user's
    [Environment]::GetFolderPath('Desktop'),
    [Environment]::GetFolderPath('CommonDesktopDirectory')
) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
$shell = New-Object -ComObject WScript.Shell
$failures = [System.Collections.Generic.List[string]]::new()

function Stop-Sanduhr {
    foreach ($proc in @(Get-Process -Name Sanduhr -ErrorAction SilentlyContinue)) { & taskkill.exe /PID $proc.Id /T /F | Out-Null }
    [System.Threading.Thread]::Sleep(2000)
}

function Wait-ForExit {
    param($Process, [int]$Seconds, [string]$What)
    $null = $Process.Handle   # hold the handle, or ExitCode is empty once the process has gone
    if (-not $Process.WaitForExit($Seconds * 1000)) {
        & taskkill.exe /PID $Process.Id /T /F | Out-Null
        throw "$What did not finish in $Seconds seconds."
    }
    if ($Process.ExitCode -ne 0) { throw "$What exited with code $($Process.ExitCode)." }
}

function Install-Setup {
    param([string]$Setup, [string]$What)
    Write-Output "[title] $What"
    Wait-ForExit (Start-Process -FilePath $Setup -ArgumentList '--silent' -PassThru) 300 $What
    $deadline = (Get-Date).AddSeconds(60)
    while (-not (Test-Path -LiteralPath $exe) -and ((Get-Date) -lt $deadline)) { [System.Threading.Thread]::Sleep(1000) }
    if (-not (Test-Path -LiteralPath $exe)) { throw "No $exe after: $What." }
    # Setup may start the app when it finishes. Let it settle, then stop it.
    [System.Threading.Thread]::Sleep(8000)
    Stop-Sanduhr
}

function Get-InstalledVersion {
    [xml]$record = Get-Content -LiteralPath (Join-Path $installRoot 'current\sq.version') -Raw
    return [string]$record.package.metadata.version
}

# Every .lnk on the Start menu or desktop that names Sanduhr or points into the install folder.
function Get-SanduhrShortcuts {
    foreach ($root in $shortcutRoots) {
        foreach ($lnk in @(Get-ChildItem -LiteralPath $root -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue)) {
            $target = $shell.CreateShortcut($lnk.FullName).TargetPath
            $inside = $target -and $target.StartsWith($installRoot, [StringComparison]::OrdinalIgnoreCase)
            if ($inside -or $lnk.BaseName -like '*Sanduhr*') {
                [pscustomobject]@{
                    Name     = $lnk.BaseName
                    Path     = $lnk.FullName
                    Target   = $target
                    Resolves = [bool]($target -and (Test-Path -LiteralPath $target))
                    StartMenu = -not ($lnk.FullName.StartsWith([Environment]::GetFolderPath('Desktop'), [StringComparison]::OrdinalIgnoreCase) -or
                                      $lnk.FullName.StartsWith([Environment]::GetFolderPath('CommonDesktopDirectory'), [StringComparison]::OrdinalIgnoreCase))
                }
            }
        }
    }
}

function Get-UninstallName {
    if (-not (Test-Path -LiteralPath $uninstallKey)) { return $null }
    return [string](Get-ItemProperty -LiteralPath $uninstallKey).DisplayName
}

function Show-State {
    param([string]$When, [switch]$Installed)
    $links = @(Get-SanduhrShortcuts)
    $name = Get-UninstallName
    Write-Host "[title] --- $When ---"
    if ($Installed) { Write-Host "[title] installed version: $(Get-InstalledVersion)" }
    Write-Host "[title] uninstall entry: $(if ($null -ne $name) { "'$name'" } else { 'none' })"
    if ($links.Count -eq 0) { Write-Host '[title] shortcuts: none' }
    foreach ($l in $links) {
        $where = if ($l.StartMenu) { 'Start menu' } else { 'desktop' }
        Write-Host "[title] shortcut ($where): '$($l.Name)' -> $($l.Target) $(if ($l.Resolves) { '(resolves)' } else { '(POINTS AT NOTHING)' })"
    }
    return [pscustomobject]@{ Links = $links; UninstallName = $name }
}

function Assert-Updated {
    param($State, [string]$Path)
    foreach ($l in $State.Links | Where-Object { -not $_.Resolves }) { $failures.Add("$Path`: shortcut '$($l.Name)' at $($l.Path) points at nothing ($($l.Target)).") }
    $start = @($State.Links | Where-Object StartMenu)
    if ($start.Count -gt 1) { $failures.Add("$Path`: $($start.Count) Start menu shortcuts: $(($start | ForEach-Object Name) -join ', ').") }
    if ($start.Count -eq 0) { $failures.Add("$Path`: no Start menu shortcut after the update.") }
    $old = @($State.Links | Where-Object { $_.Name -eq $OldTitle })
    if ($old.Count -gt 0) { Write-Output "::warning::$Path`: a shortcut still carries the old title '$OldTitle'." }
    if ($State.UninstallName -ne $NewTitle) { Write-Output "::warning::$Path`: the uninstall entry reads '$($State.UninstallName)', not '$NewTitle'." }
    Write-Output "[title] $Path`: renamed shortcut: $(if (@($State.Links | Where-Object { $_.Name -eq $NewTitle }).Count) { 'yes' } else { 'no' }); old-title shortcut left: $(if ($old.Count) { 'yes' } else { 'no' })"
}

function Uninstall-Sanduhr {
    param([string]$Path)
    Stop-Sanduhr
    Wait-ForExit (Start-Process -FilePath $updateExe -ArgumentList 'uninstall', '--silent' -PassThru) 300 "$Path uninstall"
    [System.Threading.Thread]::Sleep(5000)
    $state = Show-State "$Path, after uninstall"
    foreach ($l in $state.Links) { $failures.Add("$Path`: uninstall left shortcut '$($l.Name)' at $($l.Path).") }
    if ($null -ne $state.UninstallName) { $failures.Add("$Path`: uninstall left the entry '$($state.UninstallName)'.") }
    if (Test-Path -LiteralPath $exe) { $failures.Add("$Path`: uninstall left $exe.") }
}

if (Test-Path -LiteralPath $installRoot) { throw "Sanduhr is already installed at $installRoot. This check is for a clean runner." }
Stop-Sanduhr

# The test builds are below every shipped version and the real feed offers newer ones: switch the daily update check
# off before anything starts, so no real release is downloaded and applied in the middle of the check.
$settingsDir = Join-Path $env:APPDATA 'Sanduhr'
New-Item -ItemType Directory -Path $settingsDir -Force | Out-Null
Set-Content -LiteralPath (Join-Path $settingsDir 'settings.json') -Value '{ "update_check": false }' -Encoding utf8

# A. The old title, then the update the app applies itself.
Install-Setup $OldSetup "A: installing under '$OldTitle'"
$null = Show-State "A, installed under '$OldTitle'" -Installed
$before = Get-InstalledVersion
Write-Output "[title] A: Update.exe apply --package $([System.IO.Path]::GetFileName($NewPackage))"
Wait-ForExit (Start-Process -FilePath $updateExe -ArgumentList 'apply', '--silent', '--norestart', '--package', "`"$NewPackage`"" -PassThru) 300 'A: Update.exe apply'
[System.Threading.Thread]::Sleep(5000)
Stop-Sanduhr
$state = Show-State "A, after the update to '$NewTitle'" -Installed
if ((Get-InstalledVersion) -eq $before) { $failures.Add("A: the update did not apply (still $before).") }
Assert-Updated $state 'A'
Uninstall-Sanduhr 'A'

# B. The old title again, then the new Setup over it.
Install-Setup $OldSetup "B: installing under '$OldTitle'"
$null = Show-State "B, installed under '$OldTitle'" -Installed
Install-Setup $NewSetup "B: the '$NewTitle' Setup over it"
$state = Show-State "B, after the '$NewTitle' Setup" -Installed
Assert-Updated $state 'B'
Uninstall-Sanduhr 'B'

if ($failures.Count) {
    foreach ($f in $failures) { Write-Output "::error::$f" }
    throw "$($failures.Count) problem(s) with the title change. See above."
}
Write-Output "[title] OK: no duplicate or broken shortcut on either path, and uninstall cleaned up."
