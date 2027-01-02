angular.module('beamng.stuff')

.controller('ModManagerController', function ($scope, $state) {
  'use strict'
  var vm = this
    , map = ['local', 'repository', 'downloaded', 'scheduled'].map(e => `menu.mods.${e}`)
    // , currenStateIndex = map.indexOf($state.current.name)
    , changeState = false


  // bngApi.engineLua('core_gamestate.requestGameState();'); /probably not needed anymore and brakes the gamestate if reload GE and open repo, it was for the back/return button

  // $scope.$watch(() => vm.selectedTab, () => {
  //   if (vm.selectedTab !== undefined && !changeState) {
  //     $state.go(map[vm.selectedTab])
  //   }
  //   changeState = false
  // })

  if ($state.current.name === 'menu.mods.repository') {
    vm.selectedTab = 1
  }
  else if ($state.current.name === 'menu.mods.local') {
    vm.selectedTab = 0
  }

  $scope.switchState = function (newState) {
    $state.go(newState)
  }

  $scope.openModSite = () => { window.location.href = 'http-external://www.beamng.com/resources/?ingame=2'; }

  $scope.$on('$stateChangeStart', function (event, toState, toParams, fromState) {
    var index = map.indexOf(toState.name)
    if (index !== -1 && map.indexOf(fromState.name) !== -1) {
      changeState = true
      vm.selectedTab = map.indexOf(toState.name)
    }
  })
})

.value('ModFilterValues', {orderby: 'dateAdded', customFilter: {modType: ''}})

.controller('LocalModController', function( $scope, $state, $sce, $sanitize, $window, Utils, ConfirmationDialog, ModFilterValues) {
  'use strict'
  var vm = this
  $scope.mod = ''
  vm.filter = ModFilterValues
  vm.simplemenu = beamng.simplemenu

  // make sure the filter.html is loaded
  $scope.hasFilter = {hasFilter: true, name: 'ui.repository.filters'}

  $scope.disableModsAfterUpdate = false
  $scope.versionStr = beamng.versionshort.match(/^(\d+.\d+)/)[1];
  $scope.productStr = window.beamng.product

  $scope.$on('SettingsChanged', function (event, data) {
    $scope.$evalAsync(() => {
      $scope.disableModsAfterUpdate = data.values.disableModsAfterUpdate
    })
  })

  $scope.formatDate = function (date) {
    return UiUnits.date(new Date(date))
  }

  vm.numActiveObj = () => {return {active: $scope.activeMods, all: $scope.numberOfMods};}
  vm.enableModsAfterUpdate = function() {
    bngApi.engineLua('core_modmanager.enableModsAfterUpdate()')
  }
  vm.deactivateAllMods = function() {
    $scope.$emit('app:waiting', true, function () {
      Utils.waitForCefAndAngular(() => {
        bngApi.engineLua('core_modmanager.deactivateAllMods()')
      })
    })
  }

  vm.activateAllMods = function() {
    $scope.$emit('app:waiting', true, function () {
      Utils.waitForCefAndAngular(() => {
        bngApi.engineLua('core_modmanager.activateAllMods()')
      })
    })
  }

  vm.openModFolderInExplorer = function() {
    bngApi.engineLua('core_modmanager.openModFolderInExplorer()')
  }

  vm.toogleActivation = function(mod, ev) {
    if (mod.active) {
      bngApi.engineLua('core_modmanager.deactivateMod("' + mod.modname + '")')
    } else {
      bngApi.engineLua('core_modmanager.activateMod("' + mod.modname + '")')
    }
    ev.stopPropagation()
  }

  vm.types = []
  bngApi.engineLua('extensions.core_repository.uiUpdateQueue()')

  // need this method since using ui-sref breaks text alignment...
  $scope.goToMenu = function() {
    $state.go('menu.mainmenu')
  }

  $scope.$on('ModManagerModsChanged', function (event, data) {
    // console.log('received ModManagerModsChanged:', data)
    $scope.$emit('app:waiting', false)

    var list = []
    // convert to a list, since filter does not work with objects
    var active = 0
    for(var k in data) {

      if (vm.types.indexOf(data[k].modType) === -1) {
        vm.types.push(data[k].modType)
      }

      data[k].displaypath = data[k].fullpath
      if(data[k].displaypath.startsWith('/mods/')) {
        data[k].displaypath = data[k].displaypath.substring(5)
      }
      data[k].packed = (data[k].unpackedPath === undefined)
      data[k].dateAdded = Math.floor(data[k].dateAdded / (60 * 60 * 24))  * -1000 * 60 * 60 * 24
      // the minus is a hack to sort the last added first but added on same dates alphabetically
      // Also we are only interested in the day, not the specific seconds

      list.push(data[k])
      if(data[k].active !== false && k !== 'translations') {
        active++
      }
    }
    list = list.filter((e) => e.modname !== 'translations')

    list = list.map(function(m){
      if (m.modInfoPath) {
        m.icon = m.modInfoPath + "icon.jpg"
      }
      // js isnt reading the unicode correctly therefore we have to convert them
      if (m.modData && m.modData.title) {
        m.modData.title = unicodeToChar(m.modData.title)
        m.modname = m.modData.title
      }

      if (m.modData && m.modData.tag_line) {
        m.modData.tag_line = unicodeToChar(m.modData.tag_line)
      }

      // m.icon = m.modData.imgs[0]
      // m.downTxt = m.download_count>1000? (m.download_count/1000).toFixed(0)+"K": m.download_count
      // m.rating_avg = parseFloat(m.rating_avg).toFixed(0)
      return m
    })

    $scope.addDownload = function(evt, mod, id) {
      evt.stopPropagation();    // we need to prevent propagation so click doesn't register on the tile

      var appendIdx = (vm.updateList.length||0)
      mod.progress = 0
      Object.assign(vm.updateList, {appendIdx: mod})
      var index = vm.missingList.indexOf(mod)
      if (index > -1) {
        vm.missingList.splice(index, 1)
      }
      bngApi.engineLua("extensions.core_repository.updateOneMod(" + bngApi.serializeToLua(mod.id) + ")")
    }

    // TODO: is there a reason this is in the ModChanged hook?
    $scope.unsubscribe = function(evt, mod, id) {
      evt.stopPropagation();    // we need to prevent propagation so click doesn't register on the tile
      if(vm.missingList != undefined && vm.missingList.length){
        var index = vm.missingList.indexOf(mod)
        if (index > -1) {
          vm.missingList.splice(index, 1)
        }
      }
      bngApi.engineLua("extensions.core_repository.modUnsubscribe(" + bngApi.serializeToLua(mod.modID|| mod.id || mod.modname) + ")")
    }

    $scope.updateAllMissing = function() {
      vm.missingList = {}
      bngApi.engineLua("extensions.core_repository.updateAllMissing()")
    }

    $scope.$evalAsync(() => {
      vm.list = list
      //console.log('got mods', vm.list)
      // console.log(list)
      $scope.numberOfMods = list.length
      $scope.activeMods = active
    })

  })

  $scope.toggleActivation = function(evt, mod, id) {
    evt.stopPropagation();    // we need to prevent propagation so click doesn't register on the tile
    $scope.$emit('app:waiting', true, function () {
      setTimeout(function() {
        if (mod.active) {
          bngApi.engineLua('core_modmanager.deactivateModId(' + bngApi.serializeToLua(mod.modID || mod.modname) + ')')
        } else {
          bngApi.engineLua('core_modmanager.activateModId(' + bngApi.serializeToLua(mod.modID || mod.modname) + ')')
        }
      }, 10)
    })
  }

    // unicode conversion obtained from: https://stackoverflow.com/questions/17267329/converting-unicode-character-to-string-format
    function unicodeToChar(text) {
      return text.replace(/\\u[\dA-Fa-f]{4}/g, function (match) {
        return String.fromCharCode(parseInt(match.replace(/\\u/g, ''), 16))
      })
    }

  $scope.getTypeIcon = function (str) {
    switch (str) {
      case 'vehicle':
        return 'directions_car'
      case 'terrain':
        return 'landscape'
      case 'scenario':
        return 'movie'
      case 'app':
        return 'web'
      case 'sound':
        return 'volume_up'
      default:
        return 'help'
    }
  }

  bngApi.engineLua('settings.getValue("onlineFeatures")', (data) => {
    $scope.online = data
  })

  vm.goToDetails = function (item) {
    var itemID = (item.modID || item.id)
    if (itemID /*&& $scope.online === 'enable'*/) {
      $state.go('menu.mods.details', {modId: itemID.toUpperCase()})
    }
    else {
      // $location.path('/menu/mods/detail/'+item.tagid)
      $state.go('menu.modsDetails', {modFilePath: encodeURIComponent(item.modname)})
    }
  }

  // vm.gotoPage = function(){
  //   if(vm.subscribed_only){
  //       $scope.mode = 'requestMyMods'
  //   }
  //   else{
  //       $scope.mode = 'requestMods'
  //   }
  //   var args = [ vm.filter_query || '', vm.filter_order_by, vm.filter_order, vm.currentPage, vm.category || []]
  //   bngApi.engineLua("extensions.core_repository."+$scope.mode+"(" + $scope.argsToLua(args) +")")
  // }

  $scope.$on('$destroy', function () {
    $scope.$emit('app:waiting', false)
  })

  bngApi.engineLua('settings.notifyUI()')
  bngApi.engineLua('core_modmanager.requestState()')

  vm.updateAll = function (){
    bngApi.engineLua('core_modmanager.checkUpdate()')
  }

  vm.deleteAll = function() {
    ConfirmationDialog.open(
      'ui.modmanager.deleteAll', 'ui.modmanager.deleteAllDesc',
      [
        { label: "ui.common.yes", key: true, class: "md-warn" },
        { label: "ui.common.no", key: false, default: true, isCancel: true }
      ]
    ).then((res) => {
      if (res === true) {
        $scope.$emit('app:waiting', true, function () {
          Utils.waitForCefAndAngular(() => {
            bngApi.engineLua("extensions.core_modmanager.deleteAllMods()")
          })
        })
      }
    })
  }

  $scope.$on('UpdateQueueState', function (ev, data) {
    //console.log('UpdateQueueState',data)
    if( data.metered !== undefined){
      vm.metered = data.metered
    }

    $scope.$evalAsync(() => {
      vm.updating = data.updating
      vm.updateList = data.updatingList
      vm.doneList = data.doneList
      vm.missingList = data.missingList
    })

    /*$scope.$evalAsync(() => {
      timeout = setTimeout(function() {
        bngApi.engineLua('core_repository.uiUpdateQueue()')
      }, 1000)
    });*/

    $scope.$emit('app:waiting', false)
  })

  $scope.$on('downloadStatesChanged', (evt, data) => {
    $scope.$evalAsync(() => {
      if( data.length === 0){vm.downState=[];return;}
      vm.downState= data

      for (var key in vm.downState) {
        vm.updateList[key].progress = Math.floor(vm.downState[key].dlnow / vm.downState[key].dltotal * 100) > 0 ? Math.floor(vm.downState[key].dlnow / vm.downState[key].dltotal * 100) : 0
      }
    })
  })
})

.controller('DownloadModController', function ($scope, $state, Utils) {
  'use strict'
  var vm = this
    , timeout


  // angulars orderBy seems to use id internally creating an error, so we'll rename that attribut to order and it should be fine
  function processData (e) {
    e.order = e.id
    delete e.id
    e.time = Utils.roundDec(e.time, 1)
    return e
  }


  $scope.$on('OnlineRequestsState', function (ev, data) {
    var list = []
    for (var elem in data) {
      // only keep files that are downloaded
      if (data[elem].outfile) {
        list.push(processData(data[elem]))
      }
    }
    $scope.$evalAsync(() => {
      vm.list = list
      timeout = setTimeout(function() {
        bngApi.engineLua('core_online.getRequestsUI()')
      }, 1000)
    })
  })

  bngApi.engineLua('core_online.getRequestsUI()')

  $scope.$on('$destroy', function () {
    if (timeout) {
      clearTimeout(timeout)
    }
  })
})

.controller('ScheduledModController', function ($scope, $state) {
  'use strict'
  var vm = this
    , timeout


  vm.list = []
  vm.updateList = []
  vm.updating = false
  vm.metered = false
  vm.checkingUpdates = false
  vm.checkingMod = undefined

  $scope.$on('checkingUpdatesEnd', function (ev, data) {
    vm.checkingUpdates = false
    vm.checkingMod = undefined
  })

  $scope.$on('checkUpdateCheckedMod', function (ev, data) {
    $scope.$evalAsync(() => {
      vm.checkingMod = data
    })
  })

  $scope.selectMod = function(mod){
    mod.update = !mod.update
    vm.selectedId = mod.id
    if (mod.update === true) {
      vm.updateList.push(mod)
    }
  }

  $scope.showConflict = function(mod){
    vm.modConfilct = mod.filename
    vm.selectedConflict = mod.conflict
    $scope.hasFilter = {name: 'ui.repository.scheduled_conflicts'}
  }

  $scope.checkUpdates = function(){
    vm.checkingUpdates = true
    vm.checkingMod = ''
    $scope.$emit('app:waiting', true, function () {
      setTimeout(function() {
        bngApi.engineLua('extensions.core_modmanager.checkUpdate()')
        $scope.checkingUpdates = false
      }, 10)
    })
  }

  $scope.checkUpdates()

  $scope.argsToLua = function(arr){
    return arr.map(function(i){
       return bngApi.serializeToLua(i)
    }).join(',')
  }

  $scope.update = function(){
    vm.updating = true
    var checked = []
    for(var elem in vm.list){
      checked.push(vm.list[elem].update)
    }
    bngApi.engineLua('core_repository.updateMods( {'+$scope.argsToLua(checked)+'}  )')
  }

  $scope.$on('UpdateFinished', function (ev, data) {
    vm.updating = false
  })


  $scope.$on('$destroy', function () {

  })
})

.controller('ModManagerControllerDetails', ['$scope', '$stateParams', '$sce', '$state', 'Utils',
 function($scope, $stateParams, $sce, $state, Utils) {
  'use strict'
  var vm = this
  vm.simplemenu = beamng.simplemenu

  $scope.formatDate = function (date) {
    date = new Date(date)
    return UiUnits.date(date)
  }

  // TODO: fix the timeout
  $scope.toggleActivation = function() {
    $scope.$emit('app:waiting', true, function () {
      setTimeout(function() {
        if ($scope.mod.active) {
          bngApi.engineLua('core_modmanager.deactivateMod("' + $scope.mod.modname + '")')
        } else {
          bngApi.engineLua('core_modmanager.activateMod("' + $scope.mod.modname + '")')
        }
      }, 10)
    })
  }

  $scope.togglePackaged = function() {
    $scope.$emit('app:waiting', true, function () {
      setTimeout(function() {
        if ($scope.mod.packed) {
          bngApi.engineLua('core_modmanager.unpackMod("' + $scope.mod.modname + '")')
        } else {
          bngApi.engineLua('core_modmanager.packMod("' + $scope.mod.fullpath + '")')
        }
      }, 10)
    })
  }

  $scope.openInExplorer = function() {
    bngApi.engineLua('core_modmanager.openEntryInExplorer("' + $scope.mod.modname + '")')
  }

  $scope.deleteMod = function(gamestate) {
    bngApi.engineLua('core_modmanager.deleteMod("' + $scope.mod.modname + '")')
    $state.go((gamestate === 'menu' ? 'menu' : 'menu') + '.mods.local')
  }

  // TODO ask thomas about the lower case thing
  var passedPath = decodeURIComponent($stateParams.modFilePath).toLowerCase().trim()

  $scope.$on('ModManagerModsChanged', function (event, data) {
    // console.log('received ModManagerModsChanged:', data)
    $scope.$emit('app:waiting', false)

    if (data[passedPath]) {
      $scope.$evalAsync(function () {
        $scope.mod = data[passedPath]
        $scope.mod.packed = ($scope.mod.unpackedPath === undefined)
        if ($scope.mod.modData) {
          //$scope.mod.modData.imgs = ($scope.mod.modData.images || []).slice(0, 2)
          $scope.mod.modData.html = $sce.trustAsHtml(Utils.parseBBCode($scope.mod.modData.text))
        }
      })
    } else {
      // console.js] could not load mod data for vehicle: ', passedPath)
    }
    setTimeout(function () {
      // console.group()
      // console.log('modmanager')('passedPath: ', passedPath)
      // console.table(data)
      // console.log('modmanager')('data[path]: ', data[passedPath])
      // console.mod: ', $scope.mod)
      // console.groupEnd()
    })
  })

  $scope.$on('$destroy', function () {
    $scope.$emit('app:waiting', false)
  })

  $scope.$on('ModManagerVehiclesChanged', function (event, data) {
    // console.log('received ModManagerVehiclesChanged:', data)
    $scope.$emit('app:waiting', false)
    $scope.$apply(function() {
      $scope.vehicles = data
    })
  })

  bngApi.engineLua('settings.notifyUI()')
  bngApi.engineLua('core_modmanager.requestState()')
}])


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