# Copies the PS5 BeamNG mod-enabler files to the console.
#
# Requirements: any FTP server payload running on the console that exposes the
# homebrew data partition as /data (most PS5 jailbreak file-transfer payloads do;
# adjust -Port to whatever yours listens on). Alternatively copy the files by hand
# with the PS5Upload app / your file manager - see README "Install".
#
# What it does:
#   overlay\game\**                           -> /data/homebrew/backports/PPSA30451/game/**   (whole overlay tree)
#   prebuilt\*.zip                              -> /data/beamng/user/current/mods/            (only if that folder already exists)
#
# NOTE: written for a generic FTP payload and not yet exercised end to end -
# the console used during development was driven through the PS5Upload app
# instead. Please report if something does not work.
param(
  [Parameter(Mandatory = $true)][string]$FtpHost,
  [int]$Port = 2121,
  [string]$Username = "anonymous",
  [string]$Password = "anonymous",
  [string]$TitleId = "PPSA30451",
  [string]$Root = (Split-Path $PSScriptRoot -Parent)
)
$ErrorActionPreference = "Stop"

function Invoke-Ftp([string]$method, [string]$path) {
  $req = [System.Net.FtpWebRequest]::Create("ftp://${FtpHost}:${Port}$path")
  $req.Method = $method
  $req.Credentials = New-Object System.Net.NetworkCredential($Username, $Password)
  $req.UsePassive = $true
  $req.Timeout = 15000
  return $req.GetResponse()
}
function Ensure-FtpDir([string]$path) {
  try { $r = Invoke-Ftp "ListDirectory" ($path.TrimEnd('/') + "/"); $r.Close(); return } catch {}
  $parent = $path.TrimEnd('/'); $parent = $parent.Substring(0, $parent.LastIndexOf('/'))
  if ($parent) { Ensure-FtpDir $parent }
  try { $r = Invoke-Ftp "MakeDirectory" $path.TrimEnd('/'); $r.Close(); "mkdir $path" } catch { Write-Warning "could not create $path : $($_.Exception.Message)" }
}
function Send-FtpFile([string]$local, [string]$remote) {
  Ensure-FtpDir ($remote.Substring(0, $remote.LastIndexOf('/')))
  $req = [System.Net.FtpWebRequest]::Create("ftp://${FtpHost}:${Port}$remote")
  $req.Method = [System.Net.WebRequestMethods+Ftp]::UploadFile
  $req.Credentials = New-Object System.Net.NetworkCredential($Username, $Password)
  $req.UsePassive = $true
  $bytes = [System.IO.File]::ReadAllBytes($local)
  $s = $req.GetRequestStream(); $s.Write($bytes, 0, $bytes.Length); $s.Close()
  $r = $req.GetResponse(); $r.Close()
  "uploaded $remote ($($bytes.Length) bytes)"
}

$bp = "/data/homebrew/backports/$TitleId/game"
$ov = Join-Path $Root "overlay\game"
if (-not (Test-Path (Join-Path $ov "startup.ini"))) { throw "overlay\game\startup.ini not found - run from the repository root" }
foreach ($f in Get-ChildItem $ov -Recurse -File) {
  $rel = $f.FullName.Substring($ov.Length + 1).Replace('\', '/')
  if ($f.Length -gt 5MB) { Write-Host "uploading $rel ($([math]::Round($f.Length / 1MB, 1)) MB), this takes a moment" }
  Send-FtpFile $f.FullName "$bp/$rel"
}
"overlay deployed. Only the files above are added next to the game; nothing in the original game data is modified."

$mods = "/data/beamng/user/current/mods"
try { $r = Invoke-Ftp "ListDirectory" "$mods/"; $r.Close()
  foreach ($z in Get-ChildItem (Join-Path $Root "prebuilt") -Filter *.zip) {
    $local = Join-Path $Root ("prebuilt\" + $z.Name)
    $req = [System.Net.FtpWebRequest]::Create("ftp://${FtpHost}:${Port}$mods/$($z.Name)")
    $req.Method = [System.Net.WebRequestMethods+Ftp]::UploadFile
    $req.Credentials = New-Object System.Net.NetworkCredential($Username, $Password)
    $req.UsePassive = $true
    $bytes = [System.IO.File]::ReadAllBytes($local)
    $s = $req.GetRequestStream(); $s.Write($bytes, 0, $bytes.Length); $s.Close(); $r = $req.GetResponse(); $r.Close()
    "uploaded $mods/$($z.Name)"
  }
} catch { "mods folder $mods not there yet - launch the game once with the startup.ini overlay, then drop mod zips in it." }
