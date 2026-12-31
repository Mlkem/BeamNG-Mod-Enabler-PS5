# Packs src\ps5dev, src\ps5testcrate and src\ps5repo into standard BeamNG mod zips under prebuilt\.
# Uses .NET ZipArchive so entries are stored with forward slashes (BeamNG requires that;
# PowerShell 5's Compress-Archive writes backslashes and the game cannot read those zips).
# ps5repo.zip gets the full mod list (index\repo-index.json) in place of the small
# test index in the sources, so the Repository lists mods before any download.
param(
  [string]$Root = (Split-Path $PSScriptRoot -Parent)
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

function New-ModZip([string]$srcDir, [string]$zipPath, [string]$indexOverride) {
  $stage = $null
  if ($indexOverride) {
    $stage = Join-Path ([System.IO.Path]::GetTempPath()) ("ps5repo-" + [guid]::NewGuid().ToString("N"))
    Copy-Item $srcDir $stage -Recurse
    Copy-Item $indexOverride (Join-Path $stage "ps5repo\index.json") -Force
    $srcDir = $stage
  }
  if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
  try {
    $zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
      foreach ($f in Get-ChildItem $srcDir -Recurse -File) {
        $rel = $f.FullName.Substring($srcDir.Length + 1).Replace('\', '/')
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal)
      }
    } finally { $zip.Dispose() }
  } finally {
    if ($stage) { Remove-Item $stage -Recurse -Force }
  }
  "built $zipPath ($((Get-Item $zipPath).Length) bytes)"
}

$out = Join-Path $Root "prebuilt"
New-Item -ItemType Directory -Force -Path $out | Out-Null
New-ModZip (Join-Path $Root "src\ps5dev") (Join-Path $out "ps5dev.zip")
New-ModZip (Join-Path $Root "src\ps5testcrate") (Join-Path $out "ps5testcrate.zip")
$fullIndex = Join-Path $Root "index\repo-index.json"
if (-not (Test-Path $fullIndex)) { $fullIndex = $null }
New-ModZip (Join-Path $Root "src\ps5repo") (Join-Path $out "ps5repo.zip") $fullIndex
