# Creates the UI overlay that shows the "Mods" button in the console (simple-menu) main menu.
# The shipped PS5 build hides every mods entry behind "!isSimpleMenu"; we only
# touch the main-menu button: the "Repository" variant is forced off (it needs
# BeamNG online auth, which is unavailable) and the local "Mods" button is forced on.
param(
  [string]$ExtractDir = "D:\beamng-ps5-addons\extract\app0",
  [string]$OverlayDir = "$PSScriptRoot\overlay"
)
$ErrorActionPreference = "Stop"
$src = Join-Path $ExtractDir "game\ui\ui-vue\dist\rt-modules.js"
$dst = Join-Path $OverlayDir "game\ui\ui-vue\dist\rt-modules.js"
New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null

$t = [System.IO.File]::ReadAllText($src)
$utf8 = New-Object System.Text.UTF8Encoding($false)

# 1) "Repository" button: (repoEnabled && !isSimpleMenu) -> (false)
$cond = '($setup.repoEnabled && !$setup.isSimpleMenu)'
$c1 = ([regex]::Matches($t, [regex]::Escape($cond))).Count
if ($c1 -ne 2) { throw "expected 2 occurrences of repo condition, found $c1" }
$t = $t.Replace($cond, '(false)')

# 2) the else-if right after the repository target: (!isSimpleMenu) -> (true)
$rx = [regex]'(\[\$setup\["vBngRouteTarget"\], ''menu\.mods\.repository''\]\s*\]\s*\)\s*:\s*)\(!\$setup\.isSimpleMenu\)'
$c2 = $rx.Matches($t).Count
if ($c2 -ne 2) { throw "expected 2 occurrences of local-mods condition, found $c2" }
$t = $rx.Replace($t, '$1(true)')

[System.IO.File]::WriteAllText($dst, $t, $utf8)
"patched: repo buttons removed=$c1, local mods buttons enabled=$c2"
"written: $dst ($((Get-Item $dst).Length) bytes)"

# ---------------------------------------------------------------------------
# 2) Controller navigation in the Mods / Repository screens (Angular Material UI)
#
# The game draws its controller focus ring with `.focus-visible::before`, a
# border placed 5px OUTSIDE the focused element. The Material elements on the
# mods screens (md-tab-item, md-grid-tile, md-list-item, md-card) clip their
# overflow, so the ring is never visible there: focus moves, nothing shows.
# We draw the ring inside the element instead and make the tab bar follow the
# focus (the active tab switches as the focus moves across the tabs).
# ---------------------------------------------------------------------------
$cssSrc = Join-Path $ExtractDir "game\ui\entrypoints\main\main.css"
$cssDst = Join-Path $OverlayDir "game\ui\entrypoints\main\main.css"
New-Item -ItemType Directory -Force -Path (Split-Path $cssDst) | Out-Null
$css = [System.IO.File]::ReadAllText($cssSrc)
$marker = '/* PS5 mod-enabler: controller focus ring for clipping Material elements */'
if (-not $css.Contains($marker)) {
  $css += @"

$marker
md-tab-item.md-tab.focus-visible, md-tab-item.md-tab:focus-visible,
md-grid-tile.focus-visible, md-grid-tile:focus-visible,
md-list-item.focus-visible, md-list-item:focus-visible,
md-card.focus-visible, md-card:focus-visible,
.md-chips.focus-visible, .md-chip.focus-visible {
  outline: 3px solid #f60;
  outline-offset: -3px;
  border-radius: 4px;
  z-index: 202;
}
md-grid-tile.focus-visible .mod-card,
md-list-item.focus-visible .mod-card {
  background-color: rgba(255, 255, 255, 0.08);
}
"@
  [System.IO.File]::WriteAllText($cssDst, $css, $utf8)
}
"written: $cssDst ($((Get-Item $cssDst).Length) bytes)"

$jsSrc = Join-Path $ExtractDir "game\ui\modules\modmanager\modmanager.js"
$jsDst = Join-Path $OverlayDir "game\ui\modules\modmanager\modmanager.js"
New-Item -ItemType Directory -Force -Path (Split-Path $jsDst) | Out-Null
$js = [System.IO.File]::ReadAllText($jsSrc)
$jsMarker = '// PS5 mod-enabler: tab bar follows controller focus'
if (-not $js.Contains($jsMarker)) {
  $js += @'


// PS5 mod-enabler: controller focus ring + tab bar follows focus
// The stock ring (`.focus-visible::before`, main.css) is drawn outside the
// element and the Material elements on this screen clip their overflow, so
// nothing is visible there. Draw the ring inside the element instead. Since a
// controller focus means intent, the focused tab is switched to as well.
angular.module('beamng.stuff').run(['$timeout', function ($timeout) {
  var RING = '3px solid #f60'
  var CLIPPED = 'md-tab-item.md-tab, md-grid-tile, md-list-item, md-card'
  document.addEventListener('focusin', function (ev) {
    var el = ev.target
    if (!el || !el.matches || !el.matches(CLIPPED)) return
    $timeout(function () {
      if (document.activeElement !== el || !el.classList.contains('focus-visible')) return
      el.style.outline = RING
      el.style.outlineOffset = '-3px'
      if (el.classList.contains('md-tab') && !el.classList.contains('md-active')) el.click()
    }, 30)
  })
  document.addEventListener('focusout', function (ev) {
    var el = ev.target
    if (el && el.style) { el.style.outline = ''; el.style.outlineOffset = '' }
  })
}])
'@
  [System.IO.File]::WriteAllText($jsDst, $js, $utf8)
}
"written: $jsDst ($((Get-Item $jsDst).Length) bytes)"
