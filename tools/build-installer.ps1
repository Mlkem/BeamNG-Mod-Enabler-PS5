# Builds the installer ELF (BeamNG-Mod-Enabler-PS5/installer/BeamNGModEnabler.elf)
# from the current overlay/ and prebuilt/ps5repo.zip.
#
# Use clang 18 / lld 18 and an SDK built with it (tools\build-sdk.ps1): the
# firmware 14.x loaders do not run payloads built with newer clang versions.
#   .\tools\build-installer.ps1 -Sdk <SDK target folder> -Llvm <LLVM 18 bin folder>
#
# Run tools\patch-ui.ps1 and tools\build-mods.ps1 first so the files are current.
param(
  [string]$Sdk = "C:\Users\Administrator\Documents\Default Project\ps5-sdk\ps5-payload-sdk-18",
  [string]$Llvm = "",
  [string]$Root = (Split-Path $PSScriptRoot -Parent)
)
$ErrorActionPreference = "Stop"
$inst = Join-Path $Root "installer"
$build = Join-Path $inst "build"
New-Item -ItemType Directory -Force -Path $build | Out-Null

if (-not (Test-Path "$Sdk\target\lib\crt1.o")) { throw "PS5 payload SDK not found at $Sdk" }
if (-not $Llvm) {
  $clang = (Get-Command clang.exe -ErrorAction SilentlyContinue).Source
  if ($clang) { $Llvm = Split-Path $clang }
  else { throw "LLVM not found. Pass -Llvm <folder with clang.exe and ld.lld.exe>" }
}
if (-not (Test-Path (Join-Path $Llvm "clang.exe"))) { throw "clang.exe not in $Llvm" }
if (-not (Test-Path (Join-Path $Llvm "ld.lld.exe"))) { throw "ld.lld.exe not in $Llvm" }
$cv = (& (Join-Path $Llvm "clang.exe") --version | Select-Object -First 1)
if ($cv -notmatch "clang version 18\.") { throw "clang 18 required (firmware 14.x loaders), found: $cv" }
$env:PATH = "$Llvm;$Sdk\win;" + $env:PATH

# 1) collect the files that the installer embeds
$files = @(
  @{ out = "startup.ini";   src = "$Root\overlay\game\startup.ini" },
  @{ out = "main.css";      src = "$Root\overlay\game\ui\entrypoints\main\main.css" },
  @{ out = "modmanager.js"; src = "$Root\overlay\game\ui\modules\modmanager\modmanager.js" },
  @{ out = "rt-modules.js"; src = "$Root\overlay\game\ui\ui-vue\dist\rt-modules.js" },
  @{ out = "ps5repo.zip";   src = "$Root\prebuilt\ps5repo.zip" },
  @{ out = "index.html";    src = "$Root\installer\ui\index.html" }
)
foreach ($f in $files) {
  if (-not (Test-Path $f.src)) { throw "missing $($f.src)" }
  Copy-Item $f.src (Join-Path $build $f.out) -Force
}

# Bundle the local QR encoder and controls for offline use.
$page = Join-Path $build 'index.html'
$html = [IO.File]::ReadAllText($page)
foreach ($asset in 'qrcode.js','options.js','earth.js') {
  $js = [IO.File]::ReadAllText((Join-Path "$inst\ui" $asset))
  $html = $html.Replace(('<script src="' + $asset + '"></script>'), ('<script>' + $js + '</script>'))
}
[IO.File]::WriteAllText($page,$html,[Text.UTF8Encoding]::new($false))

# 2) files.s: one .incbin blob per file
$symbols = @{ "startup.ini" = "f_startup_ini"; "main.css" = "f_main_css"; "modmanager.js" = "f_modmanager"; "rt-modules.js" = "f_rt_modules"; "ps5repo.zip" = "f_ps5repo_zip"; "index.html" = "f_index_html" }
$asm = New-Object System.Text.StringBuilder
[void]$asm.AppendLine(".section .rodata`n.align 16")
foreach ($f in $files) {
  $sym = $symbols[$f.out]
  [void]$asm.AppendLine(".global $sym, ${sym}_end")
  [void]$asm.AppendLine("${sym}:")
  [void]$asm.AppendLine(".incbin `"build/$($f.out)`"")
  [void]$asm.AppendLine("${sym}_end:`n.align 16")
}
[System.IO.File]::WriteAllText("$inst\files.s", $asm.ToString().Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding($false)))

# 3) compile + link. Same flags as the SDK's bin/prospero-clang and
#    bin/prospero-lld scripts (the Windows prospero-clang.cmd breaks on paths
#    with spaces). The linker script is passed explicitly.
$env:PATH = "$Llvm;" + $env:PATH
$lib = "$Sdk\target\lib"
$crt = "$lib\crt1.o"
if (-not (Test-Path $crt)) { throw "SDK is incomplete: $crt missing" }
$elf = "$inst\BeamNGModEnabler.elf"
$objs = @("$build\main.o", "$build\files.o")
$common = @(
  "--start-no-unused-arguments",
  "-target", "x86_64-sie-ps5",
  "-isysroot", $Sdk,
  "-isystem", "$Sdk\target\include",
  "-fno-stack-protector", "-fno-plt", "-femulated-tls",
  "--end-no-unused-arguments"
)
Remove-Item -Path ($objs + $elf) -Force -ErrorAction SilentlyContinue
& clang.exe @common -Wall -O2 -c "$inst\main.c" -o $objs[0]
if ($LASTEXITCODE) { throw "Installer compilation failed" }
# Resolve .incbin relative to installer/ without embedding the build machine's paths.
Push-Location -LiteralPath $inst
try {
  & clang.exe @common -c "files.s" -o $objs[1]
  if ($LASTEXITCODE) { throw "Installer assembly failed" }
} finally {
  Pop-Location
}
& ld.lld.exe -m elf_x86_64 -pie -T "$Sdk\ldscripts\elf_x86_64.x" --eh-frame-hdr `
    -z max-page-size=0x4000 -mllvm -emulated-tls --hash-style=gnu `
    -L $lib -L "$Sdk\target\user\homebrew\lib" `
    -o $elf -lc -lkernel_web @objs $crt -lSceLibcInternal -lSceNet -lSceHttp -lSceSsl -lSceSystemService -lSceUserService
if ($LASTEXITCODE -or -not (Test-Path $elf)) { throw "Installer link failed" }
"built $elf ($([math]::Round((Get-Item $elf).Length / 1MB, 1)) MB)"
