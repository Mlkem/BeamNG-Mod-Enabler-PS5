# Builds the parts of the PS5 payload SDK that end up inside a payload (startup
# code, libc, firmware stubs) from the SDK sources, with the clang 18 / lld 18
# toolchain that the firmware 14.x loaders require. The result is a target
# folder that build-installer.ps1 uses with -Sdk.
#
#   .\tools\build-sdk.ps1 -Src <folder with the SDK sources> -Llvm <LLVM 18 bin folder>
#                          [-Out <target folder>]  (default: <ps5-sdk>\ps5-payload-sdk-18)
#
# The official SDK is built with "make install" on a POSIX system; this does
# the same steps for the pieces a payload links against.
param(
  [Parameter(Mandatory = $true)][string]$Src,
  [Parameter(Mandatory = $true)][string]$Llvm,
  [string]$Out = ""
)
$ErrorActionPreference = "Stop"
$clang = Join-Path $Llvm "clang.exe"
$lld = Join-Path $Llvm "ld.lld.exe"
$ar = Join-Path $Llvm "llvm-ar.exe"
foreach ($f in $clang, $lld, $ar) { if (-not (Test-Path $f)) { throw "missing $f" } }
if (-not (Test-Path (Join-Path $Src "crt\Makefile"))) { throw "SDK sources not found at $Src" }
if (-not $Out) { $Out = Join-Path (Split-Path $Src -Parent) "ps5-payload-sdk-18" }

$ver = (& $clang --version | Select-Object -First 1)
if ($ver -notmatch "clang version 18\.") { throw "clang 18 required, found: $ver" }
"using $ver"

$lib = Join-Path $Out "target\lib"
$inc = Join-Path $Out "target\include"
if (Test-Path $Out) { Remove-Item $Out -Recurse -Force }
New-Item -ItemType Directory -Force -Path $lib, $inc, (Join-Path $Out "ldscripts") | Out-Null

# headers: same layout as "make install" in include/
Copy-Item (Join-Path $Src "include\freebsd\*") $inc -Recurse
Copy-Item (Join-Path $Src "include\khronos\*") $inc -Recurse
Copy-Item (Join-Path $Src "include\ps5") (Join-Path $inc "ps5") -Recurse
Copy-Item (Join-Path $Src "host\elf_x86_64.x") (Join-Path $Out "ldscripts") -Force

$work = Join-Path ([System.IO.Path]::GetTempPath()) ("sdk-build-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $work | Out-Null

function Compile([string]$dir, [string[]]$names, [string[]]$extra, [switch]$IntelAsm) {
  $out = @()
  $base = @("-target", "x86_64-sie-ps5", "-fno-plt", "-fno-stack-protector", "-fvisibility-nodllstorageclass=default", "-O1")
  foreach ($n in $names) {
    $path = Join-Path $dir $n
    $obj = Join-Path $work ($dir.TrimEnd('\').Split('\')[-1] + "." + $n + ".o")
    if ($n.EndsWith(".S") -and $IntelAsm) { $res = & $clang -c @base @extra -masm=intel -o $obj $path 2>&1 }
    else { $res = & $clang -c @base @extra -o $obj $path 2>&1 }
    if ($LASTEXITCODE -ne 0) { $res | ForEach-Object { "$_" }; throw "compile failed: $path" }
    $out += $obj
  }
  return $out
}

function Run($exe, [string[]]$argv, [string]$what) {
  $res = & $exe @argv 2>&1
  if ($LASTEXITCODE -ne 0) { $res | ForEach-Object { "$_" }; throw "$what failed" }
}

try {
  # native tools write warnings to stderr, which PowerShell treats as errors under Stop
  $ErrorActionPreference = "Continue"
  # startup code: linked into one relocatable object, crt1.o
  $crtSrc = @("crt.c", "syscall.c", "klog.c", "nid.c", "kernel.c", "rtld.c", "rtld_so.c", "rtld_sprx.c",
    "rtld_payload.c", "rtld_dlfcn.c", "mdbg.c", "patch.c", "kernel_procio.c", "kernel_iommu.c", "_start.S")
  $crtFlags = @("-ffreestanding", "-fno-builtin", "-nostdlib", "-fPIC", "-fms-extensions", "-Wno-microsoft-anon-tag")
  $crtObjs = Compile (Join-Path $Src "crt") $crtSrc $crtFlags -IntelAsm
  Run $lld (@("-m", "elf_x86_64", "-r", "-o", (Join-Path $lib "crt1.o")) + $crtObjs) "crt1.o link"
  foreach ($n in "crti", "crtn", "crtbegin", "crtend", "crtbeginS", "crtendS") { Run $ar @("-rsc", (Join-Path $lib "$n.o")) "$n.o" }
  "built crt1.o"

  # libc (static parts; the rest comes from the console's libSceLibcInternal)
  $libcNames = @(Get-ChildItem (Join-Path $Src "libc") -File | Where-Object { $_.Extension -in ".c", ".S" } | ForEach-Object { $_.Name })
  $libcObjs = Compile (Join-Path $Src "libc") $libcNames @("-nobuiltininc", "-isystem", (Join-Path $Src "include\freebsd"))
  Run $ar (@("-rsc", (Join-Path $lib "libc.a")) + $libcObjs) "libc.a"
  foreach ($n in "libdl", "libpthread") { Run $ar @("-rsc", (Join-Path $lib "$n.a")) "$n.a" }
  "built libc.a ($($libcNames.Count) objects)"

  # libufs
  $ufsNames = @(Get-ChildItem (Join-Path $Src "libufs") -File | Where-Object { $_.Extension -eq ".c" } | ForEach-Object { $_.Name })
  $ufsObjs = Compile (Join-Path $Src "libufs") $ufsNames @("-nobuiltininc", "-isystem", (Join-Path $Src "include\freebsd"), "-D_LIBUFS")
  Run $ar (@("-rsc", (Join-Path $lib "libufs.a")) + $ufsObjs) "libufs.a"
  "built libufs.a"

  # firmware library stubs: one shared object per library, as the console
  # exposes them
  $stubFlags = @("-ffreestanding", "-fno-builtin", "-nostdlib")
  $stubs = @(Get-ChildItem (Join-Path $Src "sce_stubs") -File -Filter "*.c" | ForEach-Object { $_.Name })
  # a stub can name another library it depends on (pragma comment(lib)); build that one first
  $ordered = @()
  foreach ($n in $stubs) {
    $dep = Select-String -Path (Join-Path (Join-Path $Src "sce_stubs") $n) -Pattern 'pragma comment\(lib, "(\w+)\.so"\)' | Select-Object -First 1
    if ($dep) { $first = $dep.Matches[0].Groups[1].Value + ".c"; if ($stubs -contains $first -and -not ($ordered -contains $first)) { $ordered += $first } }
    if (-not ($ordered -contains $n)) { $ordered += $n }
  }
  foreach ($n in $ordered) {
    $one = @($n)
    $o = Compile (Join-Path $Src "sce_stubs") $one $stubFlags
    $so = [System.IO.Path]::ChangeExtension($n, ".so")
    $sprx = [System.IO.Path]::ChangeExtension($n, ".sprx")
    # some stubs name a dependent library, so lld needs the library path
    Run $lld (@("-m", "elf_x86_64", "-shared", "-soname", $sprx, "-o", (Join-Path $lib $so), "-L", $lib) + $o) "stub $so"
  }
  New-Item -ItemType SymbolicLink -Path (Join-Path $lib "libkernel_stub_weak.so") -Target (Join-Path $lib "libkernel_web.so") -ErrorAction SilentlyContinue | Out-Null
  New-Item -ItemType SymbolicLink -Path (Join-Path $lib "libc_stub_weak.so") -Target (Join-Path $lib "libSceLibcInternal.so") -ErrorAction SilentlyContinue | Out-Null
  "built $($stubs.Count) firmware stubs"
  "SDK target folder: $Out"
} finally {
  Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
