$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$tocPath = Join-Path $projectRoot 'LootTally.toc'
$versionLine = Get-Content -LiteralPath $tocPath | Where-Object { $_ -match '^## Version: ([0-9]+\.[0-9]+\.[0-9]+)$' }
if (@($versionLine).Count -ne 1) { throw 'Expected one semantic version in LootTally.toc.' }
$version = $versionLine.Substring('## Version: '.Length)
$files = @('LootTally.toc', 'Core.lua', 'Overlay.lua', 'Settings.lua', 'LootTally.lua', 'README.txt')
foreach ($license in @('LICENSE', 'LICENSE.txt', 'LICENSE.md')) {
    if (Test-Path -LiteralPath (Join-Path $projectRoot $license)) { $files += $license }
}
foreach ($name in $files) {
    if (-not (Test-Path -LiteralPath (Join-Path $projectRoot $name) -PathType Leaf)) {
        throw "Missing package file: $name"
    }
}
$outputDirectory = Join-Path $projectRoot 'dist'
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
$outputPath = Join-Path $outputDirectory "LootTally-$version.zip"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$stream = [System.IO.File]::Open($outputPath, [System.IO.FileMode]::Create)
try {
    $archive = [System.IO.Compression.ZipArchive]::new($stream, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($name in $files) {
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $archive, (Join-Path $projectRoot $name), "LootTally/$name") | Out-Null
        }
    } finally { $archive.Dispose() }
} finally { $stream.Dispose() }
Write-Output "Built $outputPath"
