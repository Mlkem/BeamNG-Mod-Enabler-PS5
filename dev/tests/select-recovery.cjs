// Run with node dev/tests/select-recovery.cjs. Exercise the shipped capture handler.
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const js = fs.readFileSync(path.resolve(__dirname, '../../overlay/game/ui/modules/modmanager/modmanager.js'), 'utf8')
const code = js.slice(js.indexOf('var openSelect ='), js.indexOf('var hideDummyTabs ='))
let handler, delayed, escape, menu, expanded, removed = false, mods = true
const document = {
  querySelector(selector) {
    if (selector === '.mods-background') return mods
    if (selector.startsWith('.mods-background ')) return null
    if (selector.includes('.md-active')) return menu
    return expanded || (selector.includes('.md-select-menu-container') && menu)
  },
  querySelectorAll(selector) {
    assert.equal(selector, 'md-backdrop.md-select-backdrop')
    return [{ remove() { removed = true } }]
  }
}
vm.runInNewContext(code, {
  document,
  window: { addEventListener(name, fn, capture) {
    assert.equal(name, 'ui_nav')
    assert.equal(capture, true)
    handler = fn
  } },
  KeyboardEvent: class { constructor(type, props) { this.type = type; Object.assign(this, props) } },
  $timeout(fn) { delayed = fn }
})
function back() {
  let prevented = false, stopped = false
  handler({ detail: { name: 'back', value: 1 }, preventDefault() { prevented = true },
    stopImmediatePropagation() { stopped = true } })
  assert.equal(prevented, stopped)
  return prevented
}
menu = { dispatchEvent(event) { escape = event } }
expanded = true
assert.equal(back(), false, 'leave another picker alone')
expanded = false
assert.equal(back(), true)
assert.equal(escape.key, 'Escape')
assert.equal(escape.keyCode, 27)
assert.equal(removed, false)
menu = null
delayed()
assert.equal(removed, true)
removed = false
mods = false
assert.equal(back(), false)
assert.equal(removed, false)
mods = true
assert.equal(back(), false, 'normal Back still reaches router')
assert.equal(removed, true)
console.log('Select recovery passed')
