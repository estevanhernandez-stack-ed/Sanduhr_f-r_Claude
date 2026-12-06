# Sanduhr -- build a Velopack Setup.exe + delta package for GitHub Releases.
#
# Produces a self-contained, no-runtime-install installer users download from the Releases page.
# Without a code-sign cert, SmartScreen warns ("More info -> Run anyway") on first install --
# that's the trade for the free GitHub channel. The Store MSIX (build-msix.ps1) is the signed path.
#
# One run builds one architecture; a release runs it twice, x64 first, into the same folder.
#
# Output (under windows-dotnet/dist/release/), x64:
#   - 626Labs.Sanduhr-win-Setup.exe              installer users download
#   - 626Labs.Sanduhr-<v>-full.nupkg             full package (auto-updater consumes this)
#   - 626Labs.Sanduhr-<v>-delta.nupkg            delta vs prior release (release #2+)
#   - 626Labs.Sanduhr-win-Portable.zip           no-install portable flavor
#   - releases.win.json                          the feed every x64 install reads
# and arm64, each name carrying its channel:
#   - 626Labs.Sanduhr-win-arm64-Setup.exe
#   - 626Labs.Sanduhr-<v>-win-arm64-full.nupkg
#   - 626Labs.Sanduhr-win-arm64-Portable.zip
#   - releases.win-arm64.json                    the feed every arm64 install reads
#
# THE X64 PACK COMMAND MUST NOT CHANGE. x64 passes no channel, which leaves it on Velopack's default
# ("win"). Every x64 install in the wild reads releases.win.json; packing x64 with any other channel
# orphans all of them. arm64 packs with its own channel, win-arm64, and an install follows the channel
# it was packaged with, so the app's UpdateChecker names none. ReleaseScriptPinsTests pins both.
#
# Run from repo root (Sanduhr/):
#   pwsh windows-dotnet/scripts/build-velopack-release.ps1 -Version 5.0.0.0
#   pwsh windows-dotnet/scripts/build-velopack-release.ps1 -Version 5.0.0.0 -Runtime win-arm64
#
# Requires:
#   - .NET 10 SDK
#   - vpk  (install: dotnet tool install -g vpk)
#   - Square44x44Logo.targetsize-{16,24,32,48,256}.png under src/Sanduhr.App/Package/Logos/
#     (run scripts/generate-store-assets.ps1 first if missing).
#
# Upload flow (manual): see docs/release-runbook.md -- the GitHub release MUST carry EVERY file
# from dist/release/, not just Setup.exe (the auto-updater needs releases.win.json + *-full.nupkg).

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+\.\d+\.\d+(\.0)?$')]
    [string]$Version,

    [string]$Configuration = 'Release',
    [ValidateSet('win-x64', 'win-arm64')]
    [string]$Runtime = 'win-x64',
    [string]$ReleaseNotes,
    [switch]$SkipPublish,
    [switch]$SkipIco,
    # Keep this architecture's files in dist/release/ (prior nupkgs from `vpk download github`) so vpk can delta.
    # The other architecture's files are never touched either way.
    [switch]$NoClean,
    # Tests: where the packages land. Defaults to windows-dotnet/dist/release.
    [string]$ReleaseDir,
    # Tests: run the clean step alone and exit.
    [switch]$CleanOnly,
    # The name on the Start menu shortcut, the uninstall entry and the notifications. Releases pass none and keep the
    # default, the short name since 5.0; check-title-rename.ps1 showed an update renames an existing install's shortcuts
    # and uninstall entry cleanly, and its CI job packs the 4.x title to keep showing it.
    [string]$PackTitle = 'Sanduhr'
)

$ErrorActionPreference = 'Stop'
# -CleanOnly is for tests. Without -ReleaseDir it would clean the real dist\release and exit.
if ($CleanOnly -and -not $ReleaseDir) { throw '-CleanOnly needs -ReleaseDir (a test folder). Nothing was cleaned.' }

# vpk --packVersion wants 3-part SemVer2; the assembly + tag use the 4-part .NET version. Strip
# the 4th segment for vpk only.
$packVersion = ($Version -split '\.')[0..2] -join '.'

$repoRoot   = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$appProject = Join-Path $repoRoot 'windows-dotnet\src\Sanduhr.App\Sanduhr.App.csproj'
$arch = $Runtime -replace '^win-', ''
# x64 keeps dist\publish-velopack; arm64 gets its own folder so one build cannot overwrite the other.
if ($arch -eq 'x64') { $publishDir = Join-Path $repoRoot 'windows-dotnet\dist\publish-velopack' }
else { $publishDir = Join-Path $repoRoot "windows-dotnet\dist\publish-velopack-$arch" }
# Resolved against PowerShell's location, not the .NET current directory, which a relative path would otherwise use.
if ($ReleaseDir) { $releaseDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReleaseDir) }
else { $releaseDir = Join-Path $repoRoot 'windows-dotnet\dist\release' }

# Both architectures pack into one folder, and each build must leave the other's files alone. A file belongs
# to arm64 when its name contains 'win-arm64'; every other file belongs to x64.
function Clear-ChannelFiles {
    param([string]$Dir, [string]$ForRuntime)
    if (-not (Test-Path -LiteralPath $Dir)) { return }
    # Any file without 'win-arm64' in its name counts as x64, and subfolders are left alone (-File, no -Recurse).
    foreach ($f in @(Get-ChildItem -LiteralPath $Dir -File)) {
        $isArm = $f.Name -like '*win-arm64*'
        if (($ForRuntime -eq 'win-arm64' -and $isArm) -or ($ForRuntime -ne 'win-arm64' -and -not $isArm)) {
            Remove-Item -LiteralPath $f.FullName -Force
        }
    }
}
if ($CleanOnly) {
    Clear-ChannelFiles -Dir $releaseDir -ForRuntime $Runtime
    exit 0
}
$logosDir   = Join-Path $repoRoot 'windows-dotnet\src\Sanduhr.App\Package\Logos'
$icoOutPath = Join-Path $logosDir 'AppIcon.ico'

Write-Host "[velopack] Sanduhr v$Version ($Runtime, $Configuration) -- packVersion=$packVersion" -ForegroundColor Cyan

# ----- 1. Pre-flight ----------------------------------------------------------
if (-not (Get-Command vpk -ErrorAction SilentlyContinue))    { throw "vpk not found. Install: dotnet tool install -g vpk" }
if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) { throw "dotnet SDK not found on PATH." }
if (-not (Test-Path $appProject)) { throw "Project not found: $appProject" }

# ----- 2. AppIcon.ico (multi-size, PNG-encoded) from the targetsize PNGs -------
if (-not $SkipIco) {
    $sizes = @(16, 24, 32, 48, 256)
    $sources = $sizes | ForEach-Object { Join-Path $logosDir "Square44x44Logo.targetsize-$_.png" }
    foreach ($s in $sources) {
        if (-not (Test-Path $s)) { throw "Missing icon source: $s. Run scripts/generate-store-assets.ps1 first." }
    }
    $stream = [System.IO.File]::Open($icoOutPath, [System.IO.FileMode]::Create)
    try {
        $bw = New-Object System.IO.BinaryWriter($stream)
        $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$sizes.Count)   # ICONDIR
        $pngBytes = @($sources | ForEach-Object { ,([System.IO.File]::ReadAllBytes($_)) })
        $offset = 6 + (16 * $sizes.Count)
        for ($i = 0; $i -lt $sizes.Count; $i++) {
            $sz = $sizes[$i]; $b = $pngBytes[$i]
            $bw.Write([byte]($sz -band 0xFF)); $bw.Write([byte]($sz -band 0xFF))       # W, H (256->0)
            $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([uint16]1); $bw.Write([uint16]32)
            $bw.Write([uint32]$b.Length); $bw.Write([uint32]$offset); $offset += $b.Length
        }
        for ($i = 0; $i -lt $sizes.Count; $i++) { $bw.Write($pngBytes[$i]) }
        $bw.Flush()
    } finally { $stream.Dispose() }
    Write-Host "[ico] Wrote $icoOutPath ($($sizes -join ',') px)" -ForegroundColor Cyan
}

# ----- 3. dotnet publish (self-contained; single-file OFF so Velopack can delta per-file) ------
if (-not $SkipPublish) {
    if (Test-Path $publishDir) { Remove-Item -Recurse -Force $publishDir }
    # Restore as its own process first, then publish without one, so what the publish reads is exactly this restore.
    # RuntimeIdentifier (singular) on purpose, NOT `-r`: `dotnet restore -r` sets RuntimeIdentifiers (plural), and
    # Sanduhr.Mcp.csproj only turns trimming on when RuntimeIdentifier is set, so `-r` restores the server without the
    # ILLink package. Its trim step is then the SDK's empty stub and it ships untrimmed (74 MB, 4.7.0; the App csproj's
    # 30 MB gate fails that).
    Write-Host "[restore] dotnet restore ($Runtime)..." -ForegroundColor Cyan
    & dotnet restore $appProject /p:RuntimeIdentifier=$Runtime /p:SelfContained=true
    if ($LASTEXITCODE -ne 0) { throw "dotnet restore failed (exit $LASTEXITCODE)" }
    Write-Host "[publish] dotnet publish ($Runtime, self-contained)..." -ForegroundColor Cyan
    & dotnet publish $appProject `
        --no-restore `
        -c $Configuration `
        -r $Runtime `
        --self-contained true `
        -o $publishDir `
        /p:Version=$Version `
        /p:PublishSingleFile=false `
        /p:DebugType=embedded
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed (exit $LASTEXITCODE)" }
}
# AssemblyName is 'Sanduhr', so the published exe is Sanduhr.exe (matches --mainExe + the manifest).
if (-not (Test-Path (Join-Path $publishDir 'Sanduhr.exe'))) {
    throw "Publish output missing Sanduhr.exe at $publishDir. Re-run without -SkipPublish."
}

# Architecture gate: no file for the other processor, and the app and the server are this one's. It runs
# with -SkipPublish too, so a stale folder of the wrong architecture cannot be packed.
& (Join-Path $PSScriptRoot 'check-architecture.ps1') -Dir $publishDir -Runtime $Runtime
if ($LASTEXITCODE -ne 0) { throw "Architecture gate failed for $publishDir." }

# ----- 4. vpk pack ------------------------------------------------------------
if (-not $NoClean) { Clear-ChannelFiles -Dir $releaseDir -ForRuntime $Runtime }
New-Item -ItemType Directory -Path $releaseDir -Force | Out-Null

# packId MUST NOT be 'Sanduhr': Velopack installs to %LOCALAPPDATA%\{packId}, and
# %LOCALAPPDATA%\Sanduhr is the app's DATA directory (the usage vault lives there).
# Velopack's installer renames a pre-existing install dir for rollback and deletes it
# on success — verified 2026-07-13: an install over existing data DESTROYS the vault.
# '626Labs.Sanduhr' keeps the install tree permanently disjoint from the data tree.
# Frozen once the first real install exists — changing it orphans updaters.
$vpkArgs = @(
    'pack'
    '--packId',      '626Labs.Sanduhr'
    '--packVersion', $packVersion
    '--packDir',     $publishDir
    '--mainExe',     'Sanduhr.exe'
    '--packTitle',   $PackTitle
    '--packAuthors', '626 Labs'
    '--icon',        $icoOutPath
    '--outputDir',   $releaseDir
    '--delta',       'BestSpeed'
)
# arm64 only. x64 names neither, on purpose: see the header.
if ($Runtime -eq 'win-arm64') { $vpkArgs += @('--runtime', 'win-arm64', '--channel', 'win-arm64') }
if ($ReleaseNotes -and (Test-Path $ReleaseNotes)) { $vpkArgs += @('--releaseNotes', (Resolve-Path $ReleaseNotes).Path) }

Write-Host "[vpk] vpk $($vpkArgs -join ' ')" -ForegroundColor Cyan
& vpk @vpkArgs
if ($LASTEXITCODE -ne 0) { throw "vpk pack failed (exit $LASTEXITCODE)" }

# ----- 5. Summary -------------------------------------------------------------
Write-Host ""
Write-Host "Built v$Version -> $releaseDir" -ForegroundColor Green
Get-ChildItem $releaseDir -File | Sort-Object Name | ForEach-Object {
    Write-Host ("  {0,-46} {1,8} MB" -f $_.Name, [math]::Round($_.Length / 1MB, 1))
}
Write-Host ""
if ($Runtime -eq 'win-arm64') { $feed = 'releases.win-arm64.json' } else { $feed = 'releases.win.json' }
Write-Host "Next: build the other architecture into the same folder, then upload EVERY file from dist/release/." -ForegroundColor Yellow
Write-Host "      ($feed + this architecture's *-full.nupkg are what its installs read to update.)" -ForegroundColor Yellow
