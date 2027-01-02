# Builds the UI overlay from an extracted game dump:
#   game\ui\ui-vue\dist\rt-modules.js        Mods button visible in the console (simple-menu) menu
#   game\ui\entrypoints\main\main.css        controller focus ring for clipped Material elements
#   game\ui\modules\modmanager\modmanager.js controller navigation, search keyboard, mod list refresh
#
# The console build hides the mods entries behind "!isSimpleMenu". The main-menu
# "Repository" variant is forced off (the stock repository needs a login) and
# the "Mods" button is forced on.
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
/* the stock ring is positioned from the element; these are not positioned by default */
md-select.focus-visible, md-checkbox.focus-visible, md-radio-button.focus-visible {
  position: relative;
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


// PS5 mod-enabler: tab bar follows controller focus, mod list refresh
// The focus ring itself comes from main.css (`.focus-visible` gets an outline
// drawn inside the element, because the Material elements on these screens
// clip the stock ring that is drawn outside).
//
// Material tabs contain a hidden copy of each tab (md-dummy-tab, 1 px, laid
// over the real tab) that the game's spatial navigation treats as a target.
// When the focus lands on one, nothing shows and the tab does not switch, so
// the tab seems to be skipped. The game skips elements marked bng-no-nav, so
// all copies get that mark; should the focus still reach one, it is moved to
// the real tab. Since a controller focus means intent, the focused tab is
// switched to as well. Focus arriving from the list onto the first tab does
// not switch, because the list sits right under that tab.
//
// Mod list refresh: when the Repository tab is opened, the ps5repo extension
// decides (once a day) whether to check for a newer index. The game's Lua HTTP
// client can only reach api.beamng.com, so the UI fetches from GitHub: first
// the build date in a small stamp file, and only when that is newer the index
// itself, streamed to the extension, which stores it in the user folder.
// The index has no Automation exports (category 16). Use the tab's own
// ng-if before Material registers it, so it has no focus target or gap.
angular.module('beamng.stuff').directive('mdTab', function () {
  return {
    restrict: 'E',
    priority: 601, // immediately before ngIf
    compile: function (element, attrs) {
      if (attrs.ngClick === "switchState('menu.mods.automation')" && attrs.ngIf) {
        attrs.$set('ngIf', 'false')
      }
    }
  }
})

angular.module('beamng.stuff').run(['$timeout', '$rootScope', '$mdSelect', 'RepoFilter', function ($timeout, $rootScope, $mdSelect, RepoFilter) {
  // No selection means All. The stock preset checks every category except
  // Configurations, so the first click would exclude the chosen category.
  // Initialise once, preserving the user's filters on subsequent visits.
  RepoFilter.category = []
  var view = 0
  var openSelect = function () {
    return document.querySelector('.mods-background md-select[aria-expanded="true"]')
  }
  // Material moves the menu to the body. A route change can remove its
  // owner first, leaving a select backdrop that intercepts all clicks.
  var clearStaleSelect = function () {
    if (document.querySelector('.md-select-menu-container, md-select[aria-expanded="true"]')) return
    var stale = document.querySelectorAll('md-backdrop.md-select-backdrop')
    for (var i = 0; i < stale.length; i++) stale[i].remove()
  }
  // Material attaches the picker and its full-screen backdrop to the body.
  // Let it tear both down before the router can destroy the owning view.
  window.addEventListener('ui_nav', function (ev) {
    if (ev.detail?.value !== 1 || !document.querySelector('.mods-background')) return
    clearStaleSelect()
    if (ev.detail.name !== 'back') return
    var select = openSelect()
    var menu = document.querySelector('.md-select-menu-container.md-active md-select-menu')
    if (!select && (!menu || document.querySelector('md-select[aria-expanded="true"]'))) return
    ev.preventDefault()
    ev.stopImmediatePropagation()
    if (!select) {
      menu.dispatchEvent(new KeyboardEvent('keydown', {
        key: 'Escape', keyCode: 27, which: 27, bubbles: true, cancelable: true
      }))
      $timeout(clearStaleSelect, 350)
      return
    }
    var owner = view
    $mdSelect.hide().then(function () {
      clearStaleSelect()
      if (owner !== view || !select.isConnected || openSelect()) return
      select.classList.add('focus-visible')
      select.focus({ preventScroll: true })
    })
  }, true)

  var hideDummyTabs = function () {
    var dummies = document.querySelectorAll('.mods-background md-dummy-tab')
    for (var i = 0; i < dummies.length; i++) {
      dummies[i].setAttribute('bng-no-nav', 'true')
      dummies[i].classList.remove('focus-visible')
    }
  }
  // set below when the refresh code is in place
  var refreshIfDue = function () {}
  var isMods = function (state) { return typeof state === 'string' && state.indexOf('menu.mods.') === 0 }
  var onModsScreen = function () {
    var owner = view
    // Switching tabs loads the screen again, which drops the focus to the
    // page. Put it back on the active tab so the next move continues there.
    // The screen is swapped some time after the route changes, so poll.
    var restore = function (tries) {
      if (owner !== view) return
      var a = document.activeElement
      var tab = document.querySelector('.mods-background md-tab-item.md-active')
      if (tab && (!a || a === document.body)) {
        tab.classList.add('focus-visible')
        tab.focus({ preventScroll: true })
        return
      }
      if (a && a.tagName !== 'MD-TAB-ITEM' && a !== document.body) return  // moved on already
      if (tries > 0) $timeout(function () { restore(tries - 1) }, 100)
    }
    $timeout(function () { restore(15) }, 100)
  }
  // Crossfire clicks the focused element on controller confirm. Opening on
  // focus instead would interrupt D-pad navigation through the filters.
  var searchModels = ['modLoclCtrl.filter.customFilter.$', 'repo.filter_query', 'automation.filter_query']
  var cancelSearchKeyboard = null
  document.addEventListener('click', async function (ev) {
    var input = ev.target
    if (cancelSearchKeyboard || input.tagName !== 'INPUT' || input.disabled || input.readOnly ||
        !searchModels.includes(input.getAttribute('ng-model')) || !input.closest('.mods-background')) return

    var bridge = window.bridge
    var keyboard = bridge?.lua?.core_onScreenKeyboard
    if (!keyboard || !bridge.events) return

    // The close event has no field ID. Discard late replies if the user
    // changes tabs while checking availability or editing a search.
    function cancel() {
      if (cancelSearchKeyboard !== cancel) return
      cancelSearchKeyboard = null
      bridge.events.off('onScreenKeyboardClosed', closed)
    }
    function closed(applied, text) {
      if (cancelSearchKeyboard !== cancel) return
      cancel()
      if (!input.isConnected) return
      if (applied && typeof text === 'string') {
        // Local mods filter live. Repository and Automation use ng-submit,
        // which needs the updated ng-model even when clearing the search.
        input.value = text
        input.dispatchEvent(new Event('input', { bubbles: true }))
        if (input.form?.hasAttribute('ng-submit')) {
          input.form.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
        }
      }
      if (document.activeElement === document.body) input.focus({ preventScroll: true })
    }

    cancelSearchKeyboard = cancel
    try {
      var available = await keyboard.isOnScreenKeyboardAvailable()
      if (cancelSearchKeyboard !== cancel) return
      if (!available || !input.isConnected || document.activeElement !== input) return cancel()
      var rect = input.getBoundingClientRect()
      bridge.events.on('onScreenKeyboardClosed', closed)
      await keyboard.openOnScreenKeyboard('', input.placeholder, input.value, input.maxLength, 'singleLine',
        rect.left, rect.top, rect.width, rect.height)
    } catch (err) {
      cancel()
      console.error('ps5 mod-enabler: search keyboard unavailable', err)
    }
  }, true)

  hideDummyTabs()
  // The router changes the address without a hashchange event, so listen to it.
  $rootScope.$on('$stateChangeStart', function (ev, to, params, from) {
    if (!isMods(from.name)) return
    view++
    if (cancelSearchKeyboard) cancelSearchKeyboard()
    if (openSelect()) $mdSelect.hide()
    $timeout(clearStaleSelect, 350)
    // A search field removed without blur leaves CEF in typing mode.
    var active = document.activeElement
    if (active?.matches('.mods-background input')) active.blur()
  })
  $rootScope.$on('$stateChangeSuccess', function (ev, to, params, from) {
    view++
    if (cancelSearchKeyboard) cancelSearchKeyboard()
    if (!isMods(to.name)) return
    $timeout(clearStaleSelect, 0)
    $timeout(hideDummyTabs, 0)
    if (isMods(from.name)) onModsScreen()
    if (to.name === 'menu.mods.repository') refreshIfDue()
  })
  document.addEventListener('focusin', function (ev) {
    var el = ev.target
    if (!el?.closest?.('.mods-background')) return
    hideDummyTabs()
    if (el.tagName === 'MD-DUMMY-TAB') {
      var wrapper = el.closest('md-tabs-wrapper')
      if (!wrapper) return
      var items = wrapper.querySelectorAll('md-tab-item')
      var dummies = wrapper.querySelectorAll('md-dummy-tab')
      for (var i = 0; i < dummies.length; i++) {
        if (dummies[i] === el && items[i]) {
          items[i].classList.add('focus-visible')
          items[i].focus({ preventScroll: true })
          break
        }
      }
      return
    }
    if (!el.matches || !el.matches('md-tab-item.md-tab')) return
    // Only a move along the bar (from another tab) switches; focus arriving
    // from the list, which sits under the first tab, does not.
    var fromTab = ev.relatedTarget && ev.relatedTarget.tagName === 'MD-TAB-ITEM'
    if (!fromTab) return
    var owner = view
    $timeout(function () {
      if (owner === view && document.activeElement === el && !el.classList.contains('md-active')) el.click()
    }, 0)
  })

  try {
    var INDEX_URL = 'https://raw.githubusercontent.com/Mlkem/BeamNG-Mod-Enabler-PS5/main/index/repo-index.json'
    var luaString = function (s) {
      return '"' + s
        .replace(/[\\"]/g, '\\$&')
        .replace(/\n/g, '\\n').replace(/\r/g, '\\r')
        .replace(/[\x00-\x1f]/g, function (c) { return '\\' + ('00' + c.charCodeAt(0)).slice(-3) })
        + '"'
    }
    var toast = function (type, msg) {
      window.beamng.sendEngineLua('guihooks.trigger(\'toastrMsg\', { type = ' + luaString(type) + ', title = \'Repository\', msg = ' + luaString(msg) + ' })')
    }
    var CHUNK = 32000
    var refreshText = ''
    var sendChunk = function (i) {
      if (i * CHUNK >= refreshText.length) {
        window.beamng.sendEngineLua('extensions.ps5repo.indexRefreshEnd()')
        return
      }
      window.beamng.sendEngineLua('extensions.ps5repo.indexChunk(' + luaString(refreshText.substr(i * CHUNK, CHUNK)) + ')')
    }
    // the extension answers every chunk, so only one message is in flight at a time
    window.ps5repoChunkDone = sendChunk
    var full = function () {
      fetch(INDEX_URL).then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status)
        return r.text()
      }).then(function (text) {
        refreshText = text
        window.beamng.sendEngineLua('extensions.ps5repo.indexRefreshStart()')
        sendChunk(0)
      }).catch(function (e) {
        toast('error', 'Mod list update failed: ' + e)
      })
    }
    window.ps5repoRefreshFull = full
    var refresh = function () {
      // The stamp (index/repo-index.stamp) holds just the build date. When the
      // stored list is from that date or later, the index itself is not downloaded.
      fetch(INDEX_URL + '.stamp').then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status)
        return r.text()
      }).then(function (text) {
        var built = text.trim()
        if (!/^\d{4}-\d\d-\d\d$/.test(built)) throw new Error('bad stamp')
        window.beamng.sendEngineLua("if extensions.ps5repo.indexRefreshStamp(" + luaString(built) + ") then be:executeJS('window.ps5repoRefreshFull && window.ps5repoRefreshFull()') end")
      }).catch(function () {
        full()
      })
    }
    var check = function () {
      window.beamng.sendEngineLua("if extensions.ps5repo and extensions.ps5repo.indexRefreshDue() then be:executeJS('window.ps5repoRefreshIndex && window.ps5repoRefreshIndex()') end")
    }
    refreshIfDue = check
    window.ps5repoRefreshIndex = refresh
    check()
  } catch (e) {
    console.error('ps5 mod-enabler: index refresh not available', e)
  }
}])
'@
  [System.IO.File]::WriteAllText($jsDst, $js, $utf8)
}
"written: $jsDst ($((Get-Item $jsDst).Length) bytes)"
