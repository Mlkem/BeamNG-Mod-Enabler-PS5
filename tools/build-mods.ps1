# Packs src\ps5dev, src\ps5testcrate and src\ps5repo into standard BeamNG mod zips under prebuilt\.
# Uses .NET ZipArchive so entries are stored with forward slashes (BeamNG requires that;
# PowerShell 5's Compress-Archive writes backslashes and the game cannot read those zips).
param(
  [string]$Root = (Split-Path $PSScriptRoot -Parent)
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

function New-ModZip([string]$srcDir, [string]$zipPath) {
  if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
  $zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
  try {
    foreach ($f in Get-ChildItem $srcDir -Recurse -File) {
      $rel = $f.FullName.Substring($srcDir.Length + 1).Replace('\', '/')
      [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal)
    }
  } finally { $zip.Dispose() }
  "built $zipPath ($((Get-Item $zipPath).Length) bytes)"
}

$out = Join-Path $Root "prebuilt"
New-Item -ItemType Directory -Force -Path $out | Out-Null
New-ModZip (Join-Path $Root "src\ps5dev") (Join-Path $out "ps5dev.zip")
New-ModZip (Join-Path $Root "src\ps5testcrate") (Join-Path $out "ps5testcrate.zip")
New-ModZip (Join-Path $Root "src\ps5repo") (Join-Path $out "ps5repo.zip")
