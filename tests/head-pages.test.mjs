import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
let stored = true
let navigations = []
globalThis.__mockWx = {
  getStorageSync() { return stored }, setStorageSync(k, v) { stored = v },
  navigateTo(arg) { navigations.push(arg.url) }, navigateBack() {}, createCanvasContext() { return null }
}
async function loadPage(path) {
  const url = new URL(path, import.meta.url)
  let src = (await readFile(url, 'utf8')).match(/<script setup>([\s\S]*?)<\/script>/)[1]
  src = src.replace("import wx from 'wx'", 'const wx = globalThis.__mockWx')
  src = src.replace(/from '((?:\.\.\/)+utils\/[^']+)'/g, (_, spec) => `from '${new URL(spec, url).href}'`)
  const { default: def } = await import('data:text/javascript;base64,' + Buffer.from(src).toString('base64'))
  const page = { ...def, data: structuredClone(def.data), enableWorldAwareness() { this.enabledCalls = (this.enabledCalls || 0) + 1 }, disableWorldAwareness() { this.disabledCalls = (this.disabledCalls || 0) + 1 } }
  page.setData = function (patch, cb) { if (arguments.length > 1 && typeof cb !== 'function') throw Error('invalid callback'); Object.assign(this.data, patch); if (cb) cb() }
  return page
}
const originalNow = Date.now
let time = 10000
Date.now = () => time
try {
  const home = await loadPage('../pages/index/index.ink')
  home.onLoad(); home.onShow(); time += 801
  home.onHeadGesture({ gesture: 'shake' }); assert.equal(home.data.selectedIdx, 1)
  home.onHeadGesture({ gesture: 'nod' }); assert.equal(navigations.length, 0)
  time += 1500; home.onHeadGesture({ gesture: 'nod' }); assert.equal(navigations[0], '/pages/ergonomics/ergonomics')
  home.onHide(); assert.equal(home.disabledCalls, 1)
  home.onUnload()
  const organize = await loadPage('../pages/organize/organize.ink')
  organize.onLoad({}); organize.onShow(); time += 801
  organize.onHeadGesture({ gesture: 'shake' }); assert.equal(organize.data.goalIdx, 1)
  time += 1500; organize.onHeadGesture({ gesture: 'nod' }); assert.equal(organize.data.phase, 'ready')
  time += 1500; organize.onHeadGesture({ gesture: 'nod' }); assert.equal(organize.data.phase, 'ready')
  organize.onHide(); assert.equal(organize.disabledCalls, 1); organize.onUnload()
  const disabled = await loadPage('../pages/index/index.ink'); stored = false; disabled.onLoad(); disabled.onShow(); time += 2000
  disabled.onHeadGesture({ gesture: 'shake' }); assert.equal(disabled.data.selectedIdx, 0); disabled.onUnload()
} finally { Date.now = originalNow }
console.log('home and organizer head gesture integration passed')
